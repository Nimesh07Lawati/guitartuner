import 'package:flutter/material.dart';

import '../../../models/scale_mode.dart';
import 'scale_chip.dart';

/// The seven modes, each labelled with its familiar alias where it has one.
///
/// Showing 'Aeolian · Natural Minor' rather than just 'Aeolian' is the
/// difference between a screen that teaches the modes and one that assumes
/// you already know them.
class ModeSelector extends StatelessWidget {
  final ScaleMode selected;
  final ValueChanged<ScaleMode> onSelect;

  const ModeSelector({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScaleSectionHeader(title: 'Mode'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              for (final mode in ScaleMode.all)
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
        Text(
          selected.description,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 12,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }
}
