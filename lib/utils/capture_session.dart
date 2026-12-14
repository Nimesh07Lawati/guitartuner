
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/lens_direction.dart';

/// How much detail a take is recorded at.
///
/// 720p is the default: around 60 MB a minute, which is plenty for a
/// reference clip of a riff. The other two are offered because the right
/// answer depends on how much room the phone has — 1080p is roughly
/// 125 MB/min and 480p roughly 25 MB/min.
enum CaptureQuality {
  low('480p', 'Smallest files, about 25 MB a minute', ResolutionPreset.medium),
  standard('720p', 'Recommended — about 60 MB a minute', ResolutionPreset.high),
  high('1080p', 'Sharpest, about 125 MB a minute', ResolutionPreset.veryHigh);

  const CaptureQuality(this.label, this.description, this.preset);

  final String label;
  final String description;
  final ResolutionPreset preset;
}

/// Raised when the camera will not do what was asked, carrying wording the
/// screen can show as-is.
class CaptureException implements Exception {
  final String message;
  final Object? cause;

  const CaptureException(this.message, {this.cause});

  @override
  String toString() => 'CaptureException: $message (${cause ?? 'no cause'})';
}

/// The camera, as much of it as the recorder needs.
///
/// An interface because the camera is not unit-testable: it needs a device,
/// a permission grant and a real sensor. Everything interesting about a take
/// — when the count-in starts, where the beats fell, what happens when the
/// app is backgrounded halfway through — is decided by `CaptureController`
/// above this line, and a fake implementation lets all of it be tested with
/// no camera at all.
///
/// Deliberately narrow. No flash, no zoom, no stills: the screen that uses
/// this records video with a metronome running and nothing else.
abstract class CaptureSession {
  /// Which lenses the phone actually has. Empty until [open] succeeds.
  Set<LensDirection> get availableLenses;

  /// The lens in use, or null before [open].
  LensDirection? get lens;

  bool get isInitialized;
  bool get isRecording;

  /// A take ended on its own — a [CameraException] mid-recording, or the
  /// platform stopping the capture out from under us.
  ///
  /// Set by the owner before [open]. The recording is already over by the
  /// time this fires; the point of hearing about it is to save what exists.
  set onUnexpectedStop(void Function(String reason)? handler);

  /// Opens the camera, preferring [preferred] if the phone has it.
  Future<void> open({
    LensDirection preferred = LensDirection.back,
    CaptureQuality quality = CaptureQuality.standard,
  });

  /// Swaps to the other lens. Refuses while [isRecording] — no camera
  /// platform can change sensors mid-file without ending the take.
  Future<void> flip();

  Future<void> startRecording();

  /// Ends the take and returns the file the platform wrote it to.
  ///
  /// That path is in the OS cache or temp directory and is **not** safe to
  /// keep: the OS can evict it whenever it likes. The caller's next job is
  /// to move it somewhere durable.
  Future<String> stopRecording();

  /// Focuses on a point in the preview, in 0..1 coordinates from its top
  /// left. Silently ignored by phones whose camera cannot do it.
  Future<void> focusAt(Offset point);

  /// Pins the capture orientation for the length of a take.
  ///
  /// A guitar is usually filmed in landscape, and a phone rotated mid-take
  /// would otherwise rotate the recording with it.
  Future<void> lockOrientation(DeviceOrientation orientation);

  Future<void> unlockOrientation();

  /// The live preview. Returns a placeholder until [isInitialized].
  Widget buildPreview();

  Future<void> dispose();
}

/// [CaptureSession] on top of the `camera` plugin.
class CameraCaptureSession implements CaptureSession {
  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  CaptureQuality _quality = CaptureQuality.standard;

  @override
  void Function(String reason)? onUnexpectedStop;

  /// True between asking for a stop and getting the file back, so an
  /// expected stop is not mistaken for the camera giving up.
  bool _stopRequested = false;

  /// Last seen recording state, to spot it changing without being asked.
  bool _wasRecording = false;

  @override
  Set<LensDirection> get availableLenses =>
      _cameras.map(_directionOf).toSet();

  @override
  LensDirection? get lens {
    final description = _controller?.description;
    return description == null ? null : _directionOf(description);
  }

  @override
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  @override
  bool get isRecording => _controller?.value.isRecordingVideo ?? false;

  @override
  Future<void> open({
    LensDirection preferred = LensDirection.back,
    CaptureQuality quality = CaptureQuality.standard,
  }) async {
    _quality = quality;

    try {
      _cameras = await availableCameras();
    } on Object catch (error) {
      throw CaptureException(
        'The camera could not be opened.',
        cause: error,
      );
    }

    if (_cameras.isEmpty) {
      throw const CaptureException('This device has no camera to record with.');
    }

    await _attach(_pick(preferred));
  }

  CameraDescription _pick(LensDirection preferred) {
    return _cameras.firstWhere(
      (camera) => _directionOf(camera) == preferred,
      orElse: () => _cameras.first,
    );
  }

