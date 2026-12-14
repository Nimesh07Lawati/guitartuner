
import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/view/widgets/scale_page_widget/fretboard_geometry.dart';

void main() {
  // A six-string neck of 17 frets, sized as it is on a phone.
  const geometry = FretboardGeometry(
    fretCount: 17,
    stringCount: 6,
    boardHeight: 180,
  );

  group('layout', () {
    test('the open-string column sits left of the nut', () {
      expect(geometry.noteX(0), lessThan(geometry.nutX));
      expect(geometry.fretLineX(0), geometry.nutX);
    });

    test('a fretted note is drawn between the wires that bound it', () {
      for (var fret = 1; fret <= 17; fret++) {
        expect(geometry.noteX(fret), greaterThan(geometry.fretLineX(fret - 1)));
        expect(geometry.noteX(fret), lessThan(geometry.fretLineX(fret)));
      }
    });

    test('the lowest string is drawn at the bottom', () {
      expect(geometry.stringY(0), greaterThan(geometry.stringY(5)));
      expect(geometry.stringY(0), lessThanOrEqualTo(geometry.boardHeight));
      expect(geometry.stringY(5), greaterThanOrEqualTo(0));
    });

    test('strings are evenly spaced', () {
      for (var string = 1; string < 6; string++) {
        expect(
          geometry.stringY(string - 1) - geometry.stringY(string),
          closeTo(geometry.stringSpacing, 0.001),
        );
      }
    });

    test('a note dot never overlaps the one next to it', () {
      expect(geometry.noteRadius * 2, lessThanOrEqualTo(geometry.fretWidth));
      expect(geometry.noteRadius * 2, lessThanOrEqualTo(geometry.stringSpacing));
    });
  });

  group('hit testing', () {
    test('a tap on a drawn note resolves to that note', () {
      // The arithmetic a tap has to undo is the arithmetic that drew the dot,
      // so every position on the neck is checked against its own centre.
      for (var string = 0; string < 6; string++) {
        for (var fret = 0; fret <= 17; fret++) {
          final hit = geometry.hitTest(
            Offset(geometry.noteX(fret), geometry.stringY(string)),
          );

          expect(hit, isNotNull, reason: 's$string f$fret was not hit');
          expect(hit!.string, string, reason: 's$string f$fret');
          expect(hit.fret, fret, reason: 's$string f$fret');
        }
      }
    });

    test('a tap just inside a fret wire belongs to the fret above it', () {
      final hit = geometry.hitTest(
        Offset(geometry.fretLineX(5) - 1, geometry.stringY(2)),
      );
      expect(hit?.fret, 5);

      final next = geometry.hitTest(
        Offset(geometry.fretLineX(5) + 1, geometry.stringY(2)),
      );
      expect(next?.fret, 6);
    });

    test('a tap between two strings takes the nearer one', () {
      final x = geometry.noteX(5);

      final low = geometry.hitTest(
        Offset(x, geometry.stringY(2) - geometry.stringSpacing * 0.4),
      );
      expect(low?.string, 2);

      final high = geometry.hitTest(
        Offset(x, geometry.stringY(2) - geometry.stringSpacing * 0.6),
      );
      expect(high?.string, 3);
    });

    test('every point on the neck resolves to some note', () {
      // No dead strips: the inset above the top string and below the bottom
      // one still belong to those strings.
      for (var y = 0.0; y <= geometry.boardHeight; y += 4) {
        final hit = geometry.hitTest(Offset(geometry.noteX(7), y));
        expect(hit, isNotNull, reason: 'y=$y fell through the neck');
        expect(hit!.string, inInclusiveRange(0, 5));
      }
    });

    test('taps off the neck resolve to nothing', () {
      expect(geometry.hitTest(const Offset(-5, 90)), isNull);
      expect(geometry.hitTest(Offset(geometry.width + 5, 90)), isNull);
      expect(geometry.hitTest(Offset(geometry.noteX(3), -5)), isNull);
      expect(
        geometry.hitTest(Offset(geometry.noteX(3), geometry.boardHeight + 5)),
        isNull,
      );
    });
  });

  group('fitting the neck to the screen', () {
    test('the painted neck ends up exactly as wide as the space given', () {
      for (final available in [280.0, 360.0, 412.0, 820.0]) {
        for (final frets in [12, 15, 17, 22]) {
          final fitted = FretboardGeometry(
            fretCount: frets,
            stringCount: 6,
            boardHeight: 180,
            fretWidth: FretboardGeometry.fretWidthToFill(available, frets),
          );

          expect(
            fitted.width,
            closeTo(available, 0.001),
            reason: 'a $frets-fret neck in ${available}px',
          );
        }
      }
    });

    test('the open-string column stays in proportion with the frets', () {
      const fitted = FretboardGeometry(
        fretCount: 15,
        stringCount: 6,
        boardHeight: 180,
        fretWidth: 21,
      );

      expect(fitted.nutColumnWidth, closeTo(15, 0.001));
    });

    test('the default width still gives the 40px column it always did', () {
      const defaulted = FretboardGeometry(
        fretCount: 15,
        stringCount: 6,
        boardHeight: 180,
      );

      expect(defaulted.fretWidth, 56);
      expect(defaulted.nutColumnWidth, 40);
    });

    test('an explicit column width still wins', () {
      const pinned = FretboardGeometry(
        fretCount: 15,
        stringCount: 6,
        boardHeight: 180,
        fretWidth: 21,
        nutColumnWidth: 33,
      );

      expect(pinned.nutColumnWidth, 33);
    });

    test('a degenerate size falls back rather than dividing by zero', () {
      expect(FretboardGeometry.fretWidthToFill(0, 15), greaterThan(0));
      expect(FretboardGeometry.fretWidthToFill(360, 0), greaterThan(0));
      expect(FretboardGeometry.fretWidthToFill(-10, 15), greaterThan(0));
    });

    test('zooming scales the neck by the factor asked for', () {
      const available = 360.0;
      final fitWidth = FretboardGeometry.fretWidthToFill(available, 15);

      final zoomed = FretboardGeometry(
        fretCount: 15,
        stringCount: 6,
        boardHeight: 180,
        fretWidth: fitWidth * 2.5,
      );

      // What makes the view's offset arithmetic work: at zoom z the painted
      // neck is exactly z times the viewport, so the slack to pan through is
      // viewport * (z - 1).
      expect(zoomed.width, closeTo(available * 2.5, 0.001));
    });
  });

  group('labels', () {
    test('a dot is only written in once it is big enough to read', () {
      // Fitted on a phone: fifteen frets across 360px.
      final fitted = FretboardGeometry(
        fretCount: 15,
        stringCount: 6,
        boardHeight: 180,
        fretWidth: FretboardGeometry.fretWidthToFill(360, 15),
      );

      expect(fitted.noteRadius, lessThan(FretboardGeometry.minRadiusForLabel));
      expect(
        fitted.hasRoomForLabels,
        isFalse,
        reason: 'at whole-neck size the colours carry the shape; a name '
            'would be an unreadable smudge',
      );
    });

    test('zoomed in, the names come back', () {
      final zoomed = FretboardGeometry(
        fretCount: 15,
        stringCount: 6,
        boardHeight: 180,
        fretWidth: FretboardGeometry.fretWidthToFill(360, 15) * 2,
      );

      expect(zoomed.hasRoomForLabels, isTrue);
    });

    test('the neck as it was drawn before zooming still carries labels', () {
      const defaulted = FretboardGeometry(
        fretCount: 15,
        stringCount: 6,
        boardHeight: 180,
      );

      expect(defaulted.hasRoomForLabels, isTrue);
    });
  });

  group('hit testing a fitted neck', () {
    // The squeezed geometry is the one a tap actually has to resolve against
    // now, so the arithmetic is checked at that size rather than only at the
    // comfortable one.
    final fitted = FretboardGeometry(
      fretCount: 15,
      stringCount: 6,
      boardHeight: 180,
      fretWidth: FretboardGeometry.fretWidthToFill(360, 15),
    );

    test('every fret resolves to itself', () {
      for (var fret = 0; fret <= 15; fret++) {
        final hit = fitted.hitTest(
          Offset(fitted.noteX(fret), fitted.stringY(3)),
        );

        expect(hit?.fret, fret, reason: 'fret $fret');
        expect(hit?.string, 3);
      }
    });

    test('every string resolves to itself', () {
      for (var string = 0; string < 6; string++) {
        final hit = fitted.hitTest(
          Offset(fitted.noteX(7), fitted.stringY(string)),
        );

        expect(hit?.string, string, reason: 'string $string');
      }
    });

    test('a tap past the last fret still misses', () {
      expect(fitted.hitTest(Offset(fitted.width + 1, 90)), isNull);
    });
  });
}
