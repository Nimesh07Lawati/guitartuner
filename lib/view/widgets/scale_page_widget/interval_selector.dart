import 'package:flutter/material.dart';

import '../../../models/scale.dart';
import 'degree_palette.dart';
import 'scale_chip.dart';

/// The interval highlighter: seven chips, any number of them on at once.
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
  final VoidCallback onTriad;
  final VoidCallback onSeventh;
  final VoidCallback onAll;
  final VoidCallback onRootsOnly;

  const IntervalSelector({
    super.key,
    required this.scale,
    required this.selected,
    required this.onToggle,
    required this.onTriad,
    required this.onSeventh,
    required this.onAll,
    required this.onRootsOnly,
  });

  static const Set<int> _triad = {0, 2, 4};
  static const Set<int> _seventh = {0, 2, 4, 6};
  static const Set<int> _all = {0, 1, 2, 3, 4, 5, 6};
  static const Set<int> _rootsOnly = {0};

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScaleSectionHeader(title: 'Highlight intervals'),
        Row(
          children: [
            for (var degree = 0; degree < 7; degree++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: degree == 6 ? 0 : 6),
                  child: _DegreeChip(
                    label: scale.labelAt(degree),
                    note: scale.noteAt(degree).text,
                    colour: DegreePalette.of(degree),
                    selected: selected.contains(degree),
                    onTap: () => onToggle(degree),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _preset('Root only', _rootsOnly, onRootsOnly),
            _preset('Triad 1·3·5', _triad, onTriad),
            _preset('7th chord', _seventh, onSeventh),
            _preset('Whole scale', _all, onAll),
          ],
        ),
      ],
    );
  }

  Widget _preset(String label, Set<int> degrees, VoidCallback onTap) {
    return ScaleChip(
      label: label,
      selected: setEquals(selected, degrees),
      onTap: onTap,
    );
  }

  static bool setEquals(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);
}

/// A chip for one degree, wearing the colour its notes take on the neck.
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
