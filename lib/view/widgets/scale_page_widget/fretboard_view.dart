import 'package:flutter/material.dart';

import '../../../models/fretboard.dart';
import '../../../models/scale.dart';
import '../../../models/scale_shape.dart';
import 'degree_palette.dart';
import 'fretboard_geometry.dart';

/// What is written inside a note dot.
enum FretLabel {
  /// 'A', 'Bb' — the note's own name.
  note,

  /// 'R', 'b3' — its interval from the root.
  degree,
}

/// The fretboard: a scrolling neck with the scale drawn on it.
///
/// The neck is painted rather than assembled from widgets. A full neck is
/// around ninety notes plus frets, inlays, strings and numbers, and every
/// change of root, mode, position or highlight redraws all of it — as widgets
/// that is a layout pass over a hundred-odd render objects for something that
/// is, in the end, one picture.
class FretboardView extends StatefulWidget {
  final Fretboard fretboard;
  final Scale scale;

  /// Every note of the scale on the neck.
  final List<FretNote> notes;

  /// The position being studied, or null for the whole neck.
  final ScaleShape? shape;

  /// Degrees the player has asked to see, 0-6. Notes of other degrees are
  /// still drawn, dimmed, so the shape keeps its outline.
  final Set<int> selectedDegrees;

  final FretLabel labelStyle;

  /// The note the player last tapped, called out with a ring.
  final FretNote? selectedNote;

  final ValueChanged<FretNote?> onNoteTap;

  const FretboardView({
    super.key,
    required this.fretboard,
    required this.scale,
    required this.notes,
    required this.shape,
    required this.selectedDegrees,
    required this.labelStyle,
    required this.selectedNote,
    required this.onNoteTap,
  });

  @override
  State<FretboardView> createState() => _FretboardViewState();
}

class _FretboardViewState extends State<FretboardView> {
  final ScrollController _scroll = ScrollController();

  /// Whether the neck has been positioned once. Until it has, moving it is a
  /// jump rather than a slide.
  bool _settled = false;

  @override
  void initState() {
    super.initState();

    // The opening position does not start at the nut — the first shape of C
    // major sits at the 8th fret — so without this the screen opens on a
    // stretch of empty neck with the selected shape off to the right.
    final shape = widget.shape;
    if (shape != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(shape));
    }
  }

  @override
  void didUpdateWidget(FretboardView oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Choosing a position that sits at the 10th fret is useless if the view
    // is still showing the 1st, so the neck follows the selection.
    //
    // Compared by where the shape sits rather than by its number: switching
    // from C major to A minor pentatonic leaves you on shape 1 both times,
    // but the first starts at the 8th fret and the second at the 5th, and
    // without this the neck would stay pointed at the old one.
    final shape = widget.shape;
    final previous = oldWidget.shape;
    final moved =
        shape != null &&
        (previous == null ||
            shape.number != previous.number ||
            shape.minFret != previous.minFret);

    if (moved) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollTo(shape));
    }
  }

  void _scrollTo(ScaleShape shape) {
    if (!_scroll.hasClients) return;

    final geometry = _geometryFor(_scroll.position.viewportDimension, 0);
    // A fret of lead-in, so the shape does not start flush against the edge.
    final target = geometry.fretLineX(shape.minFret) - geometry.fretWidth;

    final clamped = target.clamp(0.0, _scroll.position.maxScrollExtent);

    // The first positioning is a jump: animating it would show the player a
    // neck sliding away from them before they have touched anything.
    if (_settled) {
      _scroll.animateTo(
        clamped,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scroll.jumpTo(clamped);
      _settled = true;
    }
  }

  FretboardGeometry _geometryFor(double viewportWidth, double height) {
    return FretboardGeometry(
      fretCount: widget.fretboard.fretCount,
      stringCount: widget.fretboard.stringCount,
      boardHeight: (height - FretboardGeometry.fretNumberStrip).clamp(
        80.0,
        double.infinity,
      ),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = _geometryFor(
          constraints.maxWidth,
          constraints.maxHeight,
        );

        return SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _handleTap(geometry, details.localPosition),
            child: CustomPaint(
              size: Size(geometry.width, geometry.height),
              painter: _FretboardPainter(
                geometry: geometry,
                fretboard: widget.fretboard,
                scale: widget.scale,
                notes: widget.notes,
                shape: widget.shape,
                selectedDegrees: widget.selectedDegrees,
                labelStyle: widget.labelStyle,
                selectedNote: widget.selectedNote,
              ),
            ),
          ),
        );
      },
    );
  }

  void _handleTap(FretboardGeometry geometry, Offset position) {
    final hit = geometry.hitTest(position);
    if (hit == null) {
      widget.onNoteTap(null);
      return;
    }

    final midi = widget.fretboard.midiAt(hit.string, hit.fret);
    final degree = widget.scale.degreeOf(midi);

    // Tapping a fret that is not in the scale clears the readout rather than
    // reporting a note the scale cannot name.
    if (degree < 0) {
      widget.onNoteTap(null);
      return;
    }

    widget.onNoteTap(
      FretNote(
        string: hit.string,
        fret: hit.fret,
        midi: midi,
        degree: degree,
        name: widget.scale.noteAt(degree),
      ),
    );
  }
}

