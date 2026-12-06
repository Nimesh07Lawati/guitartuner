import 'package:flutter/material.dart';

import '../../../models/scale_family.dart';

/// Picks which scale the modes below belong to.
///
/// A dropdown rather than the row of chips the modes use, because this list
/// is the one that keeps growing — harmonic minor, melodic minor, the blues
/// scales and the symmetrical ones are all the same shape of thing, and a
/// chip row that scrolls sideways past a dozen entries hides most of them.
class ScaleFamilyDropdown extends StatelessWidget {
  final ScaleFamily selected;
  final ValueChanged<ScaleFamily> onSelect;

  const ScaleFamilyDropdown({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<ScaleFamily>(
          value: selected,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          dropdownColor: const Color(0xFF1E1E1E),
          icon: const Icon(Icons.expand_more, color: Color(0xFFF27121)),
          // No `style` override: DropdownButton replaces the ambient text
          // style with it rather than merging, so a TextStyle that names only
          // a colour also drops the font family, and every row falls back to
          // the platform default instead of the app's.
          onChanged: (family) {
            if (family != null) onSelect(family);
          },
          // The closed button shows the name alone; the menu rows carry the
          // description too, which is where someone choosing between scales
          // actually needs it.
          selectedItemBuilder: (_) => [
            for (final family in ScaleFamily.all)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  family.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
          items: [
            for (final family in ScaleFamily.all)
              DropdownMenuItem<ScaleFamily>(
                value: family,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      family.name,
                      style: TextStyle(
                        color: family == selected
                            ? const Color(0xFFF27121)
                            : Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      family.description,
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
