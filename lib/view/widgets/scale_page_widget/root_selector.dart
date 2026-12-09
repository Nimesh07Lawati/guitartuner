import 'package:flutter/material.dart';

import '../../../models/note_name.dart';
import 'scale_chip.dart';

/// The twelve roots, with a sharp/flat switch.
///
/// The switch is not decoration. A guitarist reading a chart in E flat does
/// not want the neck labelled D sharp, and the two are the same pitch but not
/// the same name — so the spelling has to be the player's choice rather than
/// ours.
///
/// Laid out as a wrapped grid rather than a sideways scroll: twelve roots is
/// a known, fixed list, and a strip that scrolls hides half of it behind a
/// gesture nobody is told about. Wrapped, every key the player might want is
/// one tap away.
class RootSelector extends StatelessWidget {
  final List<NoteName> choices;
  final NoteName selected;
  final bool preferSharps;
  final ValueChanged<NoteName> onSelect;
  final VoidCallback onToggleAccidental;

  const RootSelector({
    super.key,
    required this.choices,
    required this.selected,
    required this.preferSharps,
    required this.onSelect,
    required this.onToggleAccidental,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScaleSectionHeader(
          title: 'Root',
          trailing: GestureDetector(
            onTap: onToggleAccidental,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              ),
              child: Text(
                preferSharps ? '♯ sharps' : '♭ flats',
                style: const TextStyle(
                  color: Color(0xFFF27121),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            // Six to a row on any phone, so the twelve roots land as two even
            // rows instead of a ragged wrap that moves a note to another line
            // when the accidentals change width.
            const perRow = 6;
            const spacing = 6.0;
            final width =
                (constraints.maxWidth - spacing * (perRow - 1)) / perRow;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final note in choices)
                  SizedBox(
                    width: width,
                    child: ScaleChip(
                      label: note.text,
                      // Compared by pitch so the selection survives a switch
                      // between spellings.
                      selected: note.pitchClass == selected.pitchClass,
                      dense: true,
                      onTap: () => onSelect(note),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
