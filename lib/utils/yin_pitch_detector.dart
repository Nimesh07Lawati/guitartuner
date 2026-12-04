import 'dart:typed_data';

/// The outcome of one analysis pass over a window of audio.
class PitchEstimate {
  /// Detected fundamental in Hz, or zero when no admissible period was found.
  final double frequency;

  /// How strongly the window repeated at [frequency]: 0 for noise, 1 for a
  /// perfectly periodic waveform.
  ///
  /// This is `1 - d'(tau)`, the complement of YIN's cumulative mean
  /// normalised difference at the detected period — the proportion of the
  /// signal's power that is periodic at that period.
  final double clarity;

  const PitchEstimate({required this.frequency, required this.clarity});

  static const none = PitchEstimate(frequency: 0, clarity: 0);

  bool get hasPitch => frequency > 0;
}

/// YIN pitch detection (de Cheveigné & Kawahara 2002), specialised for a
/// guitar tuner.
///
/// Vendored rather than used from `pitch_detector_dart` because that
/// package's YIN cannot be gated on confidence. It hard-codes its admission
/// threshold at 0.20 and marks a window pitched only when the normalised
/// difference falls below it — which puts the probability it reports above
/// 0.80 for every pitched result, so any caller-side check below 0.80
/// rejects nothing at all. [admissionThreshold] and the [clarity] it reports
/// make that a decision the caller actually gets to make.
///
/// Three further differences, each of which costs accuracy or latency in the
/// general-purpose version:
///
///  * The lag search is restricted to [minFrequency]..[maxFrequency]. A
///    general detector searches every lag up to half the window, so it can
///    return sub-bass rumble or a pick click as a pitch, and pays a quadratic
///    cost in window size for the privilege. Restricting it makes a longer
///    window affordable, which is the whole point of the exercise.
///  * The parabolic refinement runs on the raw difference function, not on
///    the cumulative-mean-normalised one. The normalisation divides by a
///    running mean that grows with lag; that tilts the dip and biases the
///    interpolated vertex towards shorter periods — a systematic sharp bias,
///    worst on the treble strings where a single lag is worth the most cents.
///  * It analyses the END of the buffer it is given. Microphone callbacks
///    deliver 80-160ms at a time, so reading from the start of the buffer
///    adds its full length to the latency of every reading.
///
/// Cost is `(maxLag - minLag) * windowSize` subtract-multiply-adds per pass:
/// about 2.6M for a guitar's range at a 4096 window. That runs on the main
/// isolate — a few ms against a buffer every ~50ms — because the per-buffer
/// cost of shipping audio to an isolate and results back was worse.
class YinPitchDetector {
  /// Shortest comparison window accepted, in samples. Below this there is
  /// too little signal to average over and readings get noisy regardless of
  /// how clean the input is.
  static const int minimumWindow = 1024;

  /// How far above [maxFrequency] the search looks for periods it will then
  /// refuse to report, as a multiple of it.
  ///
  /// Restricting the search to the guitar range has a trap in it. A signal
  /// repeats not only at its period but at every multiple of that period, so
  /// a tone above the range still dips somewhere inside it: a 1000Hz whistle,
  /// whose 44-sample period is far shorter than any lag in range, dips again
  /// at three times that and reads as a confident 333Hz. The full-range
  /// detector this replaced found the real 1000Hz and left the caller's range
  /// check to throw it out, so this has to catch it instead.
  ///
  /// The fix is to start the search below the range rather than at its edge,
  /// and then decline any period that turns out to be shorter than
  /// [maxFrequency] allows. Four times covers sub-multiples up to 1.8kHz for
  /// about 12% more arithmetic.
  static const int subMultipleGuard = 4;

  final double sampleRate;
  final double minFrequency;
  final double maxFrequency;

