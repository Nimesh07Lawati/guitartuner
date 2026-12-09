import 'package:flutter/material.dart';

import '../../../models/scale.dart';
import 'degree_palette.dart';
import 'fretboard_view.dart';
import 'scale_chip.dart';

/// The interval highlighter: one chip per note of the scale, any number of
/// them on at once.
///
/// This is the control the screen exists for. Selecting root, third and fifth
/// together is how you find the triad hiding inside a position, and that only
/// works if the chips are a multi-select and each one carries the colour its
/// notes will take on the neck — otherwise the player has to learn a legend
/// before the highlight means anything.
class IntervalSelector extends StatelessWidget {
  final Scale scale;
  final Set<int> selected;
  final ValueChanged<int> onToggle;

  /// Preset groupings, offered because the useful combinations are few and
  /// building them one chip at a time is four taps instead of one.
  final ValueChanged<Set<int>> onPreset;

  /// Switches the dots between note names and interval numbers. It lives up
  /// here because it answers the same question the chips do — what the
  /// highlight is telling you.
  final FretLabel labelStyle;
  final ValueChanged<FretLabel> onLabelStyleChanged;

  const IntervalSelector({
    super.key,
    required this.scale,
    required this.selected,
    required this.onToggle,
    required this.onPreset,
    required this.labelStyle,
    required this.onLabelStyleChanged,
  });

  @override
  Widget build(BuildContext context) {
    final triad = scale.triadDegrees;
    final seventh = scale.seventhDegrees;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScaleSectionHeader(
          title: 'Intervals',
          trailing: _LabelToggle(
            value: labelStyle,
            onChanged: onLabelStyleChanged,
          ),
        ),
        Row(
          children: [
            for (var degree = 0; degree < scale.degreeCount; degree++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: degree == scale.degreeCount - 1 ? 0 : 6,
                  ),
                  child: _DegreeChip(
                    label: scale.labelAt(degree),
                    note: scale.noteAt(degree).text,
                    colour: DegreePalette.of(scale.intervalNumberAt(degree)),
                    selected: selected.contains(degree),
                    onTap: () => onToggle(degree),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        const ScaleSectionHeader(title: 'Presets'),
        // Two to a row at a shared width. Left to size themselves these wrap
        // three-then-one on a narrow phone, which reads as a stray chip
        // rather than a set of four equivalent choices.
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 8.0;
            final width = (constraints.maxWidth - spacing) / 2;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final preset in [
                  ('Root only', scale.rootDegrees),
                  ('Triad 1·3·5', triad),
                  // A major pentatonic has no seventh, so the preset would
                  // repeat the triad under a name that promises more than it
                  // gives.
                  if (!_sameSet(seventh, triad)) ('7th chord', seventh),
                  ('Whole scale', scale.allDegrees),
                ])
                  SizedBox(width: width, child: _preset(preset.$1, preset.$2)),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _preset(String label, Set<int> degrees) {
    return ScaleChip(
      label: label,
      selected: _sameSet(selected, degrees),
      onTap: () => onPreset(degrees),
    );
  }

  static bool _sameSet(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);
}

/// A chip for one interval, wearing the colour its notes take on the neck.
class _DegreeChip extends StatelessWidget {
  final String label;
  final String note;
  final Color colour;
  final bool selected;
  final VoidCallback onTap;

  const _DegreeChip({
    required this.label,
    required this.note,
    required this.colour,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? colour.withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? colour : colour.withValues(alpha: 0.3),
            width: 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? DegreePalette.onFilled : Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
            Text(
              note,
              style: TextStyle(
                color: selected
                    ? DegreePalette.onFilled.withValues(alpha: 0.75)
                    : Colors.white.withValues(alpha: 0.4),
                fontSize: 9,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Switches the dots between note names and interval numbers.
class _LabelToggle extends StatelessWidget {
  final FretLabel value;
  final ValueChanged<FretLabel> onChanged;

  const _LabelToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          _option('Notes', FretLabel.note),
          _option('Numbers', FretLabel.degree),
        ],
      ),
    );
  }

  Widget _option(String label, FretLabel option) {
    final selected = value == option;

    return GestureDetector(
      onTap: () => onChanged(option),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFF27121).withValues(alpha: 0.9)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white54,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
