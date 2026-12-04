import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/tuning_mode.dart';
import 'package:guitartuner/utils/audio_pitch_helper.dart';

List<double> _targets(TuningMode mode) =>
    mode.strings.map((s) => s.frequency).toList();

/// Shifts a frequency by [cents], for simulating a string that is out of tune
/// by a known amount.
double _detune(double frequency, double cents) =>
    frequency * pow(2, cents / 1200);

void main() {
  group('harmonic correction', () {
    test('a second harmonic reads as the fundamental it came from', () {
      // The case this exists for: a phone mic rolls off below ~100Hz, so the
      // low E's fundamental is often weaker than its own octave and YIN
      // returns 164.8Hz. Uncorrected that matches the D string 200 cents
      // sharp, and the tuner sends the player the wrong way on the wrong
      // string.
      final match = AudioPitchHelper.matchPitch(
        82.41 * 2,
        _targets(TuningMode.standard),
      )!;

      expect(match.index, 0, reason: 'should be the low E string');
      expect(match.frequency, closeTo(82.41, 0.01));
      expect(match.cents, closeTo(0, 1));
      expect(match.harmonicCorrected, isTrue);
    });

    test('a slightly off second harmonic keeps its own error', () {
      // A low E 20 cents flat, heard an octave up. The correction must
      // recover the fundamental without flattening the error to zero —
      // the error is the whole point of the reading.
      final heard = _detune(82.41, -20) * 2;
      final match = AudioPitchHelper.matchPitch(
        heard,
        _targets(TuningMode.standard),
      )!;

      expect(match.index, 0);
      expect(match.cents, closeTo(-20, 1));
      expect(match.harmonicCorrected, isTrue);
    });

    test('an out-of-tune string is not corrected into another string', () {
      // 40 cents flat on the low E is a normal thing to be. It has to stay
      // the low E, reading flat, rather than being explained away as a
      // harmonic of something else.
      final match = AudioPitchHelper.matchPitch(
        _detune(82.41, -40),
        _targets(TuningMode.standard),
      )!;

      expect(match.index, 0);
      expect(match.cents, closeTo(-40, 1));
      expect(match.harmonicCorrected, isFalse);
    });

    test('a string that is a whole tone sharp is not read as an octave up', () {
      // Drop C's 5th string targets G2 (98Hz). A player who has not dropped
      // it yet is sounding A2 (110Hz) — which is exactly an octave below the
      // 220Hz A string also in this tuning. Matching it to that A string
      // would hide the fact that string 5 needs to come down 200 cents,
      // which is why only divisors are tried and never multipliers.
      final match = AudioPitchHelper.matchPitch(110, _targets(TuningMode.dropC))!;

      expect(match.index, 1, reason: 'should be the 5th string, G2');
      expect(match.cents, closeTo(200, 1));
      expect(match.harmonicCorrected, isFalse);
    });

    test('known limitation: a low E third harmonic is read as the B string', () {
      // 82.41 * 3 = 247.2Hz, which sits 2 cents from the B string's own
      // target. No single-pitch method can separate those two, so this is
      // pinned as documentation rather than left to be discovered as a bug.
      final match = AudioPitchHelper.matchPitch(
        82.41 * 3,
        _targets(TuningMode.standard),
      )!;

      expect(match.index, 4, reason: 'the B string');
      expect(match.harmonicCorrected, isFalse);
    });
  });

  group('target matching', () {
    test('measures distance in cents, not Hz', () {
      // 95.7Hz is 13.3Hz above the low E and 14.3Hz below the A, so a linear
      // comparison calls it an E. In cents it is 259 above the E and 241
      // below the A, so it is an A — which is the one that matches what the
      // player hears, since a semitone is worth fewer Hz low down.
      final match = AudioPitchHelper.matchPitch(
        95.7,
        _targets(TuningMode.standard),
      )!;

      expect(match.index, 1, reason: 'should be the A string');
    });

    test('returns null when there is nothing to match', () {
      expect(AudioPitchHelper.matchPitch(0, _targets(TuningMode.standard)), isNull);
      expect(AudioPitchHelper.matchPitch(110, const []), isNull);
    });
  });

  group('PitchSmoother', () {
    test('averages steady readings', () {
      final smoother = PitchSmoother();

      expect(smoother.accept(110.0), closeTo(110, 0.001));
      smoother.accept(110.4);
      expect(smoother.accept(109.6), closeTo(110, 0.001));
    });

    test('small jitter does not restart the window', () {
      final smoother = PitchSmoother();

      for (var i = 0; i < PitchSmoother.windowSize; i++) {
        smoother.accept(110.0);
      }
      final reading = smoother.accept(111.0);

      expect(smoother.windowLength, PitchSmoother.windowSize);
      expect(reading, closeTo(110, 0.001), reason: 'jitter should be smoothed');
    });

    test('a new note restarts the window instead of blending', () {
      // The bug this guards: with a window still full of low E readings, the
      // first reading of the high E used to come out as their median, around
      // 206Hz, which auto-detect matched to G. The player saw the wrong
      // string for as long as the window took to turn over.
      final smoother = PitchSmoother();

      for (var i = 0; i < PitchSmoother.windowSize; i++) {
        smoother.accept(82.41);
      }

      expect(smoother.accept(329.63), closeTo(329.63, 0.001));
      expect(smoother.windowLength, 1);
    });

    test('a miss holds the reading, then reports silence once', () {
      final smoother = PitchSmoother();
      smoother.accept(110.0);

      // Grace period: notes decay unevenly and single buffers fail mid-note,
      // so the display should not flicker on the first failure.
      for (var i = 1; i < PitchSmoother.missesBeforeSilence; i++) {
        expect(smoother.miss(), isNull, reason: 'miss $i is inside the grace period');
      }

      expect(
        smoother.miss(),
        AudioPitchHelper.noPitch,
        reason: 'the note has to be declared gone',
      );
      expect(smoother.windowLength, 0);

      // And not again — one report per note, not one per buffer of silence.
      for (var i = 0; i < 10; i++) {
        expect(smoother.miss(), isNull);
      }
    });

    test('never reports a frequency from a failed detection', () {
      final smoother = PitchSmoother();
      smoother.accept(82.41);
      smoother.accept(82.41);

      for (var i = 0; i < 20; i++) {
        final reading = smoother.miss();
        expect(
          reading == null || reading == AudioPitchHelper.noPitch,
          isTrue,
          reason: 'a miss is not evidence of a pitch',
        );
      }
    });

    test('silence clears the window, so the next note starts clean', () {
      final smoother = PitchSmoother();
      smoother.accept(82.41);
      for (var i = 0; i < PitchSmoother.missesBeforeSilence; i++) {
        smoother.miss();
      }

      expect(smoother.accept(329.63), closeTo(329.63, 0.001));
    });

    test('reset drops the window without reporting anything', () {
      final smoother = PitchSmoother();
      smoother.accept(110.0);
      smoother.reset();

      expect(smoother.windowLength, 0);
      expect(smoother.miss(), isNull);
      expect(smoother.accept(329.63), closeTo(329.63, 0.001));
    });
  });

  group('AudioRecord', () {
    Float32List ramp(int from, int count) =>
        Float32List.fromList(
            List.generate(count, (i) => (from + i).toDouble()));

    test('fills from the back, so a partial record is the newest audio', () {
      final record = AudioRecord(10);
      expect(record.length, 0);

      record.append(ramp(0, 4));
      expect(record.length, 4);
      expect(record.window, [0, 1, 2, 3]);

      record.append(ramp(4, 3));
      expect(record.length, 7);
      expect(record.window, [0, 1, 2, 3, 4, 5, 6]);
    });

    test('keeps the newest samples once full', () {
      final record = AudioRecord(5);
      record.append(ramp(0, 5));
      expect(record.window, [0, 1, 2, 3, 4]);

      record.append(ramp(5, 2));
      expect(record.length, 5);
      expect(record.window, [2, 3, 4, 5, 6],
          reason: 'the two oldest should have been displaced');

      record.append(ramp(7, 1));
      expect(record.window, [3, 4, 5, 6, 7]);
    });

    test('a buffer longer than the record keeps only its tail', () {
      final record = AudioRecord(4);
      record.append(ramp(0, 10));

      expect(record.length, 4);
      expect(record.window, [6, 7, 8, 9]);
    });

    test('a buffer exactly the size of the record replaces it', () {
      final record = AudioRecord(4);
      record.append(ramp(0, 2));
      record.append(ramp(100, 4));

      expect(record.window, [100, 101, 102, 103]);
    });

    test('consecutive windows overlap, which is the point', () {
      // Each analysis should share most of its audio with the one before,
      // so readings arrive per buffer rather than per window.
      final record = AudioRecord(10);
      record.append(ramp(0, 10));
      final first = List<double>.from(record.window);

      record.append(ramp(10, 3));
      final second = record.window;

      expect(second.length, 10);
      expect(second.sublist(0, 7), first.sublist(3));
    });

    test('clear empties it', () {
      final record = AudioRecord(4);
      record.append(ramp(0, 4));
      record.clear();

      expect(record.length, 0);
      expect(record.window, isEmpty);
    });

    test('ignores an empty buffer', () {
      final record = AudioRecord(4);
      record.append(ramp(0, 2));
      record.append(Float32List(0));

      expect(record.window, [0, 1]);
    });
  });
}
