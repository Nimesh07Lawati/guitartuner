import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../models/capture_access.dart';
import '../../../models/idea_clip.dart';
import '../../../models/lens_direction.dart';
import '../../../models/tuning_mode.dart';
import '../../../utils/beat_log.dart';
import '../../../utils/capture_session.dart';
import '../../../utils/gallery_exporter.dart';
import '../../../utils/idea_repository.dart';
import '../../../utils/metronome_engine.dart';

/// Asks the system about the camera and the microphone.
///
/// A seam, so the first-grant sequence — prompt, app backgrounded by the
/// system dialog, app resumed, grant arrives — can be tested. That sequence
/// is where two concurrent camera opens used to come from, and it is not
/// reproducible against the real permission plugin in a test.
typedef AccessProbe = Future<CaptureAccess> Function({required bool prompt});

/// What the capture screen is currently able to do.
enum CaptureStage {
  /// Asking for permissions, or waiting for the camera to come up.
  preparing,

  /// Pointed at something, waiting for the record button.
  ready,

  recording,

  /// The take is over and is being moved into storage. Deliberately its own
  /// stage: the record button must not be tappable again until the previous
  /// take is safely filed.
  saving,

  /// No camera, or no permission to use one. [CaptureController.access] and
  /// [CaptureController.error] say which.
  unavailable,
}

/// The record screen's state.
///
/// Owns the order of operations that makes a take worth keeping, which is
/// the part that is easy to get subtly wrong:
///
/// * the camera starts rolling *before* the count-in, because starting it
///   costs 100-500ms and a count-in that begins first would have its opening
///   clicks cut off,
/// * every click's offset is logged as it sounds rather than worked out from
///   the tempo afterwards,
/// * a finished take is moved out of the OS cache and given its sidecar
///   before the screen admits it exists.
///
/// The camera sits behind [CaptureSession] so all of that can be tested
/// against a fake, with no device and no permission grant.
class CaptureController extends ChangeNotifier {
  CaptureController({
    required CaptureSession session,
    required IdeaRepository repository,
    GalleryExporter exporter = const GalleryExporter(),
    this.quality = CaptureQuality.standard,
    Stopwatch? takeClock,
    DateTime Function()? now,
    AccessProbe? probeAccess,
  }) : _session = session,
       _repository = repository,
       _exporter = exporter,
       _takeClock = takeClock ?? Stopwatch(),
       _now = now ?? DateTime.now,
       _probeAccess = probeAccess ?? askSystemForAccess {
    _engine = MetronomeEngine(onChange: _onEngineChanged, onBeat: _onBeat);
    _session.onUnexpectedStop = _onUnexpectedStop;
  }

  /// A take is stopped here rather than left to run until the phone fills
  /// up. Ten minutes is far longer than any riff worth capturing and still
  /// only about 600 MB at the default quality.
  static const Duration maxTakeLength = Duration(minutes: 10);

  /// When the screen starts saying the cap is coming.
  static const Duration warnAfter = Duration(minutes: 9);

  /// How often the elapsed time is republished. Fast enough that the
  /// seconds do not visibly stutter, slow enough to be nothing next to the
  /// beat scheduler sharing this isolate.
  static const Duration _tickInterval = Duration(milliseconds: 200);

  final CaptureSession _session;
  final IdeaRepository _repository;
  final GalleryExporter _exporter;
  final Stopwatch _takeClock;
  final DateTime Function() _now;
  final AccessProbe _probeAccess;

  final CaptureQuality quality;

  /// Exposed so the screen can hand the same storage to the detail screen
  /// when offering to name a take that was just filed.
  IdeaRepository get repository => _repository;

  late final MetronomeEngine _engine;
  final BeatLog _beatLog = BeatLog();

  CaptureStage stage = CaptureStage.preparing;
  CaptureAccess access = CaptureAccess.pending;

  /// Something went wrong and the player needs to know. Cleared by
  /// [dismissMessage].
  String? error;

  /// Something worth saying that is not a failure — "saved to your gallery",
  /// "stopped at the ten minute limit".
  String? notice;

  /// Whether the click should be in the next take.
  ///
  /// Intent rather than state: it stays true across takes, and the engine
  /// is only actually running while auditioning the tempo or recording.
  bool clickEnabled = true;

  /// Also keep a copy in the phone's photo library. On by default, because
  /// the in-app library lives in app-private storage and an uninstall takes
  /// it with it.
  bool saveToGallery = true;

  /// The take just filed, so the screen can offer to open it.
  IdeaClip? lastSaved;

