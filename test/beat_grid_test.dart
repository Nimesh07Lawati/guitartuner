import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/view/screens/metronome_screen/metronome_controller.dart';

Duration ms(int value) => Duration(milliseconds: value);

void main() {
  group('steady running', () {
    test('beats land on an absolute grid', () {
      final grid = BeatGrid(ms(500));

      expect(grid.nextBeat, Duration.zero);
      grid.advance(Duration.zero);
      expect(grid.nextBeat, ms(500));
      grid.advance(ms(500));
      expect(grid.nextBeat, ms(1000));
    });

    test('a late beat does not push the ones after it', () {
      // The reason for an absolute grid: lateness must not accumulate, or
      // the tempo drifts over a long session. Three beats each sounded 12ms
      // late still leaves the fourth where it always belonged.
      final grid = BeatGrid(ms(500));

      grid.advance(ms(12));
      grid.advance(ms(512));
      grid.advance(ms(1012));

      expect(grid.nextBeat, ms(1500));
      expect(grid.beatsSounded, 3);
    });

    test('remaining time is never negative', () {
      final grid = BeatGrid(ms(500));
      grid.advance(Duration.zero);

      expect(grid.remainingFrom(ms(200)), ms(300));
      expect(grid.remainingFrom(ms(500)), Duration.zero);
      expect(grid.remainingFrom(ms(900)), Duration.zero,
          reason: 'an overdue beat must arm immediately, not in the past');
    });
  });

  group('stalls', () {
    test('ordinary lateness is not treated as a stall', () {
      final grid = BeatGrid(ms(500));
      final skipped = grid.advance(ms(400));

      expect(skipped, 0);
      expect(grid.nextBeat, ms(500));
    });

    test('a stall drops the slots that are gone and re-anchors', () {
      // The bug this fixes: the grid used to leave the next beat on its
      // original slot after a stall, so the recovery beat was followed by
      // whatever was left of a slot already missed — an audibly short gap on
      // top of the hiccup.
      final grid = BeatGrid(ms(500));

      // The beat due at 0 did not sound until 1200ms.
      final skipped = grid.advance(ms(1200));

      expect(skipped, 2,
          reason: '1200ms of stall swallowed two beats of musical time');
      expect(grid.nextBeat, ms(1700),
          reason: 'a full interval after the beat actually sounded');
      expect(grid.remainingFrom(ms(1200)), ms(500),
          reason: 'the gap after a stall must not be short');
    });

    test('a long stall accounts for all the time it swallowed', () {
      final grid = BeatGrid(ms(500));
      final skipped = grid.advance(ms(2600));

      expect(skipped, 5, reason: '2600ms is five whole beats at this tempo');
      expect(grid.nextBeat, ms(3100));
      expect(grid.beatsSounded, 6,
          reason: 'the bar count should track elapsed time, not beats heard');
    });

    test('dropped beats still count towards the bar', () {
      // A stall must not move the downbeat. Two beats' worth of silence
      // should leave the accent where the music would have put it.
      final grid = BeatGrid(ms(500));

      // Beat 0 of a 4/4 bar sounds on time.
      expect(grid.positionInBar(4), 0);
      grid.advance(Duration.zero);

      // Beat 1 sounds very late, swallowing beats 2 and 3.
      expect(grid.positionInBar(4), 1);
      grid.advance(ms(1600));

      expect(grid.positionInBar(4), 0,
          reason: 'the next beat should be the downbeat of the next bar');
    });

    test('never emits a burst of catch-up beats', () {
      // Whatever the stall, one advance consumes it. There is no state left
      // that would make the next few beats fire back to back.
      final grid = BeatGrid(ms(250));
      grid.advance(ms(10000));

      expect(grid.remainingFrom(ms(10000)), ms(250));
    });
  });

  group('tempo changes', () {
    test('the pending beat moves to the new interval', () {
      // So a tempo change is heard on the next beat rather than the one
      // after it.
      final grid = BeatGrid(ms(500));
      grid.advance(Duration.zero);
      expect(grid.nextBeat, ms(500));

      grid.retune(ms(300));
      expect(grid.nextBeat, ms(300));
      expect(grid.interval, ms(300));
    });

    test('repeated changes stay anchored to the last beat', () {
      final grid = BeatGrid(ms(500));
      grid.advance(ms(1000)); // sounded the beat at 1000, next at 1500

      grid.retune(ms(400));
      grid.retune(ms(300));
      grid.retune(ms(250));

      expect(grid.nextBeat, ms(1250),
          reason: 'one new interval after the 1000ms beat, not compounded');
    });
  });

  group('bars', () {
    test('position wraps with the time signature', () {
      final grid = BeatGrid(ms(500));

      final positions = <int>[];
      for (var i = 0; i < 9; i++) {
        positions.add(grid.positionInBar(4));
        grid.advance(Duration(milliseconds: 500 * i));
      }

      expect(positions, [0, 1, 2, 3, 0, 1, 2, 3, 0]);
    });

    test('restartBar puts the downbeat next without touching timing', () {
      // What a mid-play time signature change needs: a fresh bar, but no
      // disturbance to when the next beat sounds.
      final grid = BeatGrid(ms(500));
      grid.advance(Duration.zero);
      grid.advance(ms(500));
      expect(grid.positionInBar(4), 2);

      final pending = grid.nextBeat;
      grid.restartBar();

      expect(grid.positionInBar(3), 0);
      expect(grid.nextBeat, pending, reason: 'timing must be untouched');
    });

    test('reset clears both the schedule and the bar', () {
      final grid = BeatGrid(ms(500));
      grid.advance(ms(700));

      grid.reset();

      expect(grid.nextBeat, Duration.zero);
      expect(grid.beatsSounded, 0);
    });
  });
}
