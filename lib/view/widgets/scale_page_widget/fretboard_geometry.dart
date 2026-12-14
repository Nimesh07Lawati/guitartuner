import 'dart:ui';

/// Where every fret and string sits inside the painted neck.
///
/// Shared by the painter and the tap handling rather than living inside
/// [FretboardPainter], because a tap has to be resolved back to a string and
/// fret with exactly the arithmetic that drew them. Two copies of this maths
/// would drift and leave taps landing on the note next door.
class FretboardGeometry {
  /// Highest fret drawn; fret 0 (the open string) is drawn in its own column
  /// to the left of the nut.
  final int fretCount;

  final int stringCount;

  /// Width of the open-string column, left of the nut.
  ///
  /// Null means "stay in proportion with [fretWidth]", which is what every
  /// caller wants now that the neck is zoomable — a nut column pinned at 40
  /// while the frets shrank to 23 would swallow a quarter of the screen.
  final double? _nutColumnWidth;

  final double fretWidth;

  /// Height of the neck itself, excluding the fret-number strip below it.
  final double boardHeight;

  /// Gap between the outer strings and the edge of the neck.
  final double stringInset;

  const FretboardGeometry({
    required this.fretCount,
    required this.stringCount,
    required this.boardHeight,
    double? nutColumnWidth,
    this.fretWidth = defaultFretWidth,
    this.stringInset = 18,
  }) : _nutColumnWidth = nutColumnWidth;

  /// Strip under the neck holding the fret numbers.
  static const double fretNumberStrip = 22;

  /// A comfortable fret at arm's length, and the width the neck was drawn at
  /// before it could be zoomed.
  static const double defaultFretWidth = 56;

  /// The open-string column in proportion to a fret: five sevenths of one.
  ///
  /// Written as a multiply-then-divide rather than a decimal constant so
  /// that [defaultFretWidth] yields exactly the 40 this was hard-coded to
  /// before the neck could be zoomed.
  double get nutColumnWidth => _nutColumnWidth ?? fretWidth * 5 / 7;

  /// The fret width at which a whole neck of [fretCount] frets — open-string
  /// column included — exactly fills [available].
  ///
  /// This is what makes the neck fit a phone without scrolling: the painted
  /// width is `nutColumnWidth + fretCount * fretWidth`, and with the nut
  /// column in proportion that is `fretWidth * (fretCount + 5/7)`, so
  /// filling a given width is one division.
  static double fretWidthToFill(double available, int fretCount) {
    if (fretCount <= 0 || available <= 0) return defaultFretWidth;
    return available * 7 / (fretCount * 7 + 5);
  }

  /// Smallest dot that can be written inside.
  ///
  /// A label is drawn at about 0.7 of the radius, so below this it is under
  /// 8 logical pixels and 'Bb' stops being a word and becomes a smudge.
  /// Whole-neck view sits below it deliberately: at that size the colours
  /// carry the shape, and a tap still names any note.
  static const double minRadiusForLabel = 11;

  /// Whether a note dot is big enough to write in.
  bool get hasRoomForLabels => noteRadius >= minRadiusForLabel;

  double get width => nutColumnWidth + fretCount * fretWidth;

  double get height => boardHeight + fretNumberStrip;

  double get nutX => nutColumnWidth;

  double get _playableHeight => boardHeight - 2 * stringInset;

  double get stringSpacing =>
      stringCount > 1 ? _playableHeight / (stringCount - 1) : 0;

  /// The fret wire at the top end of [fret]. Fret 0's "wire" is the nut.
  double fretLineX(int fret) => nutColumnWidth + fret * fretWidth;

  /// Where a note on [fret] is drawn: centred in the open-string column for
  /// fret 0, and otherwise between the two wires that bound the fret.
  double noteX(int fret) {
    if (fret == 0) return nutColumnWidth / 2;
    return nutColumnWidth + (fret - 0.5) * fretWidth;
  }

  /// String 0 is the lowest-pitched and is drawn at the bottom, the way a
  /// neck looks when the guitar is in your hands.
  double stringY(int string) =>
      boardHeight - stringInset - string * stringSpacing;

  /// Radius of a note dot: whichever of the two axes runs out first.
  double get noteRadius {
    final byFret = fretWidth * 0.40;
    final byString = stringSpacing * 0.46;
    return byFret < byString ? byFret : byString;
  }

  /// The string and fret under [position], or null if the tap missed the neck
  /// entirely.
  ///
  /// A tap anywhere on the neck resolves to the nearest string rather than
  /// only to the band right over one. A note dot is around 12 logical pixels
  /// across and the strings are under 30 apart, so requiring a tap to land
  /// near a string would leave dead strips between them — and a tap that does
  /// nothing reads as the screen being broken, where a tap that picks the
  /// neighbouring note is immediately visible and immediately corrected.
  ({int string, int fret})? hitTest(Offset position) {
    if (position.dy < 0 || position.dy > boardHeight) return null;
    if (position.dx < 0 || position.dx > width) return null;
    if (stringSpacing <= 0) return null;

    final fret = position.dx < nutColumnWidth
        ? 0
        : ((position.dx - nutColumnWidth) / fretWidth).floor() + 1;
    if (fret > fretCount) return null;

    final fromBottom = (boardHeight - stringInset) - position.dy;
    final string = (fromBottom / stringSpacing).round().clamp(
      0,
      stringCount - 1,
    );

    return (string: string, fret: fret);
  }
}
