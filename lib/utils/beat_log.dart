/// Where every click fell, measured from the start of the recording.
///
/// The engine's clock cannot answer this on its own. It is reset each time
/// the metronome starts, so it counts from the first click, whereas a clip
/// starts earlier — the camera is deliberately rolling before the count-in
/// begins — and it restarts from zero if the metronome is switched off and
/// on again mid-take. This holds the offset between the two clocks and does
/// the conversion.
///
/// Offsets are converted as each beat arrives rather than reconstructed from
/// the tempo afterwards, so a tempo change or a stall during the take is
/// recorded as it actually happened.
class BeatLog {
  final List<Duration> _beats = [];

  Duration _anchor = Duration.zero;
  Duration? _firstAnchor;
  int _countInBeats = 0;

  /// The metronome started at [recordingElapsed] into the take, counting in
  /// [countInBeats] clicks at [beatInterval] before the music is meant to
  /// begin.
  ///
  /// Called again if the metronome is restarted mid-take. Only the first
  /// call sets [musicStart] — once the player has counted in and started
  /// playing, the music's beginning is a fact about the clip and does not
  /// move because the click was toggled later.
  void anchor(
    Duration recordingElapsed, {
    int countInBeats = 0,
    Duration beatInterval = Duration.zero,
  }) {
    _anchor = recordingElapsed;

    if (_firstAnchor != null) return;
    _firstAnchor = recordingElapsed;
    _countInBeats = countInBeats;
    _musicStart = recordingElapsed + beatInterval * countInBeats;
  }

  Duration? _musicStart;

  /// A beat sounded at [metronomeElapsed] by the engine's clock.
  void addBeat(Duration metronomeElapsed) {
    _beats.add(_anchor + metronomeElapsed);
  }

  /// Every click's offset from the start of the clip, in order.
  List<Duration> get beats => List.unmodifiable(_beats);

  List<int> get beatOffsetsMs => [
    for (final beat in _beats) beat.inMilliseconds,
  ];

  /// Where the music is expected to begin: the end of the count-in bar.
  ///
  /// Zero when the metronome never ran, which is the honest answer — with no
  /// click there was nothing to count in against, so the music starts
  /// wherever the clip does.
  Duration get musicStart => _musicStart ?? Duration.zero;

  /// How many clicks were counted in before the music was meant to start.
  int get countInBeats => _countInBeats;

  /// Whether the metronome ever ran during this take.
  bool get hasBeats => _firstAnchor != null;

  void reset() {
    _beats.clear();
    _anchor = Duration.zero;
    _firstAnchor = null;
    _musicStart = null;
    _countInBeats = 0;
  }
}
