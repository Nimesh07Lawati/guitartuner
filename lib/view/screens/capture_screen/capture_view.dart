import 'package:flutter/material.dart';

import '../../../utils/capture_session.dart';
import '../../../utils/display_format.dart';
import '../../../utils/idea_repository.dart';
import '../../widgets/capture_page_widget/beat_dots.dart';
import '../../widgets/capture_page_widget/capture_permission_notice.dart';
import '../../widgets/capture_page_widget/record_button.dart';
import '../../widgets/metronome_page_widget/bpm_controllers.dart';
import '../ideas_screen/idea_detail_view.dart';
import 'capture_controller.dart';

/// The record screen: camera preview, the metronome, and one button.
///
/// Takes its session and repository rather than building them, so a widget
/// test can run the whole screen with a fake camera.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, this.session, this.repository});

  /// Left null in the app, where the real camera is used.
  final CaptureSession? session;
  final IdeaRepository? repository;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  late final CaptureController controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    controller = CaptureController(
      session: widget.session ?? CameraCaptureSession(),
      repository: widget.repository ?? FileIdeaRepository(),
    );

    controller.open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  /// The camera is a shared resource and Android takes it back from a
  /// backgrounded app, so the controller releases and re-acquires it around
  /// a trip away — and stops a take in progress rather than losing it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    controller.handleLifecycle(state);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        _handleMessages(context);

        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              _preview(),
              _topBar(context),
              _bottomControls(),
            ],
          ),
        );
      },
    );
  }

  Widget _preview() {
    if (controller.stage == CaptureStage.unavailable) {
      return ColoredBox(
        color: const Color(0xFF141414),
        child: CapturePermissionNotice(
          access: controller.access,
          failure: controller.error,
          onRequest: controller.requestAccess,
          onOpenSettings: () async {
            await controller.openSystemSettings();
            // Coming back from Settings is not a lifecycle event this
            // screen can distinguish, so the permission is simply
            // re-checked on return.
            await controller.refreshAccess();
          },
        ),
      );
    }

    if (!controller.isPreviewReady) {
      return ColoredBox(
        color: const Color(0xFF0A0A0A),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFFF27121)),
              // Named, because a lens change takes long enough on some
              // phones that an unexplained blank screen reads as a crash.
              if (controller.isSwitchingLens)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Text(
                    'Switching camera…',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      // Tap-to-focus. Taken in local coordinates and handed on as a
      // fraction of the preview, which is what the camera wants.
      onTapDown: (details) {
        final size = context.size;
        if (size == null) return;
        controller.focusAt(
          Offset(
            (details.localPosition.dx / size.width).clamp(0.0, 1.0),
            (details.localPosition.dy / size.height).clamp(0.0, 1.0),
          ),
        );
      },
      child: controller.buildPreview(),
    );
  }

  Widget _topBar(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            _Scrim(
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                tooltip: 'Back',
                // Leaving mid-take would strand the recording in the OS
                // cache, so the take is stopped and filed first.
                onPressed: () async {
                  if (controller.isRecording) await controller.stopTake();
                  if (context.mounted) Navigator.pop(context);
                },
              ),
            ),
            const Spacer(),
            if (controller.stage == CaptureStage.recording ||
                controller.isBusy)
              _ElapsedPill(controller: controller),
            const Spacer(),
            _Scrim(
              child: IconButton(
                icon: Icon(
                  controller.saveToGallery
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_outlined,
                  color: controller.saveToGallery
                      ? const Color(0xFFF27121)
                      : Colors.white70,
                ),
                tooltip: controller.saveToGallery
                    ? 'Also saving a copy to your gallery'
                    : 'Not saving a copy to your gallery',
                onPressed: controller.isRecording
                    ? null
                    : () =>
                          controller.setSaveToGallery(
                            !controller.saveToGallery,
                          ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomControls() {
    if (controller.stage == CaptureStage.unavailable) {
      return const SizedBox.shrink();
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.75),
              Colors.black.withValues(alpha: 0.92),
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 24),
              _metronomeStrip(),
              _hintLine(),
              _recordRow(),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metronomeStrip() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            onPressed: controller.isMetronomeReady
                ? controller.toggleClick
                : null,
            tooltip: controller.clickEnabled
                ? 'Turn the click off'
                : 'Turn the click on',
            icon: Icon(
              controller.clickEnabled ? Icons.volume_up : Icons.volume_off,
              color: controller.clickEnabled
                  ? const Color(0xFFF27121)
                  : Colors.white54,
            ),
          ),
          // Same control as the metronome screen, in its compact layout.
          Flexible(
            child: FittedBox(
              child: BPMControls(
                bpm: controller.bpm,
                onPlus: controller.incrementBpm,
                onMinus: controller.decrementBpm,
                compact: true,
              ),
            ),
          ),
          _TimeSignatureButton(controller: controller),
        ],
      ),
    );
  }

  /// The one thing about the acoustic-bleed approach a player has to know.
  ///
  /// The click reaches the clip by coming out of the speaker and into the
  /// microphone, which means headphones leave the recording with no click
  /// in it at all. Stated plainly in the strip rather than as a dialog that
  /// gets dismissed and forgotten.
  Widget _hintLine() {
    final beatDots = Padding(
      padding: const EdgeInsets.only(top: 10),
      child: BeatDots(
        beatsPerBar: controller.timeSignature,
        currentBeat: controller.currentBeat,
        isActive: controller.isClickSounding,
      ),
    );

    if (!controller.clickEnabled) return beatDots;

    return Column(
      children: [
        beatDots,
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Text(
            controller.isRecording
                ? 'The click is recorded through the mic — on headphones it '
                      'will not be in the clip.'
                : 'Counting in ${controller.countInBeats} beats, then '
                      'recording through the mic.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ),
      ],
    );
  }

  Widget _recordRow() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: Center(
              child: IconButton(
                onPressed: controller.canFlipLens ? controller.flipLens : null,
                tooltip: 'Switch camera',
                icon: Icon(
                  Icons.flip_camera_ios_outlined,
                  size: 28,
                  color: controller.canFlipLens
                      ? Colors.white
                      : Colors.white24,
                ),
              ),
            ),
          ),
          RecordButton(
            isRecording: controller.isRecording,
            onPressed: switch (controller.stage) {
              CaptureStage.ready => controller.startTake,
              CaptureStage.recording => controller.stopTake,
              _ => null,
            },
          ),
          Expanded(
            child: Center(child: _LastSavedChip(controller: controller)),
          ),
        ],
      ),
    );
  }

  void _handleMessages(BuildContext context) {
    final message = controller.error ?? controller.notice;
    if (message == null) return;

    final isError = controller.error != null;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller.dismissMessage();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: Duration(seconds: isError ? 6 : 3),
          backgroundColor: isError
              ? const Color(0xFFE94057)
              : const Color(0xFF2A2A2A),
        ),
      );
    });
  }
}

