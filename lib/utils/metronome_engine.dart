import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:guitartuner/utils/audio_service.dart';

/// The schedule of beats, as absolute times measured from the moment Start
/// was pressed.
///
/// Beats sit on a fixed grid rather than being spaced from each other, so a
/// single late beat cannot push the ones after it and the tempo holds over a
/// long session. The cost of that choice is worth stating: the gap *after* a
/// late beat is short by however late it was, because the grid pulls the
/// next beat back to where it always belonged. Reducing lateness therefore
/// matters more than any catch-up scheme could.
///
/// Split out from [MetronomeEngine] so the scheduling arithmetic can be
/// tested without a real clock or a real audio device.
class BeatGrid {
  BeatGrid(this.interval);

  /// Spacing between beats.
  Duration interval;

  /// When the next beat falls due, measured from Start.
  Duration nextBeat = Duration.zero;

  /// Beats sounded since the bar last restarted. Only its remainder against
  /// the time signature is used — that is what places the accent.
  int beatsSounded = 0;

  /// Zero-based position of the next beat within a bar of [beatsPerBar].
  int positionInBar(int beatsPerBar) => beatsSounded % beatsPerBar;

  /// Time from [now] until the next beat is due, never negative.
  Duration remainingFrom(Duration now) {
    final remaining = nextBeat - now;
    return remaining > Duration.zero ? remaining : Duration.zero;
  }

  /// Moves to the following slot, having just sounded the due beat at [now].
  ///
  /// Returns the number of beats skipped, which is zero in the normal case.
  int advance(Duration now) {
    beatsSounded++;
    nextBeat += interval;

    if (nextBeat > now) return 0;

    // A whole beat or more behind: this is a stall, not ordinary lateness.
    // Sounding the slots in between would be a burst of catch-up clicks, so
    // they are abandoned and the grid is re-anchored to this moment, which
    // makes the next gap a full interval instead of the remainder of a slot
    // that has already gone.
    //
    // Re-anchoring shifts the grid's phase for good, and that is the
    // intended trade: nothing can hear absolute phase, but a gap shorter
    // than the interval is audible as the tempo lurching.
    //
    // The bar count moves on by however many whole beats of real time the
    // stall swallowed, so the accent stays with elapsed time rather than
    // sliding to wherever the interruption happened to end.
    final behind = now - nextBeat;
    final dropped = behind.inMicroseconds ~/ interval.inMicroseconds + 1;

    beatsSounded += dropped;
    nextBeat = now + interval;

    return dropped;
  }

  /// Changes the tempo, moving the pending beat to one *new* interval after
  /// the last one so the change is heard on the next beat rather than the
  /// one after it.
  void retune(Duration newInterval) {
    nextBeat = nextBeat - interval + newInterval;
    interval = newInterval;
  }

  /// Makes the next beat a downbeat, without touching its timing.
  void restartBar() => beatsSounded = 0;

  void reset() {
    nextBeat = Duration.zero;
    beatsSounded = 0;
  }
}

/// Called as each beat sounds, with its zero-based position in the bar and
/// the engine clock's reading at that moment.
///
/// [elapsed] is when the beat actually sounded, not the grid slot it was
/// aimed at. The recorder logs these to place clicks in a finished clip, so
/// what it needs is where the sound really landed.
typedef BeatCallback = void Function(int positionInBar, Duration elapsed);

/// The metronome itself: a clock, a [BeatGrid], the click player, and the
/// tempo it is all running at.
///
/// Extracted from `MetronomeController` so the capture screen can run the
/// same metronome without duplicating any of it. Deliberately not a
/// [ChangeNotifier] — it reports through [onChange] and [onBeat] instead, so
/// whichever controller owns it decides what a change means for its screen.
class MetronomeEngine {
  MetronomeEngine({this.onChange, this.onBeat});

  /// Something a screen would want to repaint has changed: the tempo, the
  /// time signature, whether it is playing, or whether audio finished
  /// loading. Never fired for a beat — that is [onBeat]'s job.
  VoidCallback? onChange;

  /// Fired on every beat. See [BeatCallback].
  BeatCallback? onBeat;

  static const int minBpm = 40;
  static const int maxBpm = 240;

  int bpm = 120;
  int timeSignature = 4;
  bool isPlaying = false;

  /// Which beat of the bar is sounding, 1-based, or 0 when nothing is.
  ///
  /// Deliberately a notifier of its own instead of something [onChange]
  /// reports, because it is the one value that changes on every beat.
  /// Folding it in rebuilt the entire screen several times a second — app
  /// bar, BPM card, time-signature dropdown and all — on the same isolate as
  /// the scheduler, which made the beats it was announcing late. Only the
  /// widgets that actually show the beat listen to this.
  ///
  /// The capture screen needs this split at least as badly as the metronome
  /// screen does: a camera preview must not be rebuilt on every click.
  final ValueNotifier<int> currentBeat = ValueNotifier(0);

