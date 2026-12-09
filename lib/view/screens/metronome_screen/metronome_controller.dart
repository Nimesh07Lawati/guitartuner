import 'package:flutter/foundation.dart';
import 'package:guitartuner/utils/metronome_engine.dart';

/// The metronome screen's state.
///
/// Everything that makes a click happen now lives in [MetronomeEngine],
/// which the capture screen runs too. This is the screen's adapter onto it:
/// it turns the engine's [MetronomeEngine.onChange] into
/// [notifyListeners] and forwards the controls, keeping the surface
/// `metronome_view.dart` and `lib/view/widgets/metronome_page_widget/*`
/// were written against.
class MetronomeController extends ChangeNotifier {
  late final MetronomeEngine _engine = MetronomeEngine(
    onChange: notifyListeners,
  );

  MetronomeController() {
    _engine.initialize();
  }

  int get bpm => _engine.bpm;
  int get timeSignature => _engine.timeSignature;
  bool get isPlaying => _engine.isPlaying;
  bool get isAudioLoaded => _engine.isAudioLoaded;
  Duration get beatInterval => _engine.beatInterval;

  /// Which beat of the bar is sounding, 1-based, or 0 when nothing is. Kept
  /// a notifier of its own so a beat repaints the pendulum and nothing else
  /// — see [MetronomeEngine.currentBeat].
  ValueNotifier<int> get currentBeat => _engine.currentBeat;

  void start() => _engine.start();

  void stop() => _engine.stop();

  void incrementBpm() => _engine.incrementBpm();

  void decrementBpm() => _engine.decrementBpm();

  void setTimeSignature(int value) => _engine.setTimeSignature(value);

  @override
  void dispose() {
    _engine.dispose();
    super.dispose();
  }
}
