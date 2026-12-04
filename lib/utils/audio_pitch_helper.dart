import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_audio_capture/flutter_audio_capture.dart';

import 'yin_pitch_detector.dart';

/// Callback triggered when a new frequency (Hz) is detected.
///
/// [AudioPitchHelper.noPitch] means the detector has lost the note — the
/// string decayed, or nothing periodic is arriving. Callers must treat that
/// as "no reading" rather than as a frequency, or the last note played stays
/// on screen forever.
typedef FrequencyCallback = void Function(double frequency);

/// A fixed-length window of the most recent audio, assembled from
/// microphone buffers of whatever length the platform decides to send.
///
/// The analysis window and the microphone buffer used to be one number,
/// which made them trade against each other: a buffer long enough to pitch a
/// low E accurately only arrived five or six times a second. Holding the
/// recent past here separates the two, so buffers can be short and frequent
/// while each analysis still sees a long window overlapping the one before.
class AudioRecord {
  AudioRecord(int capacity) : _samples = Float32List(capacity);

  final Float32List _samples;
  int _filled = 0;

  int get capacity => _samples.length;

  /// Samples held, which is below [capacity] only until the first few
  /// buffers have arrived.
  int get length => _filled;

  /// The audio held, oldest first.
  ///
  /// A view onto the record rather than a copy, so it is only valid until
  /// the next [append]. Nothing keeps one across callbacks.
  Float32List get window =>
      Float32List.sublistView(_samples, _samples.length - _filled);

  /// Adds the newest buffer, displacing as much of the oldest audio as it
  /// needs room for.
  void append(Float32List incoming) {
    if (incoming.isEmpty) return;

    // A buffer at least as long as the whole record replaces all of it, and
    // its own beginning is already too old to keep.
    if (incoming.length >= _samples.length) {
      final from = incoming.length - _samples.length;
      for (var i = 0; i < _samples.length; i++) {
        _samples[i] = incoming[from + i];
      }
      _filled = _samples.length;
      return;
    }

    // Slide what survives down to the front. Copied towards lower indices
    // and front to back, so the source and destination may overlap.
    final keep = _samples.length - incoming.length;
    for (var i = 0; i < keep; i++) {
      _samples[i] = _samples[i + incoming.length];
    }
    for (var i = 0; i < incoming.length; i++) {
      _samples[keep + i] = incoming[i];
    }

    final filled = _filled + incoming.length;
    _filled = filled > _samples.length ? _samples.length : filled;
  }

  void clear() => _filled = 0;
}

/// Median smoothing over the last few detections, with an explicit notion of
/// having lost the note.
///
/// The naive version of this — keep a rolling window and re-emit its median
/// whenever a detection fails — reports pitches that are no longer sounding.
/// Two concrete bugs came out of that: a decayed string's last reading sat on
/// the display indefinitely (so silence read as "Perfect"), and the first
/// reading of the next string got averaged against it (play string 6 then
/// string 1 and the readout passes through ~206Hz, which auto-detect matches
/// to G). Both are handled here: [missesBeforeSilence] bounds how long a
/// window may outlive its note, and [newNoteCents] starts the window over
/// when a reading is too far away to be the same note.
///
/// Split out from [AudioPitchHelper] so it can be unit tested without a
/// microphone.
class PitchSmoother {
  /// Readings averaged together. Five, at roughly 100ms of audio per buffer,
  /// is about half a second of smoothing — enough to settle YIN's jitter,
  /// short enough that the needle still feels live.
  static const int windowSize = 5;

  /// Failed detections tolerated before the window is declared stale and
  /// dropped. Guitar notes decay unevenly and a single buffer often fails
  /// mid-note, so clearing on the first miss would make the readout flicker.
  static const int missesBeforeSilence = 3;

  /// A reading this far from the running median is a different note, not
  /// jitter on the current one — a new string, or an octave slip. Two
  /// semitones of slack covers anything a single string can plausibly do
  /// between buffers.
  static const double newNoteCents = 200.0;

  final List<double> _window = [];
  int _misses = 0;

  /// True while there is nothing on display to clear. Stops [miss] from
  /// emitting [AudioPitchHelper.noPitch] over and over through a long
  /// silence.
  bool _silent = true;

  /// Readings currently being averaged.
  int get windowLength => _window.length;

