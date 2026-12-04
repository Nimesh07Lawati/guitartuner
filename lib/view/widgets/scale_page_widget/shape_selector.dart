import 'package:flutter/material.dart';

import '../../../models/scale_shape.dart';
import 'scale_chip.dart';

/// The seven positions, plus a whole-neck option.
///
/// Each position is labelled both by number and by the mode it starts on,
/// because those are the two ways players refer to them — "shape 3" and "the
/// Phrygian shape" are the same thing, and seeing them on one chip is how the
/// connection gets made.
class ShapeSelector extends StatelessWidget {
  final List<ScaleShape> shapes;

  /// Index of the selected position, or null for the whole neck.
  final int? selectedIndex;

  final ValueChanged<int?> onSelect;

  const ShapeSelector({
    super.key,
    required this.shapes,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScaleSectionHeader(title: 'Position · 3 per string'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ScaleChip(
                  label: 'All',
                  sublabel: 'whole neck',
                  selected: selectedIndex == null,
                  onTap: () => onSelect(null),
                ),
              ),
              for (var i = 0; i < shapes.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ScaleChip(
                    label: '${shapes[i].number}',
                    sublabel: shapes[i].subtitle,
                    selected: selectedIndex == i,
                    minWidth: 76,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