/// The running time, driven off its own notifier so the five-a-second
/// updates do not rebuild the camera preview with them.
class _ElapsedPill extends StatelessWidget {
  const _ElapsedPill({required this.controller});

  final CaptureController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: controller.elapsed,
      builder: (_, elapsed, __) {
        final nearLimit = elapsed >= CaptureController.warnAfter;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFE94057),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatClipDuration(elapsed),
                style: TextStyle(
                  color: nearLimit ? const Color(0xFFF27121) : Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (nearLimit) ...[
                const SizedBox(width: 8),
                Text(
                  'limit ${CaptureController.maxTakeLength.inMinutes}:00',
                  style: const TextStyle(
                    color: Color(0xFFF27121),
                    fontSize: 11,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _TimeSignatureButton extends StatelessWidget {
  const _TimeSignatureButton({required this.controller});

  final CaptureController controller;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      initialValue: controller.timeSignature,
      color: const Color(0xFF2A2A2A),
      tooltip: 'Time signature',
      onSelected: controller.setTimeSignature,
      itemBuilder: (_) => [
        for (final beats in const [2, 3, 4, 5, 6])
          PopupMenuItem(value: beats, child: Text('$beats/4')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          '${controller.timeSignature}/4',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// A way straight into the take that was just filed, which is when you are
/// most likely to want to name it.
class _LastSavedChip extends StatelessWidget {
  const _LastSavedChip({required this.controller});

  final CaptureController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.isBusy) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Color(0xFFF27121),
        ),
      );
    }

    final clip = controller.lastSaved;
    if (clip == null) return const SizedBox.shrink();

    return TextButton(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => IdeaDetailScreen(
            clip: clip,
            repository: controller.repository,
          ),
        ),
      ),
      style: TextButton.styleFrom(foregroundColor: const Color(0xFFF27121)),
      child: const Text('Name it', style: TextStyle(fontSize: 13)),
    );
  }
}

/// A dark circle behind a control that sits over the live preview.
///
/// Without it a white icon disappears the moment the camera is pointed at
/// anything bright, which for a guitar filmed by a window is most of the
/// time.
class _Scrim extends StatelessWidget {
  const _Scrim({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withValues(alpha: 0.35),
      ),
      child: child,
    );
  }
}