  /// Feeds in a successful detection. Returns the pitch to display.
  double accept(double pitch) {
    _misses = 0;
    _silent = false;

    if (_window.isNotEmpty &&
        AudioPitchHelper.centsDifference(pitch, _median(_window)).abs() >
            newNoteCents) {
      _window.clear();
    }

    _window.add(pitch);
    if (_window.length > windowSize) {
      _window.removeAt(0);
    }

    return _median(_window);
  }

  /// Feeds in a failed detection — silence, or a buffer YIN could not pitch.
  ///
  /// Returns [AudioPitchHelper.noPitch] once the note is declared gone, or
  /// null to leave the display alone for now. Never returns a frequency: a
  /// miss is not evidence of a pitch.
  double? miss() {
    _misses++;
    if (_silent) return null;
    if (_misses < missesBeforeSilence) return null;

    reset();
    return AudioPitchHelper.noPitch;
  }

  /// Drops the window without emitting anything. Call when the readings in
  /// it have stopped being meaningful — a tuning change, or a new session.
  void reset() {
    _window.clear();
    _misses = 0;
    _silent = true;
  }

  static double _median(List<double> values) {
    if (values.isEmpty) return 0.0;

    final sorted = List<double>.from(values)..sort();
    final middle = sorted.length ~/ 2;

    if (sorted.length % 2 == 1) {
      return sorted[middle];
    }
    return (sorted[middle - 1] + sorted[middle]) / 2.0;
  }
}

/// The target a detection was matched to by [AudioPitchHelper.matchPitch].
class PitchMatch {
  /// Index into the target list that was searched — i.e. the string index.
  final int index;

  /// The detection after any harmonic correction. This, not the raw value,
  /// is what the readout should show: when a reading is recognised as a
  /// harmonic, the corrected value is the fundamental the player is hearing.
  final double frequency;

  /// Signed distance from the matched target, in cents. Negative is flat.
  final double cents;

  /// Whether [frequency] differs from the raw detection because the raw
  /// value was read as a harmonic of a lower fundamental.
  final bool harmonicCorrected;

  const PitchMatch({
    required this.index,
    required this.frequency,
    required this.cents,
    required this.harmonicCorrected,
  });
}

class AudioPitchHelper {
  final _audioCapture = FlutterAudioCapture();
  final FrequencyCallback onFrequencyDetected;

  final int sampleRate;

  /// Samples YIN compares at each lag. See [YinPitchDetector.windowSize].
  final int analysisWindow;

  /// Lowest periodicity a reading may have and still be shown.
  ///
  /// This is the confidence gate, and unlike its predecessor it is a real
  /// one. The old check compared against YIN's reported probability, which
  /// that implementation bounds below by `1 - threshold`; with the threshold
  /// hard-coded at 0.20, every pitched result came back above 0.80 and no
  /// caller-side value below 0.80 could reject anything at all.
  ///
  /// The level is set from measurement, and the measurement is worth stating
  /// because half of it is unflattering. Clarity measures how much of the
  /// window is periodic, so it does catch a window with little note left in
  /// it (synthetic plucks, decay time constant shown):
  ///
  ///     decay 80ms -> clarity 0.994, error  0.6 cents
  ///     decay 30ms -> clarity 0.963, error  3.2 cents
  ///     decay 12ms -> clarity 0.820, error 17   cents   <- rejected here
  ///
  /// It does not catch either of the error sources that matter most in a
  /// room:
  ///
  ///     110 + 112Hz sounding together -> clarity 0.995, error 15 cents
  ///     realistic string stiffness    -> clarity 0.994, error 18 cents
  ///
  /// Both are almost perfectly periodic — just not at the frequency the
  /// player is after — so no clarity threshold can separate them from a good
  /// reading. Two strings beating is what the median in [PitchSmoother] is
  /// for; inharmonicity is a property of a real string that every tuner
  /// shares.
  ///
  /// 0.90 rather than the 0.81 that would admit everything still accurate,
  /// because a wrong reading costs more than a missing one: "Listening" is
  /// honest, a confident needle in the wrong place is not. Lower it if the
  /// tuner sits idle with a note clearly sounding; raise it if readings
  /// arrive wrong.
  final double minClarity;

  /// Default for [minClarity].
  static const double defaultMinClarity = 0.90;

  /// Reported through [onFrequencyDetected] to mean "no pitch", as opposed
  /// to any real frequency.
  static const double noPitch = 0.0;

