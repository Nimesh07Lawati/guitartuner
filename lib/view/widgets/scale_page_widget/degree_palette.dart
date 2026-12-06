import 'package:flutter/material.dart';

/// One colour per interval.
///
/// The visualiser's whole purpose is letting someone highlight several
/// intervals at once — root, third and fifth is the common case — so the
/// intervals cannot share a single accent colour the way the rest of the app
/// does. These run warm to cool by interval number, which gives seven that
/// stay distinguishable on a dark neck and reads as a sequence rather than
/// seven arbitrary choices.
///
/// Keyed on the interval *number* rather than the scale degree so a third is
/// the same yellow in every scale. A minor pentatonic's third is its second
/// note and a major scale's is its third, and switching between them should
/// not recolour the neck.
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

  /// [intervalNumber] is 1-7, as [Scale.intervalNumberAt] reports it.
  static Color of(int intervalNumber) => _colors[(intervalNumber - 1) % 7];

  /// Text drawn on top of a filled dot. The palette is bright enough that
  /// every dot wants dark text, which also keeps the labels legible at the
  /// 11pt they end up at on a phone.
  static const Color onFilled = Color(0xFF12100F);

  /// An interval that is in the scale but not currently highlighted.
  static Color muted(int intervalNumber) =>
      of(intervalNumber).withValues(alpha: 0.28);
}
