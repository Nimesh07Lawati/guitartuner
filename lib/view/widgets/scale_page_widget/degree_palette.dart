import 'package:flutter/material.dart';

/// One colour per scale degree.
///
/// The visualiser's whole purpose is letting someone highlight several
/// intervals at once — root, third and fifth is the common case — so the
/// degrees cannot share a single accent colour the way the rest of the app
/// does. These run warm to cool in degree order, which gives seven that stay
/// distinguishable on a dark neck and reads as a sequence rather than seven
/// arbitrary choices.
class DegreePalette {
  const DegreePalette._();

  static const List<Color> _colors = [
    Color(0xFFFF3366), // root
    Color(0xFFFF8C42), // 2nd
    Color(0xFFFFD23F), // 3rd
    Color(0xFF3DDC97), // 4th
    Color(0xFF2EC4F3), // 5th
    Color(0xFF8A7CFF), // 6th
    Color(0xFFE86BFF), // 7th
  ];

  static Color of(int degree) => _colors[degree % 7];

  /// Text drawn on top of a filled dot. The palette is bright enough that
  /// every dot wants dark text, which also keeps the labels legible at the
  /// 11pt they end up at on a phone.
  static const Color onFilled = Color(0xFF12100F);

  /// A degree that is in the scale but not currently highlighted.
  static Color muted(int degree) => of(degree).withValues(alpha: 0.28);
}