  /// How long the current take has been running.
  ///
  /// A notifier of its own for the same reason [MetronomeEngine.currentBeat]
  /// is one: this changes five times a second, and rebuilding the camera
  /// preview that often would be absurd.
  final ValueNotifier<Duration> elapsed = ValueNotifier(Duration.zero);

  Timer? _tickTimer;
  DateTime? _takeStartedAt;
  bool _disposed = false;

  /// True for the moment a lens change takes.
  ///
  /// Needed because the plugin goes on reporting itself initialized while it
  /// closes one lens and opens the other, so nothing below can tell that the
  /// preview's texture has been destroyed underneath it. Drawing the preview
  /// through that gap is what produced a black rectangle instead of a
  /// picture.
  bool _isSwitchingLens = false;

  /// The camera open currently in flight, if any.
  ///
  /// Two opens at once is not a theoretical hazard: each one releases the
  /// camera before claiming it, so the second tears down what the first just
  /// stood up and the screen is left pointed at a camera that is gone. This
  /// makes a second caller wait for the first rather than start its own.
  Future<void>? _opening;

  /// True while a system permission dialog is up.
  ///
  /// The dialog backgrounds the app, which is indistinguishable from the
  /// player leaving — except that it is not one, and reacting to it is what
  /// produced the duplicate open on the very first grant.
  bool _isAskingPermission = false;

  int get bpm => _engine.bpm;
  int get timeSignature => _engine.timeSignature;
  bool get isClickSounding => _engine.isPlaying;
  bool get isMetronomeReady => _engine.isAudioLoaded;
  ValueNotifier<int> get currentBeat => _engine.currentBeat;

  bool get isRecording => stage == CaptureStage.recording;
  bool get isBusy => stage == CaptureStage.saving;

  /// Whether the lens can be changed right now.
  ///
  /// Never mid-take: no camera platform can swap sensors without ending the
  /// file. Nor while a previous switch is still landing, which is what stops
  /// an impatient double-tap from tearing the camera down twice over.
  bool get canFlipLens =>
      stage == CaptureStage.ready &&
      !_isSwitchingLens &&
      _session.availableLenses.length > 1;

  LensDirection get lens => _session.lens ?? LensDirection.back;

  /// Whether there is a live picture to draw.
  bool get isPreviewReady => !_isSwitchingLens && _session.isInitialized;

  /// Whether a lens change is in flight, so the screen can say so rather
  /// than just going blank.
  bool get isSwitchingLens => _isSwitchingLens;
  Widget Function() get buildPreview => _session.buildPreview;

  /// How many clicks will be counted in before the music is meant to start:
  /// one bar, or none when the click is off.
  int get countInBeats => clickEnabled ? _engine.timeSignature : 0;

  bool get isNearLimit => elapsed.value >= warnAfter;

  /// Asks for what the recorder needs and brings the camera up.
  ///
  /// The metronome is warmed up here, on open, and never on the record tap:
  /// loading the click pool carries a deliberate ~400ms priming delay (see
  /// `MetronomeAudioService`) that would otherwise land squarely on the one
  /// interaction that has to feel instant.
  Future<void> open() async {
    stage = CaptureStage.preparing;
    _notify();

    // Started before the permission prompt, not after: the two are
    // independent, and the click being ready matters most on the first take.
    final warmUp = _engine.initialize();

    final granted = await _ensureAccess(prompt: true);
    if (_disposed) return;

    if (!granted) {
      stage = CaptureStage.unavailable;
      _notify();
      await warmUp;
      return;
    }

    await _openCamera();
    await warmUp;
  }

  Future<void> _openCamera() async {
    final inFlight = _opening;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final opening = _attemptOpenCamera();
    _opening = opening;

    try {
      await opening;
    } finally {
      if (_opening == opening) _opening = null;
    }
  }

  Future<void> _attemptOpenCamera() async {
    try {
      await _session.open(quality: quality);
      if (_disposed) return;
      stage = CaptureStage.ready;
      error = null;
    } on CaptureException catch (failure) {
      if (_disposed) return;
      stage = CaptureStage.unavailable;
      error = failure.message;
    } on Object catch (_) {
      // Opening a camera is a platform call and can fail in ways the plugin
      // does not wrap. An unusable screen that explains itself beats an
      // unhandled error.
      if (_disposed) return;
      stage = CaptureStage.unavailable;
      error = 'The camera is not available on this device.';
    }
    _notify();
  }

