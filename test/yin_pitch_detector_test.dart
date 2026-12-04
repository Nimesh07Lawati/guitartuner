import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/tuning_mode.dart';
import 'package:guitartuner/utils/audio_pitch_helper.dart';
import 'package:guitartuner/utils/yin_pitch_detector.dart';

const _sampleRate = 44100.0;

/// Amplitudes of a plucked string's first six harmonics, roughly.
const _plucked = [1.0, 0.6, 0.4, 0.25, 0.15, 0.1];

YinPitchDetector _detector({
  int windowSize = 4096,
  double admissionThreshold = 0.20,
}) =>
    YinPitchDetector(
      sampleRate: _sampleRate,
      minFrequency: AudioPitchHelper.minValidFrequency,
      maxFrequency: AudioPitchHelper.maxValidFrequency,
      windowSize: windowSize,
      admissionThreshold: admissionThreshold,
    );

Float32List _tone(
  double frequency, {
  int length = 6000,
  List<double> harmonics = _plucked,
  double noise = 0,
  double fundamentalGain = 1.0,
  double decaySeconds = 0,
  int seed = 7,
}) {
  final random = Random(seed);
  final out = Float32List(length);

  for (var i = 0; i < length; i++) {
    var value = 0.0;
    for (var h = 0; h < harmonics.length; h++) {
      final gain = harmonics[h] * (h == 0 ? fundamentalGain : 1.0);
      // Harmonics are given a phase offset so the waveform is not
      // artificially symmetric, which would flatter the interpolation.
      value += gain * sin(2 * pi * frequency * (h + 1) * i / _sampleRate + 0.3 * h);
    }
    if (decaySeconds > 0) value *= exp(-i / (_sampleRate * decaySeconds));
    if (noise > 0) value += noise * (random.nextDouble() * 2 - 1);
    out[i] = value * 0.3;
  }

  return out;
}

double _cents(double from, double to) => 1200 * log(from / to) / ln2;

