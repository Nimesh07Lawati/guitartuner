import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:guitartuner/models/lens_direction.dart';
import 'package:guitartuner/utils/capture_session.dart';

/// A [CaptureSession] with no camera behind it.
///
/// Records what it was asked to do and in what order, which is most of what
/// there is to check about a take: the camera has to start before the
/// count-in, the lens must refuse to change mid-recording, and a take that
/// is interrupted still has to be filed.
class FakeCaptureSession implements CaptureSession {
  FakeCaptureSession({
    this.lenses = const {LensDirection.back, LensDirection.front},
    this.failOnOpen,
    this.failOnStart,
    this.failOnStop,
    this.failOnFlip,
    this.startDelay = Duration.zero,
    this.flipDelay = Duration.zero,
    this.openDelay = Duration.zero,
  });

  final Set<LensDirection> lenses;

  /// When set, [open] throws it instead of succeeding.
  final CaptureException? failOnOpen;
  final CaptureException? failOnStart;
  final CaptureException? failOnStop;
  final CaptureException? failOnFlip;

  /// Stands in for the camera's real 100-500ms startup, so a test can check
  /// what happens to a screen disposed in the middle of it.
  final Duration startDelay;

  /// Stands in for the real teardown-and-reopen of a lens change, so a test
  /// can look at the screen while the switch is still in flight.
  final Duration flipDelay;

  /// Stands in for the camera taking a moment to come up, so a test can get
  /// a second open in while the first is still running.
  final Duration openDelay;

  /// Every call, in order, as `'open'`, `'startRecording'` and so on.
  final List<String> calls = [];

  /// The path [stopRecording] will hand back. A test that wants the file to
  /// actually exist writes it first and sets this.
  String? nextVideoPath;

  final List<Offset> focusPoints = [];
  DeviceOrientation? lockedOrientation;
  int unlockCount = 0;

  bool _initialized = false;
  bool _recording = false;
  LensDirection? _lens;
  bool disposed = false;

  @override
  void Function(String reason)? onUnexpectedStop;

  @override
  Set<LensDirection> get availableLenses => _initialized ? lenses : const {};

  @override
  LensDirection? get lens => _lens;

  @override
  bool get isInitialized => _initialized;

  @override
  bool get isRecording => _recording;

  @override
  Future<void> open({
    LensDirection preferred = LensDirection.back,
    CaptureQuality quality = CaptureQuality.standard,
  }) async {
    calls.add('open');
    if (openDelay > Duration.zero) await Future<void>.delayed(openDelay);
    if (failOnOpen != null) throw failOnOpen!;

    _initialized = true;
    _lens = lenses.contains(preferred) ? preferred : lenses.first;
  }

  @override
  Future<void> flip() async {
    calls.add('flip');
    if (_recording) {
      throw const CaptureException(
        'The camera cannot be switched in the middle of a take.',
      );
    }

    final next = lenses.firstWhere(
      (direction) => direction != _lens,
      orElse: () => throw const CaptureException(
        'This device has only one camera.',
      ),
    );

    // Still reporting itself initialized throughout, which is what the real
    // plugin does and the reason the controller has to track the switch
    // itself.
    if (flipDelay > Duration.zero) await Future<void>.delayed(flipDelay);

    if (failOnFlip != null) throw failOnFlip!;
    _lens = next;
  }

  @override
  Future<void> startRecording() async {
    calls.add('startRecording');
    if (failOnStart != null) throw failOnStart!;
    if (startDelay > Duration.zero) await Future<void>.delayed(startDelay);
    _recording = true;
  }

  @override
  Future<String> stopRecording() async {
    calls.add('stopRecording');
    if (failOnStop != null) {
      _recording = false;
      throw failOnStop!;
    }
    if (!_recording) {
      throw const CaptureException('No video is recording.');
    }
    _recording = false;
    return nextVideoPath ?? '/tmp/fake-take.mp4';
  }

  /// Pretends the platform ended the take by itself — a camera fault, or
  /// the OS taking the camera back.
  void simulateUnexpectedStop([String reason = 'the camera faulted']) {
    _recording = false;
    onUnexpectedStop?.call(reason);
  }

  @override
  Future<void> focusAt(Offset point) async {
    calls.add('focusAt');
    focusPoints.add(point);
  }

  @override
  Future<void> lockOrientation(DeviceOrientation orientation) async {
    calls.add('lockOrientation');
    lockedOrientation = orientation;
  }

  @override
  Future<void> unlockOrientation() async {
    calls.add('unlockOrientation');
    unlockCount++;
  }

  @override
  Widget buildPreview() => const ColoredBox(color: Color(0xFF0A0A0A));

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    disposed = true;
    _initialized = false;
    _recording = false;
  }
}