  /// The camera and the microphone, asked for together.
  ///
  /// Together because the recorder is useless without both — a silent clip
  /// has no click in it and no guitar either — so there is nothing to offer
  /// a player who grants only one of them.
  Future<bool> _ensureAccess({required bool prompt}) async {
    if (prompt) _isAskingPermission = true;

    try {
      access = await _probeAccess(prompt: prompt);
    } finally {
      if (prompt) _isAskingPermission = false;
    }

    return access == CaptureAccess.granted;
  }

  /// The real thing: the camera and the microphone, asked for together.
  static Future<CaptureAccess> askSystemForAccess({
    required bool prompt,
  }) async {
    final statuses = prompt
        ? await [Permission.camera, Permission.microphone].request()
        : {
            Permission.camera: await Permission.camera.status,
            Permission.microphone: await Permission.microphone.status,
          };

    return _verdictFor(statuses.values);
  }

  /// The worse of the two answers, since both are needed.
  static CaptureAccess _verdictFor(Iterable<PermissionStatus> statuses) {
    if (statuses.any((status) => status.isPermanentlyDenied || status.isRestricted)) {
      return CaptureAccess.blocked;
    }
    if (statuses.every((status) => status.isGranted || status.isLimited)) {
      return CaptureAccess.granted;
    }
    return CaptureAccess.denied;
  }

  /// Asks again, for the [CaptureAccess.denied] case where the system will
  /// still show its prompt.
  Future<void> requestAccess() async {
    stage = CaptureStage.preparing;
    error = null;
    _notify();

    final granted = await _ensureAccess(prompt: true);
    if (_disposed) return;

    if (!granted) {
      stage = CaptureStage.unavailable;
      _notify();
      return;
    }

    await _openCamera();
  }

  /// For [CaptureAccess.blocked], where only the system can change its mind.
  Future<void> openSystemSettings() => openAppSettings();

  /// Re-checks permissions without prompting, for coming back from
  /// Settings.
  Future<void> refreshAccess() async {
    if (access == CaptureAccess.granted) return;

    final granted = await _ensureAccess(prompt: false);
    if (_disposed) return;

    if (granted) {
      await _openCamera();
    } else {
      _notify();
    }
  }

  Future<void> flipLens() async {
    if (!canFlipLens) return;

    // Published before the await, not after. The screen has to stop drawing
    // the preview *while* the lens is changing, because that is the window
    // in which its texture no longer exists.
    _isSwitchingLens = true;
    error = null;
    _notify();

    try {
      await _session.flip();
    } on CaptureException catch (failure) {
      if (_disposed) return;
      error = failure.message;
    }

    if (_disposed) return;
    _isSwitchingLens = false;
    _notify();
  }

  Future<void> focusAt(Offset point) => _session.focusAt(point);

  void setQualityNotice(String message) {
    notice = message;
    _notify();
  }

  void incrementBpm() => _engine.incrementBpm();

  void decrementBpm() => _engine.decrementBpm();

  void setTimeSignature(int value) => _engine.setTimeSignature(value);

  /// Turns the click on or off.
  ///
  /// Outside a take this also auditions it, so the tempo can be set by ear
  /// before recording. Inside a take it starts or stops the click mid-clip,
  /// which [BeatLog] handles by re-anchoring rather than by starting over.
  void toggleClick() {
    clickEnabled = !clickEnabled;

    if (clickEnabled) {
      _startClick();
    } else {
      _engine.stop();
    }

    _notify();
  }

  void _startClick() {
    if (_engine.isPlaying) _engine.stop();

    // Anchored before the engine starts, because starting it sounds the
    // downbeat synchronously — the first click would otherwise be logged
    // against whatever the previous anchor was.
    if (stage == CaptureStage.recording) {
      _beatLog.anchor(
        _takeClock.elapsed,
        countInBeats: _engine.timeSignature,
        beatInterval: _engine.beatInterval,
      );
    }

    _engine.start();
  }

  void setSaveToGallery(bool value) {
    saveToGallery = value;
    _notify();
  }