void main() {
  group('accuracy', () {
    test('reads every standard target to within a cent', () {
      final detector = _detector();

      for (final string in TuningMode.standard.strings) {
        for (final detune in [-45.0, -12.0, -3.0, 0.0, 7.0, 40.0]) {
          final expected = string.frequency * pow(2, detune / 1200);
          final estimate = detector.estimate(_tone(expected.toDouble()));

          expect(estimate.hasPitch, isTrue, reason: '${string.name} $detune c');
          expect(
            _cents(estimate.frequency, expected.toDouble()).abs(),
            lessThan(1.0),
            reason: '${string.name} detuned $detune cents read as '
                '${estimate.frequency}Hz',
          );
        }
      }
    });

    test('resolves the high E far finer than one lag step', () {
      // The point of the sub-sample refinement. At 329.63Hz a period is
      // 133.8 samples, so stepping the lag by one whole sample moves the
      // reading 12.9 cents — an integer-period detector cannot place a note
      // inside a tuner's +/-2 cent window at all, and would show a worst
      // case of 6.4 cents here.
      final detector = _detector();
      var worst = 0.0;

      // Sweep across a whole lag step, so the true period lands at every
      // fractional offset between two integer lags.
      for (var cents = 0.0; cents < 13.0; cents += 0.5) {
        final expected = 329.63 * pow(2, cents / 1200);
        final estimate = detector.estimate(_tone(expected.toDouble()));
        final error = _cents(estimate.frequency, expected.toDouble()).abs();
        if (error > worst) worst = error;
      }

      expect(worst, lessThan(2.0), reason: 'worst error across a lag step');
    });

    test('a decaying note stays accurate', () {
      final detector = _detector();

      for (final decay in [1.0, 0.4, 0.2, 0.1]) {
        final estimate = detector.estimate(
          _tone(82.41, decaySeconds: decay),
        );
        expect(_cents(estimate.frequency, 82.41).abs(), lessThan(2.0),
            reason: 'decay ${decay}s');
      }
    });

    test('analyses the end of the buffer, not the start', () {
      // Latency: microphone callbacks are long, and reading from the front
      // of the record would report what the player did a buffer ago. The
      // first half of this buffer is an A, the second half a note an octave
      // up; the reading has to be the newer one.
      final detector = _detector(windowSize: 2048);
      final first = _tone(110.0, length: 6000);
      final second = _tone(220.0, length: 6000, seed: 11);
      final spliced = Float32List(6000);
      for (var i = 0; i < 6000; i++) {
        spliced[i] = i < 3000 ? first[i] : second[i];
      }

      final estimate = detector.estimate(spliced);
      expect(_cents(estimate.frequency, 220.0).abs(), lessThan(5.0));
    });
  });

  group('lag range', () {
    test('ignores anything outside the guitar range', () {
      final detector = _detector();

      // Above: a high harmonic or a pick squeal. Below: handling noise or
      // room rumble. Neither is a string being tuned, and the old detector
      // searched every lag up to half its window, so both were fair game.
      expect(detector.estimate(_tone(1000.0)).hasPitch, isFalse);
      expect(detector.estimate(_tone(45.0)).hasPitch, isFalse);
    });

    test('still reaches the lowest target we ship', () {
      final detector = _detector();
      final lowest = TuningMode.dropC.lowestFrequency;

      final estimate = detector.estimate(_tone(lowest));
      expect(estimate.hasPitch, isTrue);
      expect(_cents(estimate.frequency, lowest).abs(), lessThan(1.0));
    });
  });

  group('confidence', () {
    test('clarity falls as the signal degrades', () {
      final detector = _detector();

      var previous = 1.1;
      for (final noise in [0.0, 0.25, 0.5, 0.7]) {
        final estimate = detector.estimate(_tone(146.83, noise: noise));
        expect(estimate.clarity, lessThan(previous),
            reason: 'noise $noise should be less clear than the step before');
        previous = estimate.clarity;
      }
    });

    test('the gate rejects a window with no note left in it', () {
      // What clarity is good for. A window that catches only the tail of a
      // pluck has little periodic content left, and its reading is wrong by
      // far more than a tuner can show.
      final detector = _detector();

      final usable = detector.estimate(_tone(110.0, decaySeconds: 0.08));
      expect(usable.clarity,
          greaterThan(AudioPitchHelper.defaultMinClarity));
      expect(_cents(usable.frequency, 110.0).abs(), lessThan(2.0));

      final spent = detector.estimate(_tone(110.0, decaySeconds: 0.012));
      expect(spent.clarity, lessThan(AudioPitchHelper.defaultMinClarity));
      expect(_cents(spent.frequency, 110.0).abs(), greaterThan(10.0));
    });

    test('known limitation: clarity cannot see two strings beating', () {
      // Pinned because it is the obvious thing to reach for and it does not
      // work. Two strings close together are almost perfectly periodic, just
      // not at either of their frequencies, so the reading is confidently
      // wrong and no clarity threshold separates it from a good one. The
      // median in PitchSmoother is the defence against this, not the gate.
      final detector = _detector();

      final a = _tone(110.0);
      final b = _tone(112.0, seed: 21);
      final beating = Float32List(a.length);
      for (var i = 0; i < beating.length; i++) {
        beating[i] = a[i] + b[i];
      }

      final estimate = detector.estimate(beating);
      expect(estimate.clarity,
          greaterThan(AudioPitchHelper.defaultMinClarity));
      expect(_cents(estimate.frequency, 110.0).abs(), greaterThan(10.0));
    });

    test('rejects noise outright', () {
      final detector = _detector();
      final random = Random(3);
      final noise = Float32List(6000);
      for (var i = 0; i < noise.length; i++) {
        noise[i] = (random.nextDouble() * 2 - 1) * 0.3;
      }

      final estimate = detector.estimate(noise);
      expect(estimate.hasPitch, isFalse);
      expect(estimate.clarity, 0);
    });

    test('rejects two strings sounding at once', () {
      // A strum has no single period, and a tuner that reports one is
      // reporting a fiction.
      final detector = _detector();

      for (final pair in [
        [82.41, 110.0],
        [196.0, 246.94],
      ]) {
        final a = _tone(pair[0]);
        final b = _tone(pair[1], seed: 21);
        final mix = Float32List(a.length);
        for (var i = 0; i < mix.length; i++) {
          mix[i] = a[i] + b[i];
        }

        expect(detector.estimate(mix).hasPitch, isFalse,
            reason: '${pair[0]} + ${pair[1]}');
      }
    });

    test('the admission threshold is a real knob', () {
      // The reason for vendoring YIN at all: the previous implementation
      // fixed this at 0.20 and exposed no way to change it, while reporting
      // a probability that 0.20 bounded above 0.80 — so no caller-side gate
      // below 0.80 could reject anything.
      final signal = _tone(146.83, noise: 0.8);

      expect(_detector(admissionThreshold: 0.20).estimate(signal).hasPitch,
          isTrue);
      expect(_detector(admissionThreshold: 0.02).estimate(signal).hasPitch,
          isFalse);
    });
  });

  group('buffer length', () {
    test('works with whatever the platform delivers', () {
      // The Android side of flutter_audio_capture ignores the buffer size we
      // ask for and uses AudioRecord.getMinBufferSize, so the length is not
      // ours to assume. Short buffers get a shorter window rather than an
      // exception — the previous detector threw, and the throw was swallowed,
      // which would have presented as a tuner that silently never read.
      final detector = _detector();

      for (final length in [
        detector.minimumSamples,
        detector.minimumSamples + 500,
        detector.samplesNeeded,
        detector.samplesNeeded * 2,
      ]) {
        final estimate = detector.estimate(_tone(110.0, length: length));
        expect(estimate.hasPitch, isTrue, reason: 'length $length');
        expect(_cents(estimate.frequency, 110.0).abs(), lessThan(1.0),
            reason: 'length $length');
      }
    });

    test('declines to guess below the minimum window', () {
      final detector = _detector();
      final tooShort = _tone(110.0, length: detector.minimumSamples - 1);

      expect(detector.estimate(tooShort).hasPitch, isFalse);
    });
  });

  group('octave handling', () {
    test('a missing fundamental does not move the period', () {
      // Worth pinning, because the opposite is widely assumed. A harmonic
      // series repeats at its fundamental period whether or not the
      // fundamental itself is present, so a microphone's bass roll-off does
      // not by itself cause an octave error.
      final detector = _detector();

      for (final gain in [1.0, 0.3, 0.05, 0.0]) {
        final estimate = detector.estimate(
          _tone(82.41, fundamentalGain: gain),
        );
        expect(_cents(estimate.frequency, 82.41).abs(), lessThan(1.0),
            reason: 'fundamental gain $gain');
      }
    });

    test('an even-harmonic spectrum reads an octave up, and is corrected', () {
      // This is the case that genuinely halves the period: with energy only
      // on even harmonics the waveform really does repeat twice per
      // fundamental period. End to end with the matching layer, it still
      // has to come out as the low E.
      final detector = _detector();
      final estimate = detector.estimate(
        _tone(82.41, harmonics: const [0, 1.0, 0, 0.5, 0, 0.3]),
      );

      expect(_cents(estimate.frequency, 164.82).abs(), lessThan(1.0),
          reason: 'the detector should see the octave');

      final match = AudioPitchHelper.matchPitch(
        estimate.frequency,
        TuningMode.standard.strings.map((s) => s.frequency).toList(),
      )!;
      expect(match.index, 0, reason: 'the low E string');
      expect(match.harmonicCorrected, isTrue);
      expect(match.cents.abs(), lessThan(1.0));
    });
  });
}