  /// RMS below which the record is treated as silence, roughly -40dBFS.
  /// Measured over the analysis window rather than the incoming buffer: the
  /// window is what gets analysed, and a buffer whose pluck lands at the end
  /// of it can clear this bar while the audio being measured is still quiet.
  static const double silenceThreshold = 0.01;

  // Frequency validation
  // Floor has to clear the lowest target we ship (Drop C's C2 at 65.41Hz)
  // with room to spare, or a string that is genuinely flat reads as silence
  // and the tuner shows nothing at the exact moment it is needed. 60Hz gives
  // C2 a full semitone of headroom below pitch.
  static const double minValidFrequency = 60.0;

  /// Ceiling for a reading. A semitone above the highest target we ship
  /// (329.63Hz) with room for a player who has tuned well past it.
  static const double maxValidFrequency = 450.0;

  /// Microphone buffer requested, in frames — about 46ms at 44.1kHz.
  ///
  /// This is a latency choice, not an analysis one. The two used to be the
  /// same number, which forced a bad trade: a buffer long enough to analyse
  /// was a buffer that only arrived five times a second. Audio now
  /// accumulates into [_record], so the analysis window can be long while
  /// readings stay frequent, each one overlapping the last.
  ///
  /// Asking is all we can do. iOS honours it; the Android side of
  /// flutter_audio_capture ignores it entirely and uses
  /// `AudioRecord.getMinBufferSize`, which is why nothing here may assume a
  /// buffer length.
  static const int micBufferSize = 2048;

  bool _isRunning = false;
  bool _isInitialized = false;

  // YIN runs on the main isolate: a couple of ms against a buffer every
  // ~46ms. Shipping the audio to an isolate and the result back cost more
  // per buffer than the arithmetic does.
  late final YinPitchDetector _detector = YinPitchDetector(
    sampleRate: sampleRate.toDouble(),
    minFrequency: minValidFrequency,
    maxFrequency: maxValidFrequency,
    windowSize: analysisWindow,
  );

  /// The recent past, sized to exactly what one analysis pass needs.
  late final AudioRecord _record = AudioRecord(_detector.samplesNeeded);

  final PitchSmoother _smoother = PitchSmoother();

  AudioPitchHelper({
    required this.onFrequencyDetected,
    this.sampleRate = 44100,
    this.analysisWindow = 4096,
    this.minClarity = defaultMinClarity,
  });

  bool get isRunning => _isRunning;

  Future<void> start() async {
    if (_isRunning) return;

    _record.clear();
    _smoother.reset();

    try {
      if (!_isInitialized) {
        await _audioCapture.init();
        _isInitialized = true;
      }

      await _audioCapture.start(
        listener,
        (error) {
          // handle error
        },
        sampleRate: sampleRate,
        bufferSize: micBufferSize,
      );
      _isRunning = true;
    } catch (e) {
      // handle error
    }
  }

  /// Microphone callback. Runs the analysis inline rather than scheduling
  /// it: the work is synchronous anyway, and the version that deferred it
  /// had to drop any buffer that arrived mid-analysis — which now would
  /// punch a hole in [_record] and corrupt the next reading.
  void listener(dynamic obj) {
    if (!_isRunning || obj is! Float32List) return;

    _record.append(obj);
    _analyse();
  }

  void _analyse() {
    final window = _record.window;

    // Still filling after a start. Not a miss: there is no evidence either
    // way yet, and counting it as one would walk the smoother towards
    // declaring silence before the first note has been heard.
    if (window.length < _detector.minimumSamples) return;

    if (_rms(window) < silenceThreshold) {
      _emitMiss();
      return;
    }

    final estimate = _detector.estimate(window);

    if (!estimate.hasPitch ||
        estimate.clarity < minClarity ||
        estimate.frequency < minValidFrequency ||
        estimate.frequency > maxValidFrequency) {
      _emitMiss();
      return;
    }

    onFrequencyDetected(_smoother.accept(estimate.frequency));
  }

  static double _rms(Float32List samples) {
    if (samples.isEmpty) return 0;

    var sum = 0.0;
    for (var i = 0; i < samples.length; i++) {
      sum += samples[i] * samples[i];
    }
    return sqrt(sum / samples.length);
  }