  /// Starts a take.
  ///
  /// The camera goes first and the count-in second. Reversing them is the
  /// obvious-looking mistake: `startRecording` does not return until the
  /// platform has actually opened the file, which is 100-500ms, and a
  /// count-in started before that would lose its first clicks off the front
  /// of the clip. The lead-in is left in the recording — hearing the tempo
  /// counted in is useful — and `musicStartOffsetMs` records where it ends.
  Future<void> startTake() async {
    if (stage != CaptureStage.ready) return;

    error = null;
    notice = null;
    lastSaved = null;

    // Auditioning the tempo stops here; the take gets its own count-in from
    // the top of a bar rather than joining one already in progress.
    _engine.stop();
    _beatLog.reset();

    stage = CaptureStage.preparing;
    _notify();

    try {
      await _session.startRecording();
    } on CaptureException catch (failure) {
      if (_disposed) return;
      stage = CaptureStage.ready;
      error = failure.message;
      _notify();
      return;
    }

    if (_disposed) {
      // The screen went away inside that await. The session's own disposal
      // stops the orphaned recording.
      return;
    }

    _takeStartedAt = _now();
    _takeClock
      ..reset()
      ..start();

    elapsed.value = Duration.zero;
    stage = CaptureStage.recording;

    if (clickEnabled) _startClick();

    // Both are best-effort: a phone that refuses to lock its orientation or
    // to stay awake is not a reason to abandon a take that is already
    // recording.
    await _session.lockOrientation(DeviceOrientation.landscapeLeft);
    await _enableWakelock(true);

    _tickTimer = Timer.periodic(_tickInterval, _onTick);
    _notify();
  }

  void _onTick(Timer _) {
    if (stage != CaptureStage.recording) return;

    elapsed.value = _takeClock.elapsed;

    if (elapsed.value >= maxTakeLength) {
      stopTake(becauseOf: _LimitReached());
    }
  }

  /// Ends the take and files it.
  ///
  /// [becauseOf] marks a take the player did not choose to end — the length
  /// cap, the app being backgrounded, the camera giving up — which changes
  /// only what the screen says afterwards. What it does not change is the
  /// order: stop, move the file somewhere durable, write the sidecar, and
  /// only then report the clip as existing.
  Future<void> stopTake({Object? becauseOf}) async {
    if (stage != CaptureStage.recording) return;

    stage = CaptureStage.saving;
    _tickTimer?.cancel();
    _tickTimer = null;

    _engine.stop();
    _takeClock.stop();

    final duration = _takeClock.elapsed;
    final startedAt = _takeStartedAt ?? _now();
    final lensUsed = _session.lens ?? LensDirection.back;

    elapsed.value = duration;
    _notify();

    await _session.unlockOrientation();
    await _enableWakelock(false);

    String? tempPath;
    try {
      tempPath = await _session.stopRecording();
    } on CaptureException catch (failure) {
      if (_disposed) return;
      stage = CaptureStage.ready;
      error = becauseOf is _CameraGaveUp
          ? 'The camera stopped (${becauseOf.reason}) and this take could '
                'not be saved.'
          : failure.message;
      _notify();
      return;
    }

    if (_disposed) return;

    final draft = IdeaClip(
      id: IdeaClip.newId(startedAt),
      createdAt: startedAt,
      durationMs: duration.inMilliseconds,
      title: IdeaClip.defaultTitleFor(startedAt),
      bpm: _engine.bpm,
      timeSignature: _engine.timeSignature,
      metronomeOn: _beatLog.hasBeats,
      countInBeats: _beatLog.countInBeats,
      musicStartOffsetMs: _beatLog.musicStart.inMilliseconds,
      beatOffsetsMs: _beatLog.beatOffsetsMs,
      tuningMode: TuningMode.standard.name,
      lensDirection: lensUsed,
    );

    try {
      final filed = await _repository.adopt(
        tempVideoPath: tempPath,
        draft: draft,
      );
      if (_disposed) return;

      lastSaved = filed;
      stage = CaptureStage.ready;
      notice = _noticeFor(becauseOf);
      _notify();

      if (saveToGallery) await _copyToGallery(filed);
    } on IdeaStorageException catch (failure) {
      if (_disposed) return;

      stage = CaptureStage.ready;
      error = failure.strandedVideoPath == null
          ? failure.message
          : '${failure.message} It is still at '
                '${failure.strandedVideoPath}, so nothing was lost.';
      _notify();
    }
  }

  static String _noticeFor(Object? becauseOf) {
    return switch (becauseOf) {
      _LimitReached() =>
        'Stopped at the ${maxTakeLength.inMinutes}-minute limit. The take '
            'was saved.',
      _Backgrounded() => 'The app went to the background, so the take was '
          'stopped and saved.',
      _ => 'Idea saved.',
    };
  }

  /// Copies the clip to the photo library, after the clip is already safe.
  ///
  /// Deliberately after [stopTake] has reported success: the gallery copy is
  /// insurance against an uninstall, not the clip itself, so it failing is
  /// worth a line of text and nothing more.
  Future<void> _copyToGallery(IdeaClip clip) async {
    try {
      if (!await _exporter.hasPermission()) {
        if (!await _exporter.requestPermission()) {
          if (_disposed) return;
          _addNotice('The gallery copy needs access to your photos.');
          return;
        }
      }

      await _exporter.export(clip, await _repository.videoFile(clip));
      if (_disposed) return;
      _addNotice('Copied to your ${GalleryExporter.albumName} album.');
    } on GalException catch (_) {
      if (_disposed) return;
      _addNotice('The gallery copy could not be written.');
    } on Object catch (_) {
      if (_disposed) return;
      _addNotice('The gallery copy could not be written.');
    }
  }

