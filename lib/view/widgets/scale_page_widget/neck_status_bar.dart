import 'package:flutter/material.dart';

import '../../../models/fretboard.dart';
import '../../../models/scale.dart';
import '../../../models/scale_shape.dart';
import 'degree_palette.dart';

/// The one line under the neck.
///
/// This used to be a card above the fretboard carrying the scale name, its
/// spelling, a row of tags and the tapped-note readout. That was a lot of
/// screen for information that is either already on the neck or belongs in
/// the app bar, and it pushed the fretboard — the thing the screen is for —
/// into the bottom half of the phone.
///
/// What survived is what a painted neck genuinely cannot say about itself:
/// which note was just tapped, and otherwise where the position sits and how
/// much of it is lit.
class NeckStatusBar extends StatelessWidget {
  final Scale scale;
  final ScaleShape? shape;
  final FretNote? selectedNote;
  final int stringCount;

  /// How many highlighted notes are in view.
  final int highlightCount;

  final Set<int> selectedDegrees;

  const NeckStatusBar({
    super.key,
    required this.scale,
    required this.shape,
    required this.selectedNote,
    required this.stringCount,
    required this.highlightCount,
    required this.selectedDegrees,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: selectedNote == null ? _summary() : _noteReadout(),
      ),
    );
  }

  /// Where the position is and how much of it is showing, which is the
  /// question anyone scrolling the neck is asking.
  Widget _summary() {
    final shape = this.shape;
    final where = shape == null ? 'Whole neck' : shape.fretRange;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.swap_horiz,
          size: 13,
          color: Colors.white.withValues(alpha: 0.3),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '$where  ·  $highlightCount ${_highlightWord()} showing  ·  tap a note',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.38),
              fontSize: 11,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    );
  }

  String _highlightWord() {
    if (selectedDegrees.length != 1) return 'notes';
    if (selectedDegrees.first == 0) {
      return highlightCount == 1 ? 'root' : 'roots';
    }
    return 'notes';
  }

  Widget _noteReadout() {
    final note = selectedNote!;
    final colour = DegreePalette.of(scale.intervalNumberAt(note.degree));
    final position = note.fret == 0
        ? 'open ${note.stringNumber(stringCount)}'
        : 'string ${note.stringNumber(stringCount)}, fret ${note.fret}';

    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
          child: Text(
            note.name.text,
            style: const TextStyle(
              color: DegreePalette.onFilled,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            '${_degreeWord(note.degree)} of ${scale.name}  ·  $position',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      ],
    );
  }

  String _degreeWord(int degree) =>
      degree == 0 ? 'Root' : '${scale.labelAt(degree)} degree';
}
