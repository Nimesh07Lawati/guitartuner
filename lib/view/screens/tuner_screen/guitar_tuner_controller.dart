import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../models/guitar_string.dart';
import '../../../../models/mic_access.dart';
import '../../../../models/tuning_mode.dart';
import '../../../../utils/audio_pitch_helper.dart';

class GuitarTunerController extends ChangeNotifier {
  late AudioPitchHelper audioHelper;

  double currentFrequency = 0.0;
  bool isTuning = false;
  MicAccess micAccess = MicAccess.pending;
  int selectedStringIndex = 0;
  int? autoDetectedStringIndex;

  TuningMode _currentMode = TuningMode.standard;

  bool _disposed = false;

  GuitarTunerController() {
    audioHelper = AudioPitchHelper(onFrequencyDetected: _onFrequencyDetected);
  }

  // =========================
  // GETTERS
  // =========================

  TuningMode get currentMode => _currentMode;

  List<GuitarString> get guitarStrings => _currentMode.strings;

  int get selectedIndex => selectedStringIndex;

  int? get autoDetectedIndex => autoDetectedStringIndex;

  GuitarString get currentString =>
      guitarStrings[autoDetectedStringIndex ?? selectedStringIndex];

  /// Whether a note is actually sounding right now. Running the microphone
  /// is not the same as hearing something, and every status readout has to
  /// distinguish the two — otherwise silence reads as a perfect reading,
  /// since a cents error of zero is what "no signal" and "in tune" both
  /// look like once the frequency is gone.
  bool get hasSignal => isTuning && currentFrequency > 0;

  double get cents {
    if (!hasSignal) return 0;

    return AudioPitchHelper.centsDifference(
      currentFrequency,
      currentString.frequency,
    ).clamp(-50.0, 50.0);
  }

  Color get statusColor {
    if (!hasSignal) return Colors.grey;

    final diff = cents.abs();

    if (diff <= 2) return Colors.green;
    if (diff <= 8) return Colors.orange;
    return Colors.red;
  }

  String get statusText {
    switch (micAccess) {
      case MicAccess.pending:
        return "Starting";
      case MicAccess.denied:
      case MicAccess.blocked:
        return "No mic";
      case MicAccess.granted:
        break;
    }

    if (!isTuning) return "Idle";
    if (!hasSignal) return "Listening";

    if (cents.abs() <= 2) return "Perfect";
    if (cents > 0) return "Sharp";
    return "Flat";
  }

  double get needleValue => cents;

  // =========================
  // METHODS
  // =========================

  void changeTuningMode(TuningMode mode) {
    if (mode.name == _currentMode.name) return;

    _currentMode = mode;
    selectedStringIndex = 0;
    autoDetectedStringIndex = null;

    // Drop the previous reading, and the smoothing window behind it. Both
    // were matched against the old mode's targets, so leaving either in
    // place makes the gauge show a cents error against a string that is no
    // longer selected.
    currentFrequency = 0;
    audioHelper.reset();

    notifyListeners();
  }

  void _onFrequencyDetected(double freq) {
    // The helper reports `noPitch` when the note is gone. Clearing the
    // frequency and the auto-detected string is what keeps a decayed note
    // from sitting on the display as a live reading.
    if (freq <= AudioPitchHelper.noPitch) {
      currentFrequency = 0;
      autoDetectedStringIndex = null;
      notifyListeners();
      return;
    }

    final match = AudioPitchHelper.matchPitch(
      freq,
      guitarStrings.map((s) => s.frequency).toList(),
    );

    // The matched frequency, not the raw one: when a reading is recognised
    // as a harmonic, the fundamental it came from is the honest readout, and
    // the cents error has to be measured against that too.
    currentFrequency = match?.frequency ?? freq;
    autoDetectedStringIndex = match?.index;

    notifyListeners();
  }

  /// Starts listening, asking for the microphone if it has not been granted
  /// yet.
  ///
  /// Called on open rather than from a button. The screen exists to listen
  /// to a guitar, so making the player press start first was a step with no
  /// decision in it.
  Future<void> startTuning() async {
    if (isTuning) return;

    final status = await Permission.microphone.request();
    micAccess = _accessFor(status);

    if (micAccess == MicAccess.granted) {
      await audioHelper.start();
      isTuning = true;
    } else {
      isTuning = false;
    }

    notifyListeners();
  }

  /// Re-checks the microphone without prompting, for when the player may
  /// have changed it in system settings while the app was in the background.
  Future<void> refreshMicAccess() async {
    final status = await Permission.microphone.status;
    final access = _accessFor(status);
    if (access == micAccess) return;

    micAccess = access;
    notifyListeners();
  }

  static MicAccess _accessFor(PermissionStatus status) {
    if (status.isGranted || status.isLimited) return MicAccess.granted;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return MicAccess.blocked;
    }
    return MicAccess.denied;
  }

  /// Hands the player off to system settings, the only place a blocked
  /// microphone can be turned back on.
  Future<void> openSettings() => openAppSettings();

  Future<void> stopTuning() async {
    await audioHelper.stop();
    isTuning = false;
    currentFrequency = 0;
    autoDetectedStringIndex = null;
    notifyListeners();
  }

  void selectString(int index) {
    selectedStringIndex = index;
    autoDetectedStringIndex = null;
    notifyListeners();
  }

  /// Two things can call back into this after the screen is gone: the
  /// permission request started on open, and a microphone buffer already
  /// in flight. Both end in [notifyListeners], which throws once disposed.
  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    audioHelper.dispose();
    super.dispose();
  }
}