  /// Samples compared at each lag. Longer averages over more periods, so the
  /// dip in the difference function is cleaner and its interpolated vertex —
  /// which is what sets the resolution — is more trustworthy. 4096 at 44.1kHz
  /// is 93ms, around 7 periods of the low E and 30 of the high E.
  final int windowSize;

  /// How shallow a dip in the normalised difference function is still taken
  /// as a candidate period. This is YIN's own threshold: lower admits only
  /// strongly periodic windows and reduces the chance of locking onto a
  /// harmonic instead of the fundamental, at the cost of dropping more
  /// frames; higher keeps reading in noisier material.
  final double admissionThreshold;

  final int _minLag;
  final int _maxLag;
  final int _guardLag;
  final Float64List _difference;
  final Float64List _normalised;

  factory YinPitchDetector({
    required double sampleRate,
    required double minFrequency,
    required double maxFrequency,
    int windowSize = 4096,
    double admissionThreshold = 0.20,
  }) {
    assert(minFrequency > 0 && maxFrequency > minFrequency);
    assert(windowSize >= minimumWindow);

    // A lag of sampleRate/f samples is a period of f Hz, so the frequency
    // bounds are lag bounds. Rounded outwards so neither bound is excluded
    // by rounding alone.
    final minLag = (sampleRate / maxFrequency).floor();
    final maxLag = (sampleRate / minFrequency).ceil();
    final guardLag = (sampleRate / (maxFrequency * subMultipleGuard)).floor();

    return YinPitchDetector._(
      sampleRate: sampleRate,
      minFrequency: minFrequency,
      maxFrequency: maxFrequency,
      windowSize: windowSize,
      admissionThreshold: admissionThreshold,
      minLag: minLag < 2 ? 2 : minLag,
      maxLag: maxLag,
      guardLag: guardLag < 2 ? 2 : guardLag,
    );
  }

  YinPitchDetector._({
    required this.sampleRate,
    required this.minFrequency,
    required this.maxFrequency,
    required this.windowSize,
    required this.admissionThreshold,
    required int minLag,
    required int maxLag,
    required int guardLag,
  })  : _minLag = minLag,
        _maxLag = maxLag,
        _guardLag = guardLag,
        // One past maxLag, so the refinement can read tau+1 at the top of
        // the range without a bounds check in the inner path.
        _difference = Float64List(maxLag + 2),
        _normalised = Float64List(maxLag + 2);

  /// Samples needed for a full-length analysis: the comparison window, plus
  /// the longest lag it is compared against.
  int get samplesNeeded => windowSize + _maxLag;

  /// Fewest samples that can be analysed at all, at reduced quality.
  int get minimumSamples => minimumWindow + _maxLag;

  /// Longest period searched, in samples. Exposed for tests.
  int get maxLag => _maxLag;

  /// Estimates the fundamental of the most recent [windowSize] samples of
  /// [buffer].
  ///
  /// Shorter buffers are analysed with whatever window they leave room for,
  /// down to [minimumWindow]; anything below that returns [PitchEstimate.none]
  /// rather than a low-confidence guess. The platform decides how much audio
  /// arrives per callback and at least one of them ignores the size we ask
  /// for, so refusing to work with what turns up is not an option.
  PitchEstimate estimate(Float32List buffer) {
    final available = buffer.length - _maxLag;
    if (available < minimumWindow) return PitchEstimate.none;

    final window = available > windowSize ? windowSize : available;
    final offset = buffer.length - (window + _maxLag);

    _computeDifference(buffer, offset, window);
    _normalise();

    final tau = _firstAdmissibleDip();
    if (tau < 0) return PitchEstimate.none;

    final period = _refinePeriod(tau);
    final frequency = sampleRate / period;

    // Refinement can push a reading just past the searched range; a reading
    // outside the range the caller asked for is not a reading.
    if (frequency < minFrequency || frequency > maxFrequency) {
      return PitchEstimate.none;
    }

    final clarity = 1.0 - _normalised[tau];
    return PitchEstimate(
      frequency: frequency,
      clarity: clarity < 0 ? 0 : (clarity > 1 ? 1 : clarity),
    );
  }

