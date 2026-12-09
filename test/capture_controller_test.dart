import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/lens_direction.dart';
import 'package:guitartuner/utils/capture_session.dart';
import 'package:guitartuner/utils/idea_repository.dart';
import 'package:guitartuner/view/screens/capture_screen/capture_controller.dart';

import 'fakes/fake_capture_session.dart';
import 'fakes/fake_idea_repository.dart';

/// Tests the order of operations a take depends on, with no camera and no
/// audio device.
///
/// The metronome's own engine does need an audio device, so the click never
/// actually starts here — `isAudioLoaded` stays false in a test binding.
/// That is deliberate rather than worked around: it leaves these tests
/// about the camera-and-storage sequence, which is what [CaptureController]
/// is responsible for, while the click's timing is covered by
/// `beat_grid_test.dart` and the offset arithmetic by `beat_log_test.dart`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeCaptureSession session;
  late FakeIdeaRepository repository;
  late CaptureController controller;

  setUp(() {
    session = FakeCaptureSession();
    repository = FakeIdeaRepository();
    controller = CaptureController(
      session: session,
      repository: repository,
    );
  });

  tearDown(() => controller.dispose());

  /// The permission plugin has no platform behind it in a test, so the
  /// controller's own `open()` cannot get past asking. Tests that need a
  /// ready screen bring the session up directly and tell the controller to
  /// treat it as ready, which is the same state `open()` reaches.
  Future<void> becomeReady() async {
    await session.open();
    controller.stage = CaptureStage.ready;
  }

  group('before a take', () {
    test('starts out preparing, with nothing recorded', () {
      expect(controller.stage, CaptureStage.preparing);
      expect(controller.isRecording, isFalse);
      expect(controller.lastSaved, isNull);
      expect(controller.elapsed.value, Duration.zero);
    });

    test('the gallery copy is on by default', () {
      expect(
        controller.saveToGallery,
        isTrue,
        reason: 'app-private storage does not survive an uninstall, and this '
            'journal is meant to last years',
      );
    });

    test('the click is armed by default, counting in a bar', () {
      expect(controller.clickEnabled, isTrue);
      expect(controller.countInBeats, controller.timeSignature);
    });

    test('turning the click off means no count-in', () {
      controller.toggleClick();

      expect(controller.clickEnabled, isFalse);
      expect(controller.countInBeats, 0);
    });

    test('the lens can be changed, but only when ready', () async {
      expect(controller.canFlipLens, isFalse, reason: 'still preparing');

      await becomeReady();
      expect(controller.canFlipLens, isTrue);

      await controller.flipLens();
      expect(controller.lens, LensDirection.front);
    });

    test('one camera means nothing to flip to', () async {
      final single = FakeCaptureSession(lenses: const {LensDirection.back});
      final solo = CaptureController(
        session: single,
        repository: repository,
      );
      addTearDown(solo.dispose);

      await single.open();
      solo.stage = CaptureStage.ready;

      expect(solo.canFlipLens, isFalse);
    });
  });

  group('starting a take', () {
    test('the camera rolls before anything else happens', () async {
      await becomeReady();

      await controller.startTake();

      expect(session.calls, [
        'open',
        // Recording first: it carries 100-500ms of startup latency, and a
        // count-in begun before it would lose its opening clicks off the
        // front of the clip.
        'startRecording',
        'lockOrientation',
      ]);
      expect(controller.isRecording, isTrue);
    });

    test('the capture orientation is pinned for the take', () async {
      await becomeReady();

      await controller.startTake();

      expect(session.lockedOrientation, DeviceOrientation.landscapeLeft);
    });

    test('a camera that will not start leaves the screen usable', () async {
      final failing = FakeCaptureSession(
        failOnStart: const CaptureException('The recording would not start.'),
      );
      final failed = CaptureController(
        session: failing,
        repository: repository,
      );
      addTearDown(failed.dispose);

      await failing.open();
      failed.stage = CaptureStage.ready;

      await failed.startTake();

      expect(failed.stage, CaptureStage.ready);
      expect(failed.isRecording, isFalse);
      expect(failed.error, 'The recording would not start.');
    });

    test('a second tap while preparing does not start a second take',
        () async {
      await becomeReady();

      // Both tapped before the first has finished starting.
      final first = controller.startTake();
      final second = controller.startTake();
      await Future.wait([first, second]);

      expect(
        session.calls.where((call) => call == 'startRecording').length,
        1,
      );
    });

    test('a tap while saving is ignored', () async {
      await becomeReady();
      await controller.startTake();

      controller.stage = CaptureStage.saving;
      await controller.startTake();

      expect(
        session.calls.where((call) => call == 'startRecording').length,
        1,
      );
    });
  });

  group('stopping a take', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('capture_ctrl_test');
      final take = File('${temp.path}/take.mp4');
      await take.writeAsString('video-bytes');
      session.nextVideoPath = take.path;
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('files the clip and releases the hardware it held', () async {
      await becomeReady();
      await controller.startTake();

      await controller.stopTake();

      expect(controller.stage, CaptureStage.ready);
      expect(controller.lastSaved, isNotNull);
      expect(repository.saved, hasLength(1));
      expect(session.unlockCount, 1);
    });

    test('the filed clip carries the tempo it was played at', () async {
      await becomeReady();
      controller.incrementBpm();
      controller.setTimeSignature(3);

      await controller.startTake();
      await controller.stopTake();

      final filed = controller.lastSaved!;
      expect(filed.bpm, 121);
      expect(filed.timeSignature, 3);
      expect(filed.tuningMode, 'Standard');
      expect(filed.lensDirection, LensDirection.back);
    });

    test('its id and title agree with when the take started', () async {
      await becomeReady();
      await controller.startTake();
      await controller.stopTake();

      final filed = controller.lastSaved!;
      expect(filed.id, startsWith('20'));
      expect(filed.title, startsWith('Idea '));
      expect(
        filed.createdAt.difference(DateTime.now()).abs(),
        lessThan(const Duration(minutes: 1)),
      );
    });

    test('with the click off, the clip says so and logs no beats', () async {
      await becomeReady();
      controller.toggleClick();

      await controller.startTake();
      await controller.stopTake();

      final filed = controller.lastSaved!;
      expect(filed.metronomeOn, isFalse);
      expect(filed.beatOffsetsMs, isEmpty);
      expect(filed.countInBeats, 0);
      expect(filed.musicStartOffsetMs, 0);
    });

    test('stopping when nothing is recording does nothing', () async {
      await becomeReady();

      await controller.stopTake();

      expect(repository.saved, isEmpty);
      expect(session.calls, ['open']);
    });

    test('a stop that fails says so and does not invent a clip', () async {
      final failing = FakeCaptureSession(
        failOnStop: const CaptureException(
          'The recording would not stop cleanly.',
        ),
      );
      final failed = CaptureController(
        session: failing,
        repository: repository,
      );
      addTearDown(failed.dispose);

      await failing.open();
      failed.stage = CaptureStage.ready;
      await failed.startTake();

      await failed.stopTake();

      expect(failed.stage, CaptureStage.ready);
      expect(failed.error, 'The recording would not stop cleanly.');
      expect(failed.lastSaved, isNull);
      expect(repository.saved, isEmpty);
    });

    test('a take that cannot be filed is reported, not silently lost',
        () async {
      repository.failWrites = const IdeaStorageException(
        'The take was recorded but could not be saved to your ideas.',
        strandedVideoPath: '/tmp/stranded.mp4',
      );

      await becomeReady();
      await controller.startTake();
      await controller.stopTake();

      expect(controller.lastSaved, isNull);
      expect(controller.error, contains('could not be saved'));
      expect(
        controller.error,
        contains('/tmp/stranded.mp4'),
        reason: 'a clip in the wrong place is recoverable; the player has to '
            'be told where it is',
      );
      expect(controller.stage, CaptureStage.ready);
    });
  });

  group('interruptions', () {
    test('backgrounding stops and files the take', () async {
      final take = await _writeTake();
      session.nextVideoPath = take.path;
      addTearDown(() => take.parent.delete(recursive: true));

      await becomeReady();
      await controller.startTake();

      await controller.handleLifecycle(AppLifecycleState.paused);

      expect(controller.isRecording, isFalse);
      expect(repository.saved, hasLength(1));
      expect(controller.notice, contains('background'));
    });

    test('backgrounding also hands the camera back', () async {
      await becomeReady();

      await controller.handleLifecycle(AppLifecycleState.paused);

      expect(
        session.disposed,
        isTrue,
        reason: 'Android revokes the camera from a backgrounded app, and '
            'holding it would block any other app from recording',
      );
      expect(controller.stage, CaptureStage.preparing);
    });

    test('going inactive does not stop a take', () async {
      await becomeReady();
      await controller.startTake();

      // Pulling down the notification shade or the control centre reports
      // inactive. Stopping a take for that would be worse than anything it
      // prevents.
      await controller.handleLifecycle(AppLifecycleState.inactive);

      expect(controller.isRecording, isTrue);
      expect(repository.saved, isEmpty);
    });

    test('the camera giving up mid-take is reported honestly', () async {
      await becomeReady();
      await controller.startTake();

      // The platform ended the recording, so there is no file to hand back
      // and nothing can be rescued. Saying the take was saved would be a
      // lie.
      session.simulateUnexpectedStop('the camera faulted');
      await pumpEventQueue();

      expect(controller.isRecording, isFalse);
      expect(controller.error, contains('the camera faulted'));
      expect(controller.lastSaved, isNull);
      expect(repository.saved, isEmpty);
    });

    test('an unexpected stop when not recording is ignored', () async {
      await becomeReady();

      session.simulateUnexpectedStop();
      await pumpEventQueue();

      expect(controller.error, isNull);
      expect(controller.stage, CaptureStage.ready);
    });
  });

  group('disposal', () {
    test('a screen closed mid-start does not touch its notifier', () async {
      final slow = FakeCaptureSession(
        startDelay: const Duration(milliseconds: 20),
      );
      final closing = CaptureController(
        session: slow,
        repository: repository,
      );

      await slow.open();
      closing.stage = CaptureStage.ready;

      final starting = closing.startTake();
      closing.dispose();

      // Would throw "used after dispose" if the controller carried on.
      await expectLater(starting, completes);
      expect(slow.disposed, isTrue);
    });

    test('disposing releases the session', () async {
      final ownSession = FakeCaptureSession();
      final own = CaptureController(
        session: ownSession,
        repository: repository,
      );
      await ownSession.open();

      own.dispose();

      expect(ownSession.disposed, isTrue);
      expect(ownSession.onUnexpectedStop, isNull);
    });
  });

  group('messages', () {
    test('are cleared once shown', () async {
      await becomeReady();
      await controller.flipLens();
      controller.error = 'something';

      controller.dismissMessage();

      expect(controller.error, isNull);
      expect(controller.notice, isNull);
    });
  });

  test('the soft length cap is well short of filling a phone', () {
    expect(CaptureController.maxTakeLength, const Duration(minutes: 10));
    expect(
      CaptureController.warnAfter,
      lessThan(CaptureController.maxTakeLength),
    );
  });
}

Future<File> _writeTake() async {
  final dir = await Directory.systemTemp.createTemp('capture_take');
  final file = File('${dir.path}/take.mp4');
  await file.writeAsString('video-bytes');
  return file;
}
