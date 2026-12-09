import 'package:flutter/material.dart';

import '../../../models/scale_family.dart';
import 'scale_chip.dart';

/// The modes of the selected scale, each labelled with its familiar alias
/// where it has one.
///
/// Showing 'Aeolian · Natural Minor' rather than just 'Aeolian' is the
/// difference between a screen that teaches the modes and one that assumes
/// you already know them.
class ModeSelector extends StatelessWidget {
  final ScaleMode selected;
  final ValueChanged<ScaleMode> onSelect;

  /// 'Same notes as Eb major', or null for a parent scale. Shown beside the
  /// description because it is the answer to the question a mode row
  /// provokes — why does C Aeolian have three flats?
  final String? parentNote;

  const ModeSelector({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.parentNote,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: kScalePanelInset),
          child: Row(
            children: [
              // The modes of whichever family is selected: seven for the
              // major scale, five for a pentatonic.
              for (final mode in selected.family.modes)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ScaleChip(
                    label: mode.name,
                    sublabel: mode.alias.isEmpty ? ' ' : mode.alias,
                    selected: mode.rotation == selected.rotation,
                    onTap: () => onSelect(mode),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kScalePanelInset),
          child: Text(
            parentNote == null
                ? selected.description
                : '${selected.description}  ·  $parentNote',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.5),
              fontSize: 12,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ],
    );
  }
}