  /// Step 2 of the paper: squared difference between the window and itself
  /// delayed by each lag in range.
  void _computeDifference(Float32List buffer, int offset, int window) {
    for (var tau = _guardLag; tau <= _maxLag; tau++) {
      var sum = 0.0;
      for (var i = 0; i < window; i++) {
        final delta = buffer[offset + i] - buffer[offset + i + tau];
        sum += delta * delta;
      }
      _difference[tau] = sum;
    }
  }

  /// Step 3: divide each value by the running mean of those before it, which
  /// puts a non-periodic lag near 1 regardless of the signal's level and
  /// makes [admissionThreshold] mean the same thing at any volume.
  ///
  /// The mean runs from the bottom of the guard band, which is as far down
  /// as anything is computed; including lags that were never filled in would
  /// mean dividing by a sum of zeroes.
  void _normalise() {
    var runningSum = 0.0;
    var count = 0;

    for (var tau = _guardLag; tau <= _maxLag; tau++) {
      runningSum += _difference[tau];
      count++;
      _normalised[tau] =
          runningSum <= 0 ? 1.0 : _difference[tau] * count / runningSum;
    }
  }

  /// Step 4: the first lag that dips below the threshold, walked down to the
  /// bottom of that dip.
  ///
  /// First, not deepest, and this is deliberate: the fundamental period is
  /// the *shortest* lag at which the signal strongly repeats, and every
  /// multiple of it repeats just as well. Taking the deepest dip would report
  /// an octave too low about as often as it helped.
  ///
  /// The scan starts below [minFrequency]'s shortest lag — see
  /// [subMultipleGuard] — and a dip that bottoms out down there is refused
  /// rather than reported.
  ///
  /// Walking to the bottom before judging the range is what makes this work
  /// at the top of the range. A note at 440Hz has a period of 100.2 samples,
  /// and at a lag of 97 it is only a tenth of a cycle out of step with
  /// itself, so it dips below the threshold there too — just less deeply.
  /// Testing the admission point would reject the note for being too high;
  /// testing the bottom of the dip finds its real period, 100, and accepts
  /// it.
  int _firstAdmissibleDip() {
    for (var tau = _guardLag; tau <= _maxLag; tau++) {
      if (_normalised[tau] >= admissionThreshold) continue;

      while (tau + 1 <= _maxLag && _normalised[tau + 1] < _normalised[tau]) {
        tau++;
      }

      // Shorter than the shortest period we report: the signal is above the
      // range, and every dip further out is a multiple of this one.
      return tau < _minLag ? -1 : tau;
    }
    return -1;
  }

  /// Step 5: parabolic interpolation through the dip, for a period between
  /// samples.
  ///
  /// This is the whole resolution story. A lag is a coarse unit: at 44.1kHz
  /// one lag step is 3.2 cents at the low E but 12.9 at the high E, so an
  /// integer period cannot tell a tuner's ±2 cent window from the edge of
  /// it. Interpolation on the raw difference function — unbiased, unlike the
  /// normalised one — is what closes that gap.
  double _refinePeriod(int tau) {
    if (tau <= _guardLag || tau >= _maxLag) return tau.toDouble();

    final s0 = _difference[tau - 1];
    final s1 = _difference[tau];
    final s2 = _difference[tau + 1];

    final denominator = 2 * (2 * s1 - s2 - s0);
    if (denominator == 0) return tau.toDouble();

    final shift = (s2 - s0) / denominator;

    // The vertex of a dip sampled either side of its minimum cannot be more
    // than half a sample away. Further means this is not the shape we think
    // it is, and extrapolating off the end of it would invent precision.
    if (shift.abs() > 0.5) return tau.toDouble();

    return tau + shift;
  }
}
