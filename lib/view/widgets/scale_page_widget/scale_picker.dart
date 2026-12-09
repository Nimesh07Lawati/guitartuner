import 'package:flutter/material.dart';

import '../../../models/scale_family.dart';

/// Picks a scale by name.
///
/// A dropdown rather than the row of chips the modes use, because this list
/// is the one that keeps growing — the blues scales and the symmetrical ones
/// are the same shape of thing again, and a chip row that scrolls sideways
/// past a dozen entries hides most of them.
///
/// The list is named scales rather than parent families: someone looking for
/// natural minor should find it here, not have to know it is the major
/// scale's sixth mode. Which is also why the value can be null — tap your way
/// to Dorian on the mode row and no entry here is selected, because Dorian is
/// not one of the names this list offers. The closed button says what the
/// mode is in that case rather than pretending one of the entries is on.
class ScalePicker extends StatelessWidget {
  final ScaleMode selected;
  final ValueChanged<ScaleMode> onSelect;

  const ScalePicker({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final choice = ScaleChoice.forMode(selected);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ScaleChoice>(
          value: choice,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          dropdownColor: const Color(0xFF1E1E1E),
          icon: const Icon(Icons.expand_more, color: Color(0xFFF27121)),
          // Shown when the current mode has no name in the list. It carries
          // the family so the row below it is accounted for: 'Major scale ·
          // Dorian' explains why seven mode chips are showing.
          hint: _ClosedLabel(
            '${selected.family.name}  ·  ${selected.name}',
            muted: true,
          ),
          // No `style` override: DropdownButton replaces the ambient text
          // style with it rather than merging, so a TextStyle that names only
          // a colour also drops the font family, and every row falls back to
          // the platform default instead of the app's.
          onChanged: (value) {
            if (value != null) onSelect(value.mode);
          },
          // The closed button shows the name alone; the menu rows carry the
          // description too, which is where someone choosing between scales
          // actually needs it.
          selectedItemBuilder: (_) => [
            for (final entry in ScaleChoice.all) _ClosedLabel(entry.name),
          ],
          items: [
            for (final entry in ScaleChoice.all)
              DropdownMenuItem<ScaleChoice>(
                value: entry,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.name,
                      style: TextStyle(
                        color: entry == choice
                            ? const Color(0xFFF27121)
                            : Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      entry.description,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.45),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ClosedLabel extends StatelessWidget {
  final String text;
  final bool muted;

  const _ClosedLabel(this.text, {this.muted = false});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: muted ? Colors.white.withValues(alpha: 0.75) : Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
