import 'package:flutter/material.dart';

import '../../../models/scale_family.dart';
import '../../../models/tuning_mode.dart';
import '../../widgets/guitar_tuner_page_widget/tuning_mode_selector.dart';
import '../../widgets/scale_page_widget/control_tabs.dart';
import '../../widgets/scale_page_widget/fretboard_view.dart';
import '../../widgets/scale_page_widget/interval_selector.dart';
import '../../widgets/scale_page_widget/mode_selector.dart';
import '../../widgets/scale_page_widget/neck_status_bar.dart';
import '../../widgets/scale_page_widget/root_selector.dart';
import '../../widgets/scale_page_widget/scale_chip.dart';
import '../../widgets/scale_page_widget/scale_picker.dart';
import '../../widgets/scale_page_widget/shape_selector.dart';
import 'scale_visualizer_controller.dart';

/// The scale visualiser.
///
/// The screen is two fixed halves: the neck on top, and a control panel
/// underneath that never changes height. Everything the panel offers is a
/// change to the neck, so the neck has to stay in view and stay still while
/// the change is made — a single scroll holding every picker did neither,
/// because reaching the root chips pushed the fretboard off the screen and
/// each picker's height moved the ones below it.
///
/// The pickers are grouped into three tabs — scale, position, highlight —
/// rather than stacked. They are independent choices, only one is being made
/// at a time, and each tab reports what it is currently set to, so splitting
/// them hides no state.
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

  ScaleTab _tab = ScaleTab.scale;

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
                ScaleTabBar(
                  selected: _tab,
                  onSelect: (tab) => setState(() => _tab = tab),
                  values: {
                    ScaleTab.scale: _scaleLabel(),
                    ScaleTab.position: _positionLabel(),
                    ScaleTab.highlight: _highlightLabel(),
                  },
                ),
                Expanded(child: _panel()),
              ],
            ),
          ),
        );
      },
    );
  }

  /// The control panel: one tab's worth of pickers, scrollable only if the
  /// phone is too short for them, so on anything normal-sized nothing moves.
  Widget _panel() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 140),
      // Top-aligned: the switcher stacks its children and would otherwise
      // centre a short tab's controls in the panel, so the pickers would sit
      // at a different height in every tab.
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, if (current != null) current],
      ),
      // Keyed on the tab alone — a rebuild from a chip tap must not restart
      // the fade, or every selection would flicker the whole panel.
      child: SingleChildScrollView(
        key: ValueKey(_tab),
        padding: const EdgeInsets.only(top: 14, bottom: 20),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: switch (_tab) {
            ScaleTab.scale => _scaleControls(),
            ScaleTab.position => _positionControls(),
            ScaleTab.highlight => _highlightControls(),
          },
        ),
      ),
    );
  }

  /// The panel itself has no side padding, so the sideways-scrolling chip
  /// rows can run to the screen edge — a row that stops short of the edge
  /// looks like a row that ends there, rather than one with more to scroll.
  /// Everything else is inset by hand.
  Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: kScalePanelInset),
    child: child,
  );

  List<Widget> _scaleControls() {
    return [
      _inset(const ScaleSectionHeader(title: 'Scale')),
      _inset(
        ScalePicker(selected: controller.mode, onSelect: controller.selectMode),
      ),
      const SizedBox(height: 16),
      // Named for the family rather than just 'Mode', because the row is the
      // answer to "what else is in here" — and after picking natural minor
      // from the list above, which family that is has stopped being obvious.
      _inset(
        ScaleSectionHeader(title: 'Modes of ${controller.family.parentLabel}'),
      ),
      ModeSelector(
        selected: controller.mode,
        onSelect: controller.selectMode,
        parentNote: controller.scale.parentNote,
      ),
      const SizedBox(height: 16),
      _inset(
        RootSelector(
          choices: controller.rootChoices,
          selected: controller.root,
          preferSharps: controller.preferSharps,
          onSelect: controller.selectRoot,
          onToggleAccidental: controller.toggleAccidental,
        ),
      ),
    ];
  }

  List<Widget> _positionControls() {
    return [
      ShapeSelector(
        shapes: controller.shapes,
        selectedIndex: controller.shapeIndex,
        onSelect: controller.selectShape,
        notesPerString: controller.family.notesPerString,
      ),
      const SizedBox(height: 18),
      _inset(const ScaleSectionHeader(title: 'Tuning')),
      _inset(_TuningRow(tuning: controller.tuning, onTap: _openTuningPicker)),
    ];
  }

  List<Widget> _highlightControls() {
    return [
      _inset(
        IntervalSelector(
          scale: controller.scale,
          selected: controller.selectedDegrees,
          onToggle: controller.toggleDegree,
          onPreset: controller.selectDegrees,
          labelStyle: controller.labelStyle,
          onLabelStyleChanged: controller.setLabelStyle,
        ),
      ),
    ];
  }

  /// The name the scale goes by, falling back to the mode's own name for
  /// the modes nobody has a common name for.
  String _scaleLabel() =>
      ScaleChoice.forMode(controller.mode)?.name ?? controller.mode.name;

  /// 'Whole neck' or '3 of 5' — short enough for a third of the tab strip.
  String _positionLabel() {
    final index = controller.shapeIndex;
    if (index == null) return 'Whole neck';
    return '${controller.shapes[index].number} of ${controller.shapes.length}';
  }

  String _highlightLabel() {
    final scale = controller.scale;
    final selected = controller.selectedDegrees;

    if (_sameSet(selected, scale.rootDegrees)) return 'Roots';
    if (_sameSet(selected, scale.triadDegrees)) return 'Triad';
    if (_sameSet(selected, scale.seventhDegrees)) return '7th chord';
    if (_sameSet(selected, scale.allDegrees)) return 'Whole scale';
    return '${selected.length} intervals';
  }

  static bool _sameSet(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);

  /// A neck tall enough for six strings to be comfortably tappable, leaving
  /// the panel below it a fixed, predictable height.
  double _neckHeight(BuildContext context) {
    final available = MediaQuery.sizeOf(context).height;
    return (available * 0.33).clamp(180.0, 290.0);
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

            // The name and the string layout are stacked rather than set side
            // by side: 'Half Step Down' next to 'Eb Ab Db Gb Bb Eb' is wider
            // than a narrow phone, and letter-spaced note names do not
            // ellipsise into anything readable.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
