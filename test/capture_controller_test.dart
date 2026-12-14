import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/capture_access.dart';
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

    test('the preview is hidden while the lens is changing', () async {
      final slow = FakeCaptureSession(
        flipDelay: const Duration(milliseconds: 20),
      );
      final switching = CaptureController(
        session: slow,
        repository: repository,
      );
      addTearDown(switching.dispose);

      await slow.open();
      switching.stage = CaptureStage.ready;
      expect(switching.isPreviewReady, isTrue);

      final flipping = switching.flipLens();

      // The regression this guards: the plugin keeps reporting itself
      // initialized while it tears one lens down and brings the other up,
      // so without this the screen goes on drawing a texture that no longer
      // exists — a black rectangle where the picture should be.
      expect(slow.isInitialized, isTrue, reason: 'the session still claims it');
      expect(switching.isPreviewReady, isFalse);
      expect(switching.isSwitchingLens, isTrue);

      await flipping;

      expect(switching.isPreviewReady, isTrue);
      expect(switching.isSwitchingLens, isFalse);
      expect(switching.lens, LensDirection.front);
    });

    test('a second tap mid-switch does not tear the camera down twice',
        () async {
      final slow = FakeCaptureSession(
        flipDelay: const Duration(milliseconds: 20),
      );
      final switching = CaptureController(
        session: slow,
        repository: repository,
      );
      addTearDown(switching.dispose);

      await slow.open();
      switching.stage = CaptureStage.ready;

      final first = switching.flipLens();
      expect(switching.canFlipLens, isFalse);
      final second = switching.flipLens();
      await Future.wait([first, second]);

      expect(slow.calls.where((call) => call == 'flip').length, 1);
      expect(switching.lens, LensDirection.front);
    });

    test('a switch that fails says so and leaves the preview usable',
        () async {
      final failing = FakeCaptureSession(
        failOnFlip: const CaptureException(
          'The camera could not be switched.',
        ),
      );
      final switching = CaptureController(
        session: failing,
        repository: repository,
      );
      addTearDown(switching.dispose);

      await failing.open();
      switching.stage = CaptureStage.ready;

      await switching.flipLens();

      expect(switching.error, 'The camera could not be switched.');
      expect(switching.isSwitchingLens, isFalse);
      expect(
        switching.isPreviewReady,
        isTrue,
        reason: 'a failed switch must not leave the screen permanently blank',
      );
      expect(switching.lens, LensDirection.back);
    });

    test('the lens cannot be changed in the middle of a take', () async {
      await becomeReady();
      await controller.startTake();

      expect(controller.canFlipLens, isFalse);

      await controller.flipLens();

      expect(
        session.calls.contains('flip'),
        isFalse,
        reason: 'no camera platform can swap sensors without ending the file',
      );
      expect(controller.lens, LensDirection.back);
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

  group('the first permission grant', () {
    /// Replays the sequence a real first grant goes through: the prompt goes
    /// up, the system dialog backgrounds the app, the player taps Allow, the
    /// app resumes, and only then does the request complete.
    ///
    /// This is the sequence that produced "the camera is not available" over
    /// a black preview. The resume used to find `access` still pending —
    /// because the request had not returned yet — go and check permissions
    /// itself, and open the camera; then the original request returned and
    /// opened it a second time. Each open releases the camera before
    /// claiming it, so the second tore down what the first had just built.
    Future<CaptureController> grantMidPrompt(
      FakeCaptureSession session, {
      required CaptureAccess verdict,
    }) async {
      late CaptureController controller;
      final promptAnswered = Completer<CaptureAccess>();

      controller = CaptureController(
        session: session,
        repository: repository,
        probeAccess: ({required bool prompt}) {
          if (!prompt) return Future.value(verdict);
          return promptAnswered.future;
        },
      );

      final opening = controller.open();

      // The system dialog is up, and the app is backgrounded behind it.
      await controller.handleLifecycle(AppLifecycleState.paused);
      await controller.handleLifecycle(AppLifecycleState.resumed);

      promptAnswered.complete(verdict);
      await opening;
      await pumpEventQueue();

      return controller;
    }

    test('opens the camera exactly once', () async {
      final session = FakeCaptureSession(
        openDelay: const Duration(milliseconds: 10),
      );

      final controller = await grantMidPrompt(
        session,
        verdict: CaptureAccess.granted,
      );
      addTearDown(controller.dispose);

      expect(
        session.calls.where((call) => call == 'open').length,
        1,
        reason: 'two opens leave the second disposing the first camera',
      );
    });

    test('ends up ready, with a live preview and no error', () async {
      final session = FakeCaptureSession();

      final controller = await grantMidPrompt(
        session,
        verdict: CaptureAccess.granted,
      );
      addTearDown(controller.dispose);

      expect(controller.stage, CaptureStage.ready);
      expect(controller.isPreviewReady, isTrue);
      expect(controller.error, isNull);
      expect(session.disposed, isFalse);
    });

    test('the dialog backgrounding the app does not release the camera',
        () async {
      final session = FakeCaptureSession();

      final controller = await grantMidPrompt(
        session,
        verdict: CaptureAccess.granted,
      );
      addTearDown(controller.dispose);

      expect(
        session.calls.where((call) => call == 'dispose'),
        isEmpty,
        reason: 'the dialog sits on top of our own screen; it is not a trip '
            'away from it',
      );
    });

    test('a refusal still lands on the permission notice', () async {
      final session = FakeCaptureSession();

      final controller = await grantMidPrompt(
        session,
        verdict: CaptureAccess.denied,
      );
      addTearDown(controller.dispose);

      expect(controller.stage, CaptureStage.unavailable);
      expect(controller.access, CaptureAccess.denied);
      expect(session.calls.contains('open'), isFalse);
    });

    test('a permanent refusal routes to system settings', () async {
      final session = FakeCaptureSession();

      final controller = await grantMidPrompt(
        session,
        verdict: CaptureAccess.blocked,
      );
      addTearDown(controller.dispose);

      expect(controller.stage, CaptureStage.unavailable);
      expect(
        controller.access,
        CaptureAccess.blocked,
        reason: 'on iOS the system prompt never comes back, so Open Settings '
            'is the only way out',
      );
    });
  });

  group('re-acquiring the camera', () {
    test('two resumes at once do not stand up two cameras', () async {
      final session = FakeCaptureSession(
        openDelay: const Duration(milliseconds: 10),
      );
      final resuming = CaptureController(
        session: session,
        repository: repository,
        probeAccess: ({required bool prompt}) async => CaptureAccess.granted,
      );
      addTearDown(resuming.dispose);

      resuming.access = CaptureAccess.granted;

      await Future.wait([
        resuming.handleLifecycle(AppLifecycleState.resumed),
        resuming.handleLifecycle(AppLifecycleState.resumed),
      ]);

      expect(session.calls.where((call) => call == 'open').length, 1);
      expect(resuming.isPreviewReady, isTrue);
    });

    test('a resume with the camera already up does nothing', () async {
      await becomeReady();

      await controller.handleLifecycle(AppLifecycleState.resumed);

      expect(session.calls, ['open']);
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