  /// Adds to whatever the screen is already saying rather than replacing it.
  ///
  /// The gallery copy finishes after the clip is already filed, so a plain
  /// assignment here would wipe out the more important message underneath —
  /// why the take stopped early, which the player needs far more than the
  /// status of a backup copy.
  void _addNotice(String message) {
    notice = notice == null ? message : '$notice $message';
    _notify();
  }

  static Future<void> _enableWakelock(bool enable) async {
    try {
      await WakelockPlus.toggle(enable: enable);
    } on Object {
      // A phone that will not stay awake is not worth failing a take over.
      // Worst case the screen dims, which does not stop the recording.
    }
  }

  /// The camera ended the take without being asked.
  ///
  /// By the time this runs the recording is already over, so there is
  /// nothing to rescue beyond whatever the platform managed to write. Going
  /// through [stopTake] is still right: it is the only thing that knows how
  /// to file a take, and it reports honestly when there is no file to file.
  void _onUnexpectedStop(String reason) {
    if (stage != CaptureStage.recording) return;
    stopTake(becauseOf: _CameraGaveUp(reason));
  }

  /// Backgrounding, an incoming call, or the screen being closed.
  ///
  /// Only [AppLifecycleState.paused] and [AppLifecycleState.hidden] end a
  /// take. [AppLifecycleState.inactive] deliberately does not: pulling down
  /// the notification shade or the control centre reports it, and stopping a
  /// take for that would be far more annoying than anything it prevents.
  /// A real interruption that inactive does cover — an incoming call seizing
  /// the camera — arrives through [_onUnexpectedStop] anyway.
  Future<void> handleLifecycle(AppLifecycleState state) async {
    // A system permission dialog backgrounds the app, and on the very first
    // grant it does so while `open()` is still parked waiting for the
    // answer. Treating that as the player leaving meant releasing the camera
    // and then racing to re-acquire it from two places at once. The dialog
    // is sitting on top of our own screen, not a trip away from it, so the
    // right response is none at all.
    if (_isAskingPermission) return;

    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        if (stage == CaptureStage.recording) {
          await stopTake(becauseOf: const _Backgrounded());
        }
        await _releaseCamera();

      case AppLifecycleState.resumed:
        await _reacquireCamera();

      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// Hands the camera back while the app is away.
  ///
  /// Not optional on Android, which revokes the camera from a backgrounded
  /// app and leaves the preview dead on return. Holding it would also stop
  /// any other app from recording while this screen sits in the background.
  Future<void> _releaseCamera() async {
    if (stage == CaptureStage.unavailable) return;

    await _session.dispose();
    if (_disposed) return;

    stage = CaptureStage.preparing;
    _notify();
  }

  Future<void> _reacquireCamera() async {
    if (_disposed || _session.isInitialized) return;

    // Already being dealt with. Without this, a resume arriving while the
    // camera is coming up queues a second open behind the first.
    if (_opening != null) {
      await _opening;
      return;
    }

    if (access != CaptureAccess.granted) {
      await refreshAccess();
      return;
    }

    await _openCamera();
  }

  void dismissMessage() {
    error = null;
    notice = null;
    _notify();
  }

  void _onEngineChanged() => _notify();

  void _onBeat(int positionInBar, Duration engineElapsed) {
    if (stage != CaptureStage.recording) return;
    _beatLog.addBeat(engineElapsed);
  }

  /// Guards against the two awaits that outlive this screen: a permission
  /// prompt and a camera coming up. Both end in [notifyListeners], which
  /// throws once disposed.
  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tickTimer?.cancel();
    _takeClock.stop();
    _engine.dispose();
    elapsed.dispose();

    // Fire-and-forget: dispose cannot await, and the session's own disposal
    // stops a recording still running and releases the camera.
    _session.onUnexpectedStop = null;
    _session.dispose();
    _enableWakelock(false);

    super.dispose();
  }
}

/// Why a take ended, for the cases the player did not choose.
class _LimitReached {
  const _LimitReached();
}

class _Backgrounded {
  const _Backgrounded();
}

class _CameraGaveUp {
  const _CameraGaveUp(this.reason);

  final String reason;
}