  /// Reports a failed detection, letting the smoother decide whether that is
  /// enough to call the note gone.
  void _emitMiss() {
    final reading = _smoother.miss();
    if (reading != null) onFrequencyDetected(reading);
  }

  /// Drops the smoothing window. Call when its contents stop being
  /// meaningful — notably on a tuning change, where the readings in it were
  /// matched against targets that no longer apply.
  ///
  /// Leaves the audio record alone: raw audio does not care which tuning it
  /// is being measured against.
  void reset() => _smoother.reset();

  Future<void> stop() async {
    if (!_isRunning) return;
    _isRunning = false;
    _record.clear();
    _smoother.reset();
    await _audioCapture.stop();
  }

  void dispose() {
    stop();
  }

  /// Calculate the difference in cents between current and target frequency
  /// Cents = 1200 * log2(f1/f2)
  static double centsDifference(
    double currentFrequency,
    double targetFrequency,
  ) {
    if (currentFrequency <= 0 || targetFrequency <= 0) return 0;
    return 1200 * (log(currentFrequency / targetFrequency) / ln2);
  }

  /// Divisors tried against a raw detection before matching it to a target.
  ///
  /// YIN measures the period of the whole waveform, and a harmonic series
  /// keeps its period even when the fundamental is gone — measured, not
  /// assumed: attenuating E2's fundamental to nothing still reads 82.41Hz,
  /// so a phone mic's bass roll-off alone does not cause this. What does is
  /// a spectrum whose energy lands on even harmonics, where the waveform
  /// genuinely repeats twice per fundamental period and an 82.41Hz low E
  /// reads as 164.82Hz. Uncorrected that matches the D string 200 cents
  /// sharp, and the tuner sends the player the wrong way on the wrong
  /// string.
  ///
  /// Only divisors, never multipliers. A string can sound harmonics above
  /// its fundamental but not below it, so a reading *under* the true pitch
  /// is a string that needs tuning up — not something to correct away. (In
  /// Drop C, "correcting" a 110Hz reading up to the 220Hz A string would
  /// hide the fact that the player's 5th string is a whole tone sharp of
  /// its 98Hz target.)
  static const List<double> _harmonicDivisors = [1.0, 2.0, 3.0];

  /// How much closer, in cents, a corrected reading has to land before the
  /// correction is trusted. Without a margin, a string that is merely a long
  /// way out of tune gets "corrected" into a different string.
  static const double _harmonicCorrectionMargin = 35.0;

  /// Matches a detection to the closest of [targets], correcting for the
  /// case where YIN reported a harmonic instead of the fundamental.
  ///
  /// Distance is measured in cents, not Hz. A linear Hz comparison is biased
  /// towards the lower of two neighbouring targets, because a semitone is
  /// worth fewer Hz at the bottom of the range than at the top.
  ///
  /// Returns null only when there is nothing to match against. A reading far
  /// from every target still matches its nearest one — a badly out-of-tune
  /// string is exactly when the player needs to be told which string it is.
  ///
  /// One ambiguity this cannot resolve: a low E's third harmonic (247.2Hz)
  /// lands 2 cents from the B string's own target, so it is indistinguishable
  /// from a correctly played B. Nothing short of tracking harmonic structure
  /// across the whole spectrum separates those two.
  static PitchMatch? matchPitch(double frequency, List<double> targets) {
    if (frequency <= 0 || targets.isEmpty) return null;

    PitchMatch? best;
    for (final divisor in _harmonicDivisors) {
      final candidate = _nearestTarget(frequency / divisor, targets, divisor);

      // Divisor 1 is the raw reading, and it holds the match unless a
      // correction beats it by the full margin.
      if (best == null ||
          candidate.cents.abs() + _harmonicCorrectionMargin <
              best.cents.abs()) {
        best = candidate;
      }
    }
    return best;
  }

  static PitchMatch _nearestTarget(
    double frequency,
    List<double> targets,
    double divisor,
  ) {
    var index = 0;
    var cents = centsDifference(frequency, targets[0]);

    for (var i = 1; i < targets.length; i++) {
      final candidate = centsDifference(frequency, targets[i]);
      if (candidate.abs() < cents.abs()) {
        index = i;
        cents = candidate;
      }
    }

    return PitchMatch(
      index: index,
      frequency: frequency,
      cents: cents,
      harmonicCorrected: divisor != 1.0,
    );
  }
}
