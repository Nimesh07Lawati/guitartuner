import 'package:flutter/material.dart';

import '../../../models/scale_shape.dart';
import 'scale_chip.dart';

/// The scale's positions, plus a whole-neck option.
///
/// Each position is labelled both by number and by the mode it starts on,
/// because those are the two ways players refer to them — "shape 3" and "the
/// Phrygian shape" are the same thing, and seeing them on one chip is how the
/// connection gets made. The same holds for the pentatonic boxes, where
/// "box 1" of A minor and "box 5" of C major are one shape under two names.
class ShapeSelector extends StatelessWidget {
  final List<ScaleShape> shapes;

  /// Index of the selected position, or null for the whole neck.
  final int? selectedIndex;

  final ValueChanged<int?> onSelect;

  /// How many notes of the scale each string carries — three for a
  /// seven-note scale, two for a pentatonic. Part of the heading because it
  /// is how players name the system they are practising.
  final int notesPerString;

  const ShapeSelector({
    super.key,
    required this.shapes,
    required this.selectedIndex,
    required this.onSelect,
    required this.notesPerString,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kScalePanelInset),
          child: ScaleSectionHeader(
            title: 'Position · $notesPerString per string',
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          // Padding inside the scroll view rather than around it, so the
          // first chip lines up with the headings and the last one can still
          // slide to the edge.
          padding: const EdgeInsets.symmetric(horizontal: kScalePanelInset),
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