  final MetronomeAudioService _audioService = MetronomeAudioService();

  final Stopwatch _clock = Stopwatch();
  late final BeatGrid _grid = BeatGrid(_intervalFor(bpm));

  /// Armed for one beat at a time, aimed at that beat's place on the grid.
  ///
  /// This replaced a 5ms `Timer.periodic` that polled the clock and fired
  /// any beat that had come due. Polling put a floor under the error: a beat
  /// could only sound on a tick, so it was late by 0-5ms depending on how
  /// the tempo divided into 5ms, and only the fourteen tempos between 40 and
  /// 240 whose interval is a whole number of 5ms steps — 120 among them —
  /// escaped the wobble entirely. Measured inter-beat spread went from
  /// 6.5-10.5ms to 2.6-3.8ms with this, idle or under load.
  Timer? _beatTimer;

  bool _disposed = false;

  bool get isAudioLoaded => _audioService.isLoaded;
  Duration get beatInterval => _grid.interval;

  /// How long this engine's clock has been running, which is time since the
  /// metronome last started rather than time since the screen opened.
  Duration get elapsed => _clock.elapsed;

  static Duration _intervalFor(int bpm) =>
      Duration(microseconds: (60000000 / bpm).round());

  /// Loads the click pool. Carries a deliberate ~400ms warm-up (see
  /// [MetronomeAudioService]), so call it when the screen opens and never
  /// on the tap that is supposed to start a beat or a take.
  Future<void> initialize() async {
    await _audioService.initialize();
    if (_disposed) return;
    onChange?.call();
  }

  void start() {
    if (!isAudioLoaded || isPlaying) return;

    isPlaying = true;
    _grid.reset();

    _clock
      ..reset()
      ..start();

    onChange?.call();

    // Sound the downbeat here rather than arming a zero-length timer for it,
    // so the first click lands when the button is pressed instead of an
    // event loop turn later.
    _fireBeat();
  }

  void stop() {
    if (!isPlaying) return;

    isPlaying = false;

    _beatTimer?.cancel();
    _beatTimer = null;

    _clock
      ..stop()
      ..reset();

    currentBeat.value = 0;
    _audioService.stopAll();

    onChange?.call();
  }

  /// Sounds the beat that is due, moves the grid on, and arms the next beat.
  void _fireBeat() {
    if (!isPlaying) return;

    final position = _grid.positionInBar(timeSignature);
    currentBeat.value = position + 1;

    if (position == 0) {
      _audioService.playFirstBeat();
    } else {
      _audioService.playFollowUpBeat();
    }

    final now = _clock.elapsed;

    // After the click is already on its way, so a listener that takes its
    // time cannot delay the sound it is being told about.
    onBeat?.call(position, now);

    _grid.advance(now);
    _armTimer();
  }

  void _armTimer() {
    // Dart truncates a timer's duration to whole milliseconds, so this can
    // fire up to 1ms early. That is well inside the jitter of the event loop
    // itself, and measurably tighter than waiting for a poll.
    _beatTimer = Timer(_grid.remainingFrom(_clock.elapsed), _fireBeat);
  }

  void incrementBpm() => setBpm(bpm + 1);

  void decrementBpm() => setBpm(bpm - 1);

  void setBpm(int value) {
    final next = value.clamp(minBpm, maxBpm);
    if (next == bpm) return;

    bpm = next;
    _grid.retune(_intervalFor(bpm));

    if (isPlaying) {
      _beatTimer?.cancel();
      _armTimer();
    }

    onChange?.call();
  }

  void setTimeSignature(int value) {
    if (value < 1 || value > 16 || value == timeSignature) return;

    timeSignature = value;

    // Start a fresh bar. The accent is placed by the beat count's remainder
    // against the time signature, so carrying the old count over drops the
    // downbeat somewhere arbitrary in the new bar: switching 4/4 to 3/4
    // mid-play used to put the emphasis on beat 2 or 3 until the two counts
    // happened to realign.
    _grid.restartBar();
    if (!isPlaying) currentBeat.value = 0;

    onChange?.call();
  }

  void dispose() {
    _disposed = true;
    onChange = null;
    onBeat = null;
    _beatTimer?.cancel();
    _clock.stop();
    currentBeat.dispose();
    _audioService.dispose();
  }
}