class _FretboardPainter extends CustomPainter {
  final FretboardGeometry geometry;
  final Fretboard fretboard;
  final Scale scale;
  final List<FretNote> notes;
  final ScaleShape? shape;
  final Set<int> selectedDegrees;
  final FretLabel labelStyle;
  final FretNote? selectedNote;

  _FretboardPainter({
    required this.geometry,
    required this.fretboard,
    required this.scale,
    required this.notes,
    required this.shape,
    required this.selectedDegrees,
    required this.labelStyle,
    required this.selectedNote,
  });

  /// Frets that carry a position marker on a normal neck.
  static const Set<int> _singleInlays = {3, 5, 7, 9, 15, 17, 21};
  static const Set<int> _doubleInlays = {12, 24};

  @override
  void paint(Canvas canvas, Size size) {
    _paintNeck(canvas);
    _paintShapeBand(canvas);
    _paintInlays(canvas);
    _paintFrets(canvas);
    _paintStrings(canvas);
    _paintOpenStrings(canvas);
    _paintNotes(canvas);
    _paintFretNumbers(canvas);
  }

  void _paintNeck(Canvas canvas) {
    final board = Rect.fromLTWH(0, 0, geometry.width, geometry.boardHeight);
    final rounded = RRect.fromRectAndCorners(
      board,
      topLeft: const Radius.circular(10),
      bottomLeft: const Radius.circular(10),
    );

    canvas.drawRRect(
      rounded,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A2522), Color(0xFF1B1816), Color(0xFF231F1C)],
          stops: [0.0, 0.5, 1.0],
        ).createShader(board),
    );

    // The open-string column is not part of the neck, so it is shaded back to
    // the screen's own background to read as being behind the nut.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, geometry.nutColumnWidth, geometry.boardHeight),
      Paint()..color = const Color(0xFF141414).withValues(alpha: 0.72),
    );
  }

  /// A band behind the selected position, so its place on the neck is obvious
  /// even before reading the fret numbers.
  void _paintShapeBand(Canvas canvas) {
    final shape = this.shape;
    if (shape == null) return;

    final left = shape.minFret == 0
        ? 0.0
        : geometry.fretLineX(shape.minFret - 1);
    final right = geometry.fretLineX(shape.maxFret);
    final band = Rect.fromLTRB(left, 0, right, geometry.boardHeight);

    canvas.drawRect(
      band,
      Paint()..color = Colors.white.withValues(alpha: 0.07),
    );
    canvas.drawRect(
      band,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFFF27121).withValues(alpha: 0.45),
    );
  }

  void _paintInlays(Canvas canvas) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.07);
    final middle = geometry.boardHeight / 2;
    final offset = geometry.stringSpacing * 1.4;
    final radius = geometry.stringSpacing * 0.26;

    for (var fret = 1; fret <= geometry.fretCount; fret++) {
      final x = geometry.noteX(fret);
      if (_singleInlays.contains(fret)) {
        canvas.drawCircle(Offset(x, middle), radius, paint);
      } else if (_doubleInlays.contains(fret)) {
        canvas.drawCircle(Offset(x, middle - offset), radius, paint);
        canvas.drawCircle(Offset(x, middle + offset), radius, paint);
      }
    }
  }

  void _paintFrets(Canvas canvas) {
    final wire = Paint()
      ..color = Colors.white.withValues(alpha: 0.20)
      ..strokeWidth = 2;

    for (var fret = 1; fret <= geometry.fretCount; fret++) {
      final x = geometry.fretLineX(fret);
      canvas.drawLine(Offset(x, 0), Offset(x, geometry.boardHeight), wire);
    }

    // The nut: brighter and thicker than a fret, and the reason fret 0 reads
    // as an open string rather than as another fret.
    canvas.drawRect(
      Rect.fromLTWH(geometry.nutX - 2.5, 0, 5, geometry.boardHeight),
      Paint()..color = const Color(0xFFD8CFC0),
    );
  }

  void _paintStrings(Canvas canvas) {
    for (var string = 0; string < geometry.stringCount; string++) {
      // The lowest string is the thickest, as on the instrument.
      final heaviness = 1 - string / (geometry.stringCount - 1);
      final y = geometry.stringY(string);

      canvas.drawLine(
        Offset(0, y),
        Offset(geometry.width, y),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.22 + heaviness * 0.16)
          ..strokeWidth = 1.0 + heaviness * 1.6,
      );
    }
  }

  /// Names the open strings the scale has no note for.
  ///
  /// In-scale open strings already show their name on a dot, but a neck where
  /// some strings are labelled and others blank is hard to orient on — and in
  /// an alternate tuning, knowing which string is which is most of the point.
  void _paintOpenStrings(Canvas canvas) {
    final labels = fretboard.openStringLabels(scale);

    for (var string = 0; string < geometry.stringCount; string++) {
      if (scale.contains(fretboard.openMidi[string])) continue;

      final painter = TextPainter(
        text: TextSpan(
          text: labels[string],
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.26),
            fontSize: geometry.noteRadius * 0.66,
            fontWeight: FontWeight.w600,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final center = Offset(geometry.noteX(0), geometry.stringY(string));
      painter.paint(
        canvas,
        center - Offset(painter.width / 2, painter.height / 2),
      );
    }
  }

  void _paintNotes(Canvas canvas) {
    final shape = this.shape;
    final radius = geometry.noteRadius;

    for (final note in notes) {
      final center = Offset(
        geometry.noteX(note.fret),
        geometry.stringY(note.string),
      );
      final inShape = shape == null || shape.contains(note.string, note.fret);

      if (!inShape) {
        // Kept, faintly, so the rest of the scale is still visible as context
        // around the position being learned.
        canvas.drawCircle(
          center,
          radius * 0.16,
          Paint()..color = Colors.white.withValues(alpha: 0.16),
        );
        continue;
      }

      final colour = DegreePalette.of(scale.intervalNumberAt(note.degree));
      final highlighted = selectedDegrees.contains(note.degree);

      if (highlighted) {
        canvas.drawCircle(
          center,
          radius * 1.25,
          Paint()..color = colour.withValues(alpha: 0.22),
        );
        canvas.drawCircle(center, radius, Paint()..color = colour);

        // The root gets a ring on top of its colour: in a position with
        // several intervals showing, it still has to be the thing the eye
        // lands on first.
        if (note.isRoot) {
          canvas.drawCircle(
            center,
            radius - 1,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = Colors.white.withValues(alpha: 0.9),
          );
        }

        _paintLabel(
          canvas,
          note,
          center,
          DegreePalette.onFilled,
          FontWeight.w800,
        );
      } else {
        canvas.drawCircle(
          center,
          radius * 0.82,
          Paint()..color = const Color(0xFF161312).withValues(alpha: 0.9),
        );
        canvas.drawCircle(
          center,
          radius * 0.82,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = DegreePalette.muted(scale.intervalNumberAt(note.degree)),
        );
        _paintLabel(
          canvas,
          note,
          center,
          Colors.white.withValues(alpha: 0.42),
          FontWeight.w600,
        );
      }

      final selected = selectedNote;
      if (selected != null &&
          selected.string == note.string &&
          selected.fret == note.fret) {
        canvas.drawCircle(
          center,
          radius + 4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white,
        );
      }
    }
  }

  void _paintLabel(
    Canvas canvas,
    FretNote note,
    Offset center,
    Color colour,
    FontWeight weight,
  ) {
    final text = labelStyle == FretLabel.note
        ? note.name.text
        : scale.labelAt(note.degree);

    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: colour,
          fontSize: geometry.noteRadius * 0.72,
          fontWeight: weight,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
  }

  void _paintFretNumbers(Canvas canvas) {
    final shape = this.shape;
    final y = geometry.boardHeight + 4;

    for (var fret = 0; fret <= geometry.fretCount; fret++) {
      final inShape =
          shape != null && fret >= shape.minFret && fret <= shape.maxFret;

      final painter = TextPainter(
        text: TextSpan(
          text: fret == 0 ? 'open' : '$fret',
          style: TextStyle(
            color: inShape
                ? Colors.white.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.35),
            fontSize: fret == 0 ? 9 : 11,
            fontWeight: inShape ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      painter.paint(
        canvas,
        Offset(geometry.noteX(fret) - painter.width / 2, y),
      );
    }
  }

  @override
  bool shouldRepaint(_FretboardPainter old) {
    return old.geometry.width != geometry.width ||
        old.geometry.boardHeight != geometry.boardHeight ||
        old.scale.name != scale.name ||
        old.notes != notes ||
        old.shape?.number != shape?.number ||
        old.selectedDegrees != selectedDegrees ||
        old.labelStyle != labelStyle ||
        old.selectedNote != selectedNote;
  }
}
