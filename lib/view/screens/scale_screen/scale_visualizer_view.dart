import 'package:flutter/material.dart';

import '../../../models/tuning_mode.dart';
import '../../widgets/guitar_tuner_page_widget/tuning_mode_selector.dart';
import '../../widgets/scale_page_widget/fretboard_view.dart';
import '../../widgets/scale_page_widget/interval_selector.dart';
import '../../widgets/scale_page_widget/mode_selector.dart';
import '../../widgets/scale_page_widget/neck_status_bar.dart';
import '../../widgets/scale_page_widget/root_selector.dart';
import '../../widgets/scale_page_widget/scale_chip.dart';
import '../../widgets/scale_page_widget/scale_family_dropdown.dart';
import '../../widgets/scale_page_widget/shape_selector.dart';
import 'scale_visualizer_controller.dart';

/// The scale visualiser.
///
/// The neck is pinned between the app bar and the pickers, so changing a chip
/// never scrolls the fretboard out of sight — the point of every control here
/// is the change it makes to the neck, and that is only useful if you can see
/// the neck while you make it.
///
/// The scale's name and spelling are the app bar's title rather than a card
/// of their own. They are what the screen is showing, they never change
/// height, and putting them there gives the fretboard back the hundred and
/// fifty pixels a card was spending to say so.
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

  void _openTuningPicker() {
    TuningModeSelector.show(
      context,
      current: controller.tuning,
      onSelect: controller.selectTuning,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (_, __) {
        final scale = controller.scale;

        return Scaffold(
          backgroundColor: const Color(0xFF141414),
          appBar: AppBar(
            titleSpacing: 4,
            backgroundColor: Colors.transparent,
            elevation: 0,
            foregroundColor: Colors.white,
            title: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  scale.name,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.2,
                  ),
                ),
                Text(
                  scale.spelling,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF27121),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.3,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Tuning: ${controller.tuning.name}',
                icon: const Icon(Icons.settings_input_component_outlined),
                onPressed: _openTuningPicker,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                // The neck takes a fixed slice of the screen rather than
                // sizing to its content: it has to stay put while the pickers
                // below it change, and it has to leave room for them.
                SizedBox(
                  height: _neckHeight(context),
                  child: FretboardView(
                    fretboard: controller.fretboard,
                    scale: scale,
                    notes: controller.notes,
                    shape: controller.shape,
                    selectedDegrees: controller.selectedDegrees,
                    labelStyle: controller.labelStyle,
                    selectedNote: controller.selectedNote,
                    onNoteTap: controller.selectNote,
                  ),
                ),
                NeckStatusBar(
                  scale: scale,
                  shape: controller.shape,
                  selectedNote: controller.selectedNote,
                  stringCount: controller.fretboard.stringCount,
                  highlightCount: controller.countOfSelected(),
                  selectedDegrees: controller.selectedDegrees,
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IntervalSelector(
                          scale: scale,
                          selected: controller.selectedDegrees,
                          onToggle: controller.toggleDegree,
                          onPreset: controller.selectDegrees,
                          labelStyle: controller.labelStyle,
                          onLabelStyleChanged: controller.setLabelStyle,
                        ),
                        const SizedBox(height: 18),
                        ShapeSelector(
                          shapes: controller.shapes,
                          selectedIndex: controller.shapeIndex,
                          onSelect: controller.selectShape,
                          notesPerString: controller.family.notesPerString,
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
                        const ScaleSectionHeader(title: 'Scale'),
                        ScaleFamilyDropdown(
                          selected: controller.family,
                          onSelect: controller.selectFamily,
                        ),
                        const SizedBox(height: 10),
                        ModeSelector(
                          selected: controller.mode,
                          onSelect: controller.selectMode,
                          parentNote: scale.parentNote,
                        ),
                        const SizedBox(height: 14),
                        _TuningRow(
                          tuning: controller.tuning,
                          onTap: _openTuningPicker,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A neck tall enough for six strings to be comfortably tappable. It gets a
  /// larger share of the screen than it did when a card sat above it.
  double _neckHeight(BuildContext context) {
    final available = MediaQuery.sizeOf(context).height;
    return (available * 0.30).clamp(170.0, 270.0);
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
