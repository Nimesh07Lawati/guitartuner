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

  /// Identifies the painted neck itself.
  ///
  /// The zoom controls sit over the neck and bring their own painted layers,
  /// so "the CustomPaint inside the fretboard" is no longer a single thing.
  /// A test that wants the neck's size or position has to be able to say so
  /// unambiguously.
  static const Key neckKey = Key('fretboard-neck');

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

class _FretboardViewState extends State<FretboardView>
    with SingleTickerProviderStateMixin {
  /// Whole neck in the viewport. There is nothing to slide at this zoom,
  /// which is the point of it being the opening state.
  static const double minZoom = 1.0;

  /// Four frets where fifteen were. Past this the dots are larger than the
  /// gaps and the neck stops reading as a neck.
  static const double maxZoom = 4.0;

  /// What one press of the zoom buttons is worth. Roughly two frets at a
  /// time from the fitted view, which is a step you can follow by eye.
  static const double _zoomStep = 1.6;

  /// 1.0 is the whole neck; 2.0 shows half of it at twice the size.
  double _zoom = minZoom;

  /// How far the neck is slid to the left, in painted pixels. Always zero
  /// at [minZoom], because then there is no neck off screen to slide to.
  double _offsetX = 0;

  Size _viewport = Size.zero;

  /// Animates [_offsetX] when the neck is moved for the player rather than
  /// by them — picking a position that sits elsewhere should glide, not jump.
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  Animation<double>? _slideTween;

  // Where the pinch began, so the neck can be zoomed about the fingers
  // rather than about the middle of the screen.
  double _zoomAtGestureStart = minZoom;
  double _anchorInNeckUnits = 0;

  @override
  void initState() {
    super.initState();
    _slide.addListener(_followSlide);
  }

  void _followSlide() {
    final tween = _slideTween;
    if (tween == null) return;
    setState(() => _offsetX = tween.value);
  }

  @override
  void didUpdateWidget(FretboardView oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Choosing a position that sits at the 10th fret is useless if the view
    // is showing the 1st — but only when zoomed in far enough that the 10th
    // is off screen. At the fitted zoom the whole neck is already in front
    // of the player and moving it would be motion for its own sake.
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusOn(shape);
      });
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  FretboardGeometry _geometryFor(Size viewport, double zoom) {
    return FretboardGeometry(
      fretCount: widget.fretboard.fretCount,
      stringCount: widget.fretboard.stringCount,
      boardHeight: (viewport.height - FretboardGeometry.fretNumberStrip).clamp(
        80.0,
        double.infinity,
      ),
      // The whole point: at zoom 1 the painted neck is exactly as wide as
      // the space it has, so it fits without scrolling.
      fretWidth:
          FretboardGeometry.fretWidthToFill(
            viewport.width,
            widget.fretboard.fretCount,
          ) *
          zoom,
    );
  }

  /// How far the neck can be slid before its last fret reaches the edge.
  double _maxOffset(double zoom) {
    final painted = _geometryFor(_viewport, zoom).width;
    final slack = painted - _viewport.width;
    return slack > 0 ? slack : 0;
  }

  void _applyView(double zoom, double offset) {
    final next = zoom.clamp(minZoom, maxZoom);
    setState(() {
      _zoom = next;
      _offsetX = offset.clamp(0.0, _maxOffset(next));
    });
  }

  void _onScaleStart(ScaleStartDetails details) {
    _slide.stop();
    _zoomAtGestureStart = _zoom;

    // The point of the neck under the fingers, expressed independently of
    // the current zoom, so it can be kept under them as the zoom changes.
    _anchorInNeckUnits = (_offsetX + details.localFocalPoint.dx) / _zoom;
  }

  /// Handles the pinch and the one-finger drag together.
  ///
  /// Both arrive through the same recogniser, which is why there is no
  /// scroll view here any more: a horizontal scroll view and a pinch
  /// recogniser fight over the same pointers, and the loser is whichever the
  /// gesture arena happens to resolve against.
  void _onScaleUpdate(ScaleUpdateDetails details) {
    final zoom = (_zoomAtGestureStart * details.scale).clamp(minZoom, maxZoom);
    _applyView(zoom, _anchorInNeckUnits * zoom - details.localFocalPoint.dx);
  }

  void _zoomBy(double factor) {
    // Zoomed about the middle of the view, since a button press has no focal
    // point of its own.
    final centre = _viewport.width / 2;
    final anchor = (_offsetX + centre) / _zoom;
    final zoom = (_zoom * factor).clamp(minZoom, maxZoom);
    _applyView(zoom, anchor * zoom - centre);
  }

  void _fitWholeNeck() => _applyView(minZoom, 0);

  void _focusOn(ScaleShape shape) {
    final ceiling = _maxOffset(_zoom);
    if (ceiling <= 0) return;

    final geometry = _geometryFor(_viewport, _zoom);
    final middle =
        (geometry.noteX(shape.minFret) + geometry.noteX(shape.maxFret)) / 2;
    final target = (middle - _viewport.width / 2).clamp(0.0, ceiling);

    if ((target - _offsetX).abs() < 1) return;

    _slideTween = Tween<double>(begin: _offsetX, end: target).animate(
      CurvedAnimation(parent: _slide, curve: Curves.easeOutCubic),
    );
    _slide
      ..value = 0
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);

        if (viewport != _viewport) {
          _viewport = viewport;
          // Re-clamped on a rotation or a resize, or the neck can be left
          // slid further than there is now neck to slide.
          _offsetX = _offsetX.clamp(0.0, _maxOffset(_zoom));
        }

        final geometry = _geometryFor(viewport, _zoom);

        return ClipRect(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            // Taps arrive in viewport coordinates; the neck's own coordinates
            // are those plus however far it has been slid.
            onTapUp: (details) => _handleTap(
              geometry,
              details.localPosition.translate(_offsetX, 0),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: -_offsetX,
                  top: 0,
                  width: geometry.width,
                  height: geometry.height,
                  child: CustomPaint(
                    key: FretboardView.neckKey,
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
                Positioned(
                  right: 4,
                  top: 2,
                  child: _ZoomControls(
                    zoom: _zoom,
                    canZoomIn: _zoom < maxZoom,
                    onZoomIn: () => _zoomBy(_zoomStep),
                    onZoomOut: () => _zoomBy(1 / _zoomStep),
                    onFit: _fitWholeNeck,
                  ),
                ),
              ],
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

/// Zoom buttons over the corner of the neck.
///
/// Pinch does the same job, but nothing on screen advertises that it can be
/// pinched — and the whole-neck view is small enough that wanting a closer
/// look is the common case, not the rare one. Sits at the top right, over
/// the high strings at the far end of the neck, which is the emptiest corner
/// of a scale diagram.
class _ZoomControls extends StatelessWidget {
  const _ZoomControls({
    required this.zoom,
    required this.canZoomIn,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFit,
  });

  final double zoom;
  final bool canZoomIn;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onFit;

  @override
  Widget build(BuildContext context) {
    final isFitted = zoom <= _FretboardViewState.minZoom;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        // Translucent rather than solid, so the frets it covers are still
        // readable underneath it.
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Collapsing back to the whole neck is one press, not a pinch
          // carefully unwound.
          if (!isFitted)
            _Button(
              icon: Icons.fit_screen_outlined,
              tooltip: 'Fit the whole neck',
              onPressed: onFit,
            ),
          _Button(
            icon: Icons.remove,
            tooltip: 'Zoom out',
            onPressed: isFitted ? null : onZoomOut,
          ),
          SizedBox(
            width: 30,
            child: Text(
              // One decimal place, so a press of the button visibly does
              // something even at the shallow end.
              '${zoom.toStringAsFixed(1)}×',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _Button(
            icon: Icons.add,
            tooltip: 'Zoom in',
            onPressed: canZoomIn ? onZoomIn : null,
          ),
        ],
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: Icon(icon),
      tooltip: tooltip,
      iconSize: 16,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 30, minHeight: 28),
      color: const Color(0xFFF27121),
      disabledColor: Colors.white.withValues(alpha: 0.25),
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
    if (!geometry.hasRoomForLabels) return;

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
    // Nothing is written inside a dot too small to hold it. At the
    // whole-neck zoom the degree colours carry the shape — which is what
    // that view is for — and a tap still names any note in the status bar,
    // so no information is actually out of reach.
    if (!geometry.hasRoomForLabels) return;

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