  /// Builds a controller for [description] and waits for it to come up.
  ///
  /// `enableAudio` is the whole feature: the metronome plays out of the
  /// speaker and this is the microphone that picks it up along with the
  /// guitar.
  Future<void> _attach(CameraDescription description) async {
    // Released first, for the reason spelled out on [flip]: two initialized
    // controllers contend for the camera and the second gets no frames.
    await _detachCurrent();

    final controller = CameraController(
      description,
      _quality.preset,
      enableAudio: true,
    );

    try {
      await controller.initialize();

      // Optional, and only does anything on iOS, where setting up the audio
      // input otherwise stalls the preview at the moment recording starts.
      // Paid here, on screen open, rather than on the record tap.
      await controller.prepareForVideoRecording();
    } on CameraException catch (error) {
      await controller.dispose();
      throw CaptureException(
        error.code == 'CameraAccessDenied'
            ? 'Camera access is turned off for this app.'
            : 'The camera could not be started.',
        cause: error,
      );
    } on Object catch (error) {
      await controller.dispose();
      throw CaptureException(
        'The camera could not be started.',
        cause: error,
      );
    }

    _controller = controller;

    _wasRecording = false;
    controller.addListener(_onCameraValueChanged);
  }

  /// Watches for a take ending without being asked to.
  ///
  /// The plugin reports a camera fault by folding a description into its
  /// value rather than throwing, and the platform can drop a recording
  /// outright when it reclaims the camera. Either way the first we know of
  /// it is `isRecordingVideo` going false here, and the only useful response
  /// is to go and save whatever was written before it stopped.
  void _onCameraValueChanged() {
    final controller = _controller;
    if (controller == null) return;

    final value = controller.value;
    final stoppedByItself =
        _wasRecording && !value.isRecordingVideo && !_stopRequested;
    _wasRecording = value.isRecordingVideo;

    if (!stoppedByItself) return;

    onUnexpectedStop?.call(
      value.errorDescription ?? 'The camera stopped on its own.',
    );
  }

  /// Swaps lenses on the controller that is already open.
  ///
  /// Deliberately `setDescription` rather than building a second
  /// [CameraController]: that is the plugin's own switch path, and it closes
  /// the platform camera before opening the other lens. Standing up a new
  /// controller while the old one is still initialized leaves two capture
  /// sessions contending for the same hardware, and the newcomer comes up
  /// with no frames — a black preview, which is exactly what this used to
  /// do. Reusing the controller also keeps the preview's reference, and this
  /// class's value listener, valid across the switch.
  @override
  Future<void> flip() async {
    if (isRecording) {
      throw const CaptureException(
        'The camera cannot be switched in the middle of a take.',
      );
    }

    final controller = _requireController('switch cameras');
    final previous = controller.description;

    final next = _cameras.firstWhere(
      (camera) => _directionOf(camera) != _directionOf(previous),
      orElse: () => throw const CaptureException(
        'This device has only one camera.',
      ),
    );

    try {
      await controller.setDescription(next);
    } on Object catch (error) {
      // The platform camera is torn down before the new lens opens, so a
      // failure here leaves nothing running. Put the old lens back rather
      // than strand the screen on a camera that is gone.
      try {
        await controller.setDescription(previous);
      } on Object {
        // Nothing left to restore to; the screen will report it.
      }
      throw CaptureException(
        'The camera could not be switched.',
        cause: error,
      );
    }
  }

  @override
  Future<void> startRecording() async {
    final controller = _requireController('start a recording');

    try {
      await controller.startVideoRecording();
    } on CameraException catch (error) {
      throw CaptureException(
        'The recording would not start.',
        cause: error,
      );
    }
  }

  @override
  Future<String> stopRecording() async {
    final controller = _requireController('stop a recording');

    _stopRequested = true;
    try {
      final file = await controller.stopVideoRecording();
      return file.path;
    } on CameraException catch (error) {
      throw CaptureException(
        'The recording would not stop cleanly.',
        cause: error,
      );
    } finally {
      _stopRequested = false;
    }
  }

  @override
  Future<void> focusAt(Offset point) async {
    final controller = _controller;
    if (controller == null || !controller.value.focusPointSupported) return;

    try {
      await controller.setFocusPoint(point);
    } on CameraException {
      // Tap-to-focus is a convenience. A phone that refuses it should not
      // interrupt the take with an error.
    }
  }

  @override
  Future<void> lockOrientation(DeviceOrientation orientation) async {
    try {
      await _controller?.lockCaptureOrientation(orientation);
    } on CameraException {
      // Not every platform implementation supports locking. Worst case the
      // clip rotates with the phone, which is not worth failing a take for.
    }
  }

  @override
  Future<void> unlockOrientation() async {
    try {
      await _controller?.unlockCaptureOrientation();
    } on CameraException {
      // See lockOrientation.
    }
  }

  @override
  Widget buildPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(color: Color(0xFF0A0A0A));
    }
    return CameraPreview(controller);
  }

  @override
  Future<void> dispose() async {
    onUnexpectedStop = null;
    await _detachCurrent();
  }

  Future<void> _detachCurrent() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;

    controller.removeListener(_onCameraValueChanged);
    _wasRecording = false;

    // A take still running when the screen goes away would otherwise leave
    // the file in the cache with nothing pointing at it. The caller is
    // expected to have stopped and saved already; this is the backstop.
    if (controller.value.isRecordingVideo) {
      _stopRequested = true;
      try {
        await controller.stopVideoRecording();
      } on CameraException {
        // Nothing left to salvage.
      } finally {
        _stopRequested = false;
      }
    }

    await controller.dispose();
  }

  CameraController _requireController(String action) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw CaptureException('The camera is not ready to $action.');
    }
    return controller;
  }

  static LensDirection _directionOf(CameraDescription description) {
    switch (description.lensDirection) {
      case CameraLensDirection.front:
        return LensDirection.front;
      case CameraLensDirection.back:
        return LensDirection.back;
      case CameraLensDirection.external:
        return LensDirection.external;
    }
  }
}
