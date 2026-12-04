import 'package:flutter/material.dart';

import '../../../models/tuning_mode.dart';
import '../../widgets/guitar_tuner_page_widget/tuning_mode_selector.dart';
import '../../widgets/scale_page_widget/fretboard_view.dart';
import '../../widgets/scale_page_widget/interval_selector.dart';
import '../../widgets/scale_page_widget/mode_selector.dart';
import '../../widgets/scale_page_widget/root_selector.dart';
import '../../widgets/scale_page_widget/scale_info_panel.dart';
import '../../widgets/scale_page_widget/shape_selector.dart';
import 'scale_visualizer_controller.dart';

/// The scale visualiser.
///
/// Laid out with the neck pinned between the readout above it and the pickers
/// below, so changing a chip never scrolls the fretboard out of sight — the
/// point of every control here is the change it makes to the neck, and that
/// is only useful if you can see the neck while you make it.
class ScaleVisualizerScreen extends StatefulWidget {
  const ScaleVisualizerScreen({super.key});

  @override
  State<ScaleVisualizerScreen> createState() => _ScaleVisualizerScreenState();
}

class _ScaleVisualizerScreenState extends State<ScaleVisualizerScreen> {
  late final ScaleVisualizerController controller;

  @override
  void initState() {
    super.initState();
    controller = ScaleVisualizerController();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF141414),
      appBar: AppBar(
        title: const Text(
          'Scale Visualizer',
          style: TextStyle(fontWeight: FontWeight.w300, letterSpacing: 1.5),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          AnimatedBuilder(
            animation: controller,
            builder: (_, __) => IconButton(
              tooltip: 'Tuning: ${controller.tuning.name}',
              icon: const Icon(Icons.settings_input_component_outlined),
              onPressed: () => TuningModeSelector.show(
                context,
                current: controller.tuning,
                onSelect: controller.selectTuning,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: controller,
          builder: (_, __) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                  child: ScaleInfoPanel(
                    scale: controller.scale,
                    shape: controller.shape,
                    selectedNote: controller.selectedNote,
                    stringCount: controller.fretboard.stringCount,
                    highlightCount: controller.countOfSelected(),
                    selectedDegrees: controller.selectedDegrees,
                    labelStyle: controller.labelStyle,
                    onLabelStyleChanged: controller.setLabelStyle,
                  ),
                ),
                const SizedBox(height: 12),

                // The neck takes a fixed slice of the screen rather than
                // sizing to its content: it has to stay put while the pickers
                // below it change, and it has to leave room for them.
                SizedBox(
                  height: _neckHeight(context),
                  child: FretboardView(
                    fretboard: controller.fretboard,
                    scale: controller.scale,
                    notes: controller.notes,
                    shape: controller.shape,
                    selectedDegrees: controller.selectedDegrees,
                    labelStyle: controller.labelStyle,
                    selectedNote: controller.selectedNote,
                    onNoteTap: controller.selectNote,
                  ),
                ),
                const SizedBox(height: 6),
                _ScrollHint(showing: controller.shape?.fretRange),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IntervalSelector(
                          scale: controller.scale,
                          selected: controller.selectedDegrees,
                          onToggle: controller.toggleDegree,
                          onTriad: controller.showTriad,
                          onSeventh: controller.showSeventh,
                          onAll: controller.showAllDegrees,
                          onRootsOnly: controller.showRootsOnly,
                        ),
                        const SizedBox(height: 18),
                        ShapeSelector(
                          shapes: controller.shapes,
                          selectedIndex: controller.shapeIndex,
                          onSelect: controller.selectShape,
                        ),
                        const SizedBox(height: 18),
                        RootSelector(
                          choices: controller.rootChoices,
                          selected: controller.root,
                          preferSharps: controller.preferSharps,
                          onSelect: controller.selectRoot,
                          onToggleAccidental: controller.toggleAccidental,
                        ),
                        const SizedBox(height: 18),
                        ModeSelector(
                          selected: controller.mode,
                          onSelect: controller.selectMode,
                        ),
                        const SizedBox(height: 10),
                        _TuningRow(
                          tuning: controller.tuning,
                          onTap: () => TuningModeSelector.show(
                            context,
                            current: controller.tuning,
                            onSelect: controller.selectTuning,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// A neck tall enough for six strings to be tappable, but never so tall
  /// that the interval chips fall below the fold on a small phone.
  double _neckHeight(BuildContext context) {
    final available = MediaQuery.sizeOf(context).height;
    return (available * 0.26).clamp(150.0, 230.0);
  }
}

class _ScrollHint extends StatelessWidget {
  final String? showing;

  const _ScrollHint({required this.showing});

  @override
  Widget build(BuildContext context) {
    final showing = this.showing;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.swap_horiz,
            size: 13,
            color: Colors.white.withValues(alpha: 0.28),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              showing == null
                  ? 'Drag the neck to see all 17 frets'
                  : 'Showing $showing · drag the neck to explore',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.28),
                fontSize: 10.5,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TuningRow extends StatelessWidget {
  final TuningMode tuning;
  final VoidCallback onTap;

  const _TuningRow({required this.tuning, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.settings_input_component_outlined,
              size: 16,
              color: Colors.white.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 10),
            Text(
              'Tuning',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.1,
              ),
            ),
            const Spacer(),

            // The name and the string layout are stacked rather than set side
            // by side: 'Half Step Down' next to 'Eb Ab Db Gb Bb Eb' is wider
            // than a narrow phone, and letter-spaced note names do not
            // ellipsise into anything readable.
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    tuning.name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    tuning.description,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.4),
                      fontSize: 11,
                      letterSpacing: 1.1,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }
}
