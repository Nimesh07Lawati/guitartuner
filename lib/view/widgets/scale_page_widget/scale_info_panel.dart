import 'package:flutter/material.dart';

import '../../../models/fretboard.dart';
import '../../../models/scale.dart';
import '../../../models/scale_shape.dart';
import 'degree_palette.dart';
import 'fretboard_view.dart';

/// The header above the neck: what scale is showing, what it is made of, and
/// what the last tapped note was.
///
/// The tapped-note readout is the panel's reason for existing. A dot on a
/// painted neck cannot caption itself, so without somewhere to report "9th
/// fret, 3rd string — B, the 6th" a tap would have nothing to say.
class ScaleInfoPanel extends StatelessWidget {
  final Scale scale;
  final ScaleShape? shape;
  final FretNote? selectedNote;
  final int stringCount;

  /// How many highlighted notes are in view, and which degrees those are.
  final int highlightCount;
  final Set<int> selectedDegrees;

  final FretLabel labelStyle;
  final ValueChanged<FretLabel> onLabelStyleChanged;

  const ScaleInfoPanel({
    super.key,
    required this.scale,
    required this.shape,
    required this.selectedNote,
    required this.stringCount,
    required this.highlightCount,
    required this.selectedDegrees,
    required this.labelStyle,
    required this.onLabelStyleChanged,
  });

  @override
  Widget build(BuildContext context) {
    final shape = this.shape;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      scale.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      scale.spelling,
                      style: const TextStyle(
                        color: Color(0xFFF27121),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              _LabelToggle(
                value: labelStyle,
                onChanged: onLabelStyleChanged,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (scale.mode.rotation != 0)
                _Tag(
                  text: 'Same notes as ${scale.parentMajor.root.text} major',
                ),
              if (shape != null) _Tag(text: '${shape.subtitle} · ${shape.fretRange}'),
              _Tag(
                text: '$highlightCount ${_highlightWord()} '
                    '${shape == null ? 'on the neck' : 'in this shape'}',
                accent: selectedDegrees.length == 1
                    ? DegreePalette.of(selectedDegrees.first)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _NoteReadout(
            note: selectedNote,
            scale: scale,
            stringCount: stringCount,
          ),
        ],
      ),
    );
  }

  String _highlightWord() {
    if (selectedDegrees.length != 1) return 'notes';
    final degree = selectedDegrees.first;
    if (degree == 0) return highlightCount == 1 ? 'root' : 'roots';
    return 'notes';
  }
}

/// One line describing the tapped note, or the prompt to tap one.
class _NoteReadout extends StatelessWidget {
  final FretNote? note;
  final Scale scale;
  final int stringCount;

  const _NoteReadout({
    required this.note,
    required this.scale,
    required this.stringCount,
  });

  @override
  Widget build(BuildContext context) {
    final note = this.note;

    if (note == null) {
      return Row(
        children: [
          Icon(
            Icons.touch_app_outlined,
            size: 15,
            color: Colors.white.withValues(alpha: 0.3),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Tap any note on the neck',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.35),
                fontSize: 12,
              ),
            ),
          ),
        ],
      );
    }

    final colour = DegreePalette.of(note.degree);
    final position = note.fret == 0
        ? 'open ${note.stringNumber(stringCount)}'
        : 'string ${note.stringNumber(stringCount)}, fret ${note.fret}';

    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
          child: Text(
            note.name.text,
            style: const TextStyle(
              color: DegreePalette.onFilled,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '${_degreeWord(note.degree)} of ${scale.name}  ·  $position',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
        ),
      ],
    );
  }

  String _degreeWord(int degree) {
    if (degree == 0) return 'Root';
    return '${scale.labelAt(degree)} degree';
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color? accent;

  const _Tag({required this.text, this.accent});

  @override
  Widget build(BuildContext context) {
    final colour = accent ?? Colors.white;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: colour.withValues(alpha: 0.75),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Switches the dots between note names and interval numbers.
class _LabelToggle extends StatelessWidget {
  final FretLabel value;
  final ValueChanged<FretLabel> onChanged;

  const _LabelToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          _option('Ab', FretLabel.note),
          _option('b3', FretLabel.degree),
        ],
      ),
    );
  }

  Widget _option(String label, FretLabel option) {
    final selected = value == option;

    return GestureDetector(
      onTap: () => onChanged(option),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFF27121).withValues(alpha: 0.9)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white54,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
