import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/utils/beat_log.dart';
import 'package:guitartuner/utils/metronome_engine.dart';

Duration ms(int value) => Duration(milliseconds: value);

/// Runs [grid] forward [beats] times with no lateness, feeding each beat
/// into [log] the way the engine does — which is the point of driving the
/// real [BeatGrid] here rather than making the offsets up: the log has to
/// agree with the scheduler that actually places the clicks.
void playBeats(BeatGrid grid, BeatLog log, int beats) {
  for (var i = 0; i < beats; i++) {
    final due = grid.nextBeat;
    log.addBeat(due);
    grid.advance(due);
  }
}

void main() {
  group('recording-relative offsets', () {
    test('a beat is offset by how late the metronome started', () {
      final log = BeatLog();

      // The camera rolled for 300ms before the count-in began.
      log.anchor(ms(300), countInBeats: 4, beatInterval: ms(500));

      log.addBeat(Duration.zero);
      log.addBeat(ms(500));
      log.addBeat(ms(1000));

      expect(log.beatOffsetsMs, [300, 800, 1300]);
    });

    test('music starts at the end of the count-in bar', () {
      final log = BeatLog()
        ..anchor(ms(300), countInBeats: 4, beatInterval: ms(500));

      // 300ms of camera lead-in, then four beats of 500ms.
      expect(log.musicStart, ms(2300));
      expect(log.countInBeats, 4);
    });

    test('with no metronome there is nothing to count in against', () {
      final log = BeatLog();

      expect(log.hasBeats, isFalse);
      expect(log.beatOffsetsMs, isEmpty);
      expect(log.musicStart, Duration.zero);
      expect(log.countInBeats, 0);
    });

    test('offsets follow the grid the clicks were actually placed on', () {
      final grid = BeatGrid(ms(500));
      final log = BeatLog()..anchor(ms(120), beatInterval: ms(500));

      playBeats(grid, log, 4);

      expect(log.beatOffsetsMs, [120, 620, 1120, 1620]);
    });
  });

  group('a tempo change mid-take', () {
    test('is recorded as it happened, not as the final tempo', () {
      final grid = BeatGrid(ms(500));
      final log = BeatLog()..anchor(Duration.zero, beatInterval: ms(500));

      playBeats(grid, log, 2);

      // 120bpm to 150bpm. The grid moves the pending beat to one *new*
      // interval after the last, so the change is heard on the next beat.
      grid.retune(ms(400));
      playBeats(grid, log, 3);

      expect(log.beatOffsetsMs, [0, 500, 900, 1300, 1700]);

      // The whole reason the log exists: 150bpm alone would reconstruct
      // these as 0, 400, 800, 1200, 1600 and every click would be in the
      // wrong place.
      expect(log.beatOffsetsMs, isNot([0, 400, 800, 1200, 1600]));
    });
  });

  group('a stall mid-take', () {
    test('logs the beats that sounded and not the ones abandoned', () {
      final grid = BeatGrid(ms(500));
      final log = BeatLog()..anchor(Duration.zero, beatInterval: ms(500));

      playBeats(grid, log, 2);

      // The isolate stalls and the beat due at 1000ms does not fire until
      // 2600ms. The grid abandons the slots in between rather than firing a
      // burst of catch-up clicks, so they were never heard and must not be
      // logged.
      log.addBeat(ms(2600));
      grid.advance(ms(2600));

      playBeats(grid, log, 1);

      expect(log.beatOffsetsMs, [0, 500, 2600, 3100]);
    });
  });

  group('the click toggled during a take', () {
    test('later beats are offset by the restart, not the first start', () {
      final log = BeatLog()
        ..anchor(ms(200), countInBeats: 4, beatInterval: ms(500));

      log.addBeat(Duration.zero);
      log.addBeat(ms(500));

      // The click is switched off and on again 10s into the take. The
      // engine's clock restarts from zero, so without re-anchoring these
      // would be logged back at the beginning of the clip.
      log.anchor(ms(10000), countInBeats: 4, beatInterval: ms(500));
      log.addBeat(Duration.zero);
      log.addBeat(ms(500));

      expect(log.beatOffsetsMs, [200, 700, 10000, 10500]);
    });

    test('the music still starts where it first did', () {
      final log = BeatLog()
        ..anchor(ms(200), countInBeats: 4, beatInterval: ms(500));

      final firstMusicStart = log.musicStart;

      log.anchor(ms(10000), countInBeats: 3, beatInterval: ms(400));

      expect(
        log.musicStart,
        firstMusicStart,
        reason: 'once the player has counted in and started playing, where '
            'the music begins is a fact about the clip',
      );
      expect(log.countInBeats, 4);
    });
  });

  test('reset clears the anchor as well as the beats', () {
    final log = BeatLog()
      ..anchor(ms(500), countInBeats: 4, beatInterval: ms(500))
      ..addBeat(Duration.zero);

    log.reset();

    expect(log.hasBeats, isFalse);
    expect(log.beats, isEmpty);
    expect(log.musicStart, Duration.zero);

    // A fresh take must not inherit the previous one's offset.
    log.anchor(Duration.zero);
    log.addBeat(ms(100));
    expect(log.beatOffsetsMs, [100]);
  });
}
