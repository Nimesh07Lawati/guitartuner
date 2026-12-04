import 'package:flutter/material.dart';
import 'package:guitartuner/models/mic_access.dart';
import 'package:guitartuner/view/widgets/guitar_tuner_page_widget/frequency_display.dart';
import 'package:guitartuner/view/widgets/guitar_tuner_page_widget/mic_permission_notice.dart';
import 'package:guitartuner/view/widgets/guitar_tuner_page_widget/radial_gauge.dart';
import 'package:guitartuner/view/widgets/guitar_tuner_page_widget/string_selector.dart';
import 'package:guitartuner/view/widgets/guitar_tuner_page_widget/tuning_header.dart';
import 'package:guitartuner/view/widgets/guitar_tuner_page_widget/tuning_mode_selector.dart';
import 'guitar_tuner_controller.dart';

class GuitarTunerScreen extends StatefulWidget {
  const GuitarTunerScreen({super.key});

  @override
  State<GuitarTunerScreen> createState() => _GuitarTunerScreenState();
}

class _GuitarTunerScreenState extends State<GuitarTunerScreen>
    with WidgetsBindingObserver {
  late GuitarTunerController controller;

  @override
  void initState() {
    super.initState();
    controller = GuitarTunerController();

    // Listening is what this screen is for, so it starts on open rather than
    // waiting to be told. Observing the lifecycle is the other half of that
    // decision: with no stop button, nothing else would ever release the
    // microphone when the app goes to the background.
    WidgetsBinding.instance.addObserver(this);
    controller.startTuning();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.resumed:
        // The player may have granted the microphone in settings while we
        // were away, which is the whole point of sending them there.
        controller.refreshMicAccess().then((_) {
          if (mounted) controller.startTuning();
        });
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        controller.stopTuning();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        return Scaffold(
          backgroundColor: const Color(0xFF141414),
          appBar: AppBar(
            title: const Text('Guitar Tuner'),
            backgroundColor: Colors.black,
          ),
          body: SafeArea(
            child: Column(
              children: [
                /// 🔹 HEADER (Tuning Mode + Status)
                TuningHeader(
                  mode: controller.currentMode,
                  statusText: controller.statusText,
                  statusColor: controller.statusColor,
                  onTapMode: () => TuningModeSelector.show(
                    context,
                    current: controller.currentMode,
                    onSelect: controller.changeTuningMode,
                  ),
                ),

                const SizedBox(height: 10),

                /// 🔹 STRING SELECTOR
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: StringSelector(
                    strings: controller.guitarStrings,
                    selectedIndex: controller.selectedIndex,
                    autoDetectedIndex: controller.autoDetectedIndex,
                    onSelect: controller.selectString,
                  ),
                ),

                const SizedBox(height: 20),

                /// 🔹 RADIAL GAUGE
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TunerRadialGauge(
                      needleValue: controller.cents,
                      string: controller.currentString,
                      statusColor: controller.statusColor,
                      autoDetected: controller.autoDetectedIndex != null,
                    ),
                  ),
                ),

                /// 🔹 FREQUENCY DISPLAY
                FrequencyDisplay(
                  isTuning: controller.isTuning,
                  currentFrequency: controller.currentFrequency,
                  targetFrequency: controller.currentString.frequency,
                  cents: controller.cents,
                  statusColor: controller.statusColor,
                  currentString: controller.currentString,
                  autoDetected: controller.autoDetectedIndex != null,
                ),

                /// 🔹 MICROPHONE ACCESS (only when we cannot hear)
                if (controller.micAccess != MicAccess.granted)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: MicPermissionNotice(
                      access: controller.micAccess,
                      onRequest: controller.startTuning,
                      onOpenSettings: controller.openSettings,
                    ),
                  ),

                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}
