import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/note_name.dart';
import 'package:guitartuner/models/scale_family.dart';
import 'package:guitartuner/models/tuning_mode.dart';
import 'package:guitartuner/view/screens/scale_screen/scale_visualizer_controller.dart';
import 'package:guitartuner/view/screens/scale_screen/scale_visualizer_view.dart';
import 'package:guitartuner/view/widgets/scale_page_widget/fretboard_geometry.dart';
import 'package:guitartuner/view/widgets/scale_page_widget/fretboard_view.dart';
import 'package:guitartuner/view/widgets/scale_page_widget/scale_picker.dart';

/// A phone, so the layout under test is one that has to fit.
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

Future<void> openScreen(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: ScaleVisualizerScreen()));
  await tester.pumpAndSettle();
}

/// Switches the control panel to one of its three tabs.
Future<void> openTab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

/// Picks a scale by name from the dropdown.
///
/// The name is taken last rather than first because a closed
/// [DropdownButton] keeps a copy of every entry's label in the tree — only
/// one is painted, but all of them are findable, and the one in the open
/// menu is the one a finger would reach.
Future<void> pickScale(WidgetTester tester, String name) async {
  await tester.tap(find.byType(ScalePicker));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

/// The painted neck itself, by key: the zoom controls sit over it and paint
/// layers of their own, so "the CustomPaint in the fretboard" is ambiguous.
final Finder neckCanvas = find.byKey(FretboardView.neckKey);

/// One press of the neck's zoom-in button.
Future<void> zoomIn(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Zoom in'));
  await tester.pumpAndSettle();
}

Future<void> tapLabel(WidgetTester tester, String label) async {
  final finder = find.text(label).first;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('controller', () {
    test('opens on C major, first position, roots highlighted', () {
      final controller = ScaleVisualizerController();

      expect(controller.scale.name, 'C Ionian');
      expect(controller.family, ScaleFamily.major);
      expect(controller.shapeIndex, 0);
      expect(controller.selectedDegrees, {0});
      expect(controller.shapes.length, 7);
      expect(controller.notes, isNotEmpty);

      controller.dispose();
    });

    test('changing root or mode rebuilds the neck', () {
      final controller = ScaleVisualizerController();
      final before = controller.notes;

      controller.selectRoot(const NoteName(4, 0)); // G
      expect(controller.scale.name, 'G Ionian');
      expect(controller.notes, isNot(same(before)));

      controller.selectMode(ScaleMode(ScaleFamily.major, 4));
      expect(controller.scale.name, 'G Mixolydian');
      expect(controller.scale.spelling, 'G A B C D E F');

      controller.dispose();
    });

    test('the accidental switch keeps the key, only its spelling', () {
      final controller = ScaleVisualizerController();
      controller.selectRoot(NoteName.flatRoots[3]); // Eb

      expect(controller.scale.name, 'Eb Ionian');
      controller.toggleAccidental();

      expect(controller.preferSharps, isTrue);
      expect(controller.root.pitchClass, 3, reason: 'same pitch');
      expect(controller.scale.name, 'D# Ionian', reason: 'new spelling');

      controller.dispose();
    });

    test('highlighting is a multi-select with useful presets', () {
      final controller = ScaleVisualizerController();

      controller.toggleDegree(2);
      controller.toggleDegree(4);
      expect(controller.selectedDegrees, {0, 2, 4});

      controller.toggleDegree(2);
      expect(controller.selectedDegrees, {0, 4});

      controller.showTriad();
      expect(controller.selectedDegrees, {0, 2, 4});

      controller.showSeventh();
      expect(controller.selectedDegrees, {0, 2, 4, 6});

      controller.showAllDegrees();
      expect(controller.selectedDegrees.length, 7);

      controller.dispose();
    });

    test('the last highlighted degree cannot be switched off', () {
      // Clearing the highlight would blank the shape, which is never what
      // someone tapping the only lit chip wants.
      final controller = ScaleVisualizerController();

      controller.showRootsOnly();
      controller.toggleDegree(0);
      expect(controller.selectedDegrees, {0});

      controller.selectDegrees({});
      expect(controller.selectedDegrees, {0});

      controller.dispose();
    });

    test('the whole-neck view has no shape', () {
      final controller = ScaleVisualizerController();

      controller.selectShape(null);
      expect(controller.shape, isNull);
      expect(controller.showingWholeNeck, isTrue);

      controller.selectShape(3);
      expect(controller.shape?.number, 4);

      controller.dispose();
    });

    test('the count reports the notes actually in view', () {
      final controller = ScaleVisualizerController();
      controller.showRootsOnly();
      controller.selectShape(0);

      final inShape = controller.countOfSelected();
      expect(inShape, controller.shape!.roots.length);

      controller.selectShape(null);
      expect(
        controller.countOfSelected(),
        greaterThan(inShape),
        reason: 'the whole neck holds more roots than one position',
      );

      controller.dispose();
    });

    test('changing the scale drops a note tapped in the old one', () {
      final controller = ScaleVisualizerController();
      controller.selectNote(controller.shape!.notes.first);
      expect(controller.selectedNote, isNotNull);

      controller.selectMode(ScaleMode(ScaleFamily.major, 2));
      expect(controller.selectedNote, isNull);

      controller.dispose();
    });

    test('an altered tuning gets its own positions', () {
      final controller = ScaleVisualizerController();
      controller.selectTuning(TuningMode.dropC);

      expect(controller.fretboard.openMidi.first, 36);
      expect(controller.shapes.length, 7);

      controller.dispose();
    });
  });

  group('switching scale', () {
    test('a new scale lands on its parent mode and its own positions', () {
      final controller = ScaleVisualizerController();
      controller.selectMode(ScaleFamily.pentatonic.parentMode);

      expect(controller.scale.name, 'C Major Pentatonic');
      expect(controller.scale.spelling, 'C D E G A');
      expect(controller.shapes.length, 5, reason: 'five boxes, not seven');
      expect(controller.shapes.first.notes.length, 12,
          reason: 'two notes a string');

      controller.dispose();
    });

    test('the highlight carries across by interval, not by position', () {
      // Degrees 0, 2 and 4 are the triad of a seven-note scale but the root,
      // third and sixth of a five-note one. What the player asked to see was
      // the triad, so the triad is what they keep.
      final controller = ScaleVisualizerController();
      controller.showTriad();
      expect(controller.selectedDegrees, {0, 2, 4});

      controller.selectMode(ScaleFamily.pentatonic.parentMode);
      controller.selectMode(ScaleMode(ScaleFamily.pentatonic, 4));

      expect(controller.scale.name, 'C Minor Pentatonic');
      expect(
        controller.selectedDegrees.map(controller.scale.labelAt).toList(),
        ['R', 'b3', '5'],
      );

      controller.dispose();
    });

    test('a highlight the new scale has no note for falls back to the root',
        () {
      final controller = ScaleVisualizerController();
      // The 7th of C major; the major pentatonic has no seventh at all.
      controller.selectDegrees({6});

      controller.selectMode(ScaleFamily.pentatonic.parentMode);
      expect(controller.selectedDegrees, {0});

      controller.dispose();
    });

    test('a position beyond the new scale clamps instead of vanishing', () {
      final controller = ScaleVisualizerController();
      controller.selectShape(6); // the seventh shape

      controller.selectMode(ScaleFamily.pentatonic.parentMode);
      expect(controller.shapeIndex, 4, reason: 'clamped to the last box');
      expect(controller.shape, isNotNull);

      controller.dispose();
    });
  });

  group('screen', () {
    testWidgets('renders the neck above a tabbed control panel',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      expect(find.byType(FretboardView), findsOneWidget);
      // The scale's identity is the app bar now.
      expect(find.text('C Ionian'), findsWidgets);
      expect(find.text('C D E F G A B'), findsOneWidget);

      // The neck starts within the app bar's reach rather than below a card.
      expect(tester.getTopLeft(find.byType(FretboardView)).dy, lessThan(120));

      // One tab's controls at a time, and the others still say what they
      // are set to.
      expect(find.text('SCALE'), findsOneWidget);
      expect(find.text('Triad 1·3·5'), findsNothing);
      expect(find.text('Roots'), findsOneWidget, reason: 'the Highlight tab');

      await openTab(tester, 'Highlight');
      expect(find.text('Triad 1·3·5'), findsOneWidget);
      expect(find.text('SCALE'), findsNothing);

      // Switching tabs leaves the neck where it was.
      expect(tester.getTopLeft(find.byType(FretboardView)).dy, lessThan(120));
    });

    testWidgets('picking a mode updates the title and the parent note',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      await tapLabel(tester, 'Dorian');
      expect(find.text('C Dorian'), findsWidgets);
      expect(find.text('C D Eb F G A Bb'), findsOneWidget);
      expect(
        find.textContaining('Same notes as Bb major'),
        findsOneWidget,
      );
    });

    testWidgets('the picker switches to the pentatonic and its boxes',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      await pickScale(tester, 'Major pentatonic');

      expect(find.text('C Major Pentatonic'), findsWidgets);
      expect(find.text('C D E G A'), findsOneWidget);
      expect(find.text('Minor Pentatonic'), findsOneWidget, reason: 'box 5');

      // The heading has to follow the scale: a pentatonic box is two notes
      // a string, not three.
      await openTab(tester, 'Position');
      expect(find.text('POSITION · 2 PER STRING'), findsOneWidget);

      // Five interval chips, and no seventh-chord preset to offer because
      // the scale has no seventh.
      await openTab(tester, 'Highlight');
      expect(find.text('7th chord'), findsNothing);
    });

    testWidgets('the minor scales are reachable by the names they go by',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      await pickScale(tester, 'Natural minor');
      expect(find.text('C Aeolian'), findsWidgets);
      expect(find.text('C D Eb F G Ab Bb'), findsOneWidget);
      // Picked by name, but still shown as what it is — the sixth mode of
      // the major scale.
      expect(find.text('MODES OF MAJOR'), findsOneWidget);

      await pickScale(tester, 'Harmonic minor');
      expect(find.text('C Harmonic Minor'), findsWidgets);
      expect(find.text('C D Eb F G Ab B'), findsOneWidget);
      expect(find.text('MODES OF HARMONIC MINOR'), findsOneWidget);

      await pickScale(tester, 'Melodic minor');
      expect(find.text('C Melodic Minor'), findsWidgets);
      expect(find.text('C D Eb F G A B'), findsOneWidget);

      await pickScale(tester, 'Phrygian dominant');
      expect(find.text('C Phrygian Dominant'), findsWidgets);
      expect(find.text('C Db E F G Ab Bb'), findsOneWidget);
      expect(
        find.textContaining('Same notes as F harmonic minor'),
        findsOneWidget,
      );

      // Seven positions for a seven-note scale, named after the modes they
      // start on.
      await openTab(tester, 'Position');
      expect(find.text('POSITION · 3 PER STRING'), findsOneWidget);
      expect(find.text('7'), findsOneWidget, reason: 'the seventh position');
    });

    testWidgets('the whole neck fits the screen with nothing to scroll',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      final board = tester.getSize(find.byType(FretboardView));
      final painted = tester.getSize(neckCanvas);

      expect(
        painted.width,
        closeTo(board.width, 0.5),
        reason: 'the painted neck is sized to the space it has, so all '
            '${ScaleVisualizerController.fretCount} frets are in view at once',
      );
      expect(
        tester.getTopLeft(neckCanvas).dx,
        closeTo(tester.getTopLeft(find.byType(FretboardView)).dx, 0.5),
        reason: 'and it sits flush, with nothing slid off to the left',
      );
    });

    testWidgets('a new scale does not move the fitted neck', (tester) async {
      usePhone(tester);
      await openScreen(tester);

      final before = tester.getTopLeft(neckCanvas).dx;

      await pickScale(tester, 'Minor pentatonic');
      await tapLabel(tester, 'A');
      await tester.pumpAndSettle();

      expect(find.text('A Minor Pentatonic'), findsWidgets);
      expect(find.textContaining('Frets 5\u20138'), findsOneWidget);
      expect(
        tester.getTopLeft(neckCanvas).dx,
        closeTo(before, 0.5),
        reason: 'the position is already in front of the player, so moving '
            'the neck would be motion for its own sake',
      );
    });

    testWidgets('zooming in makes the neck wider than the screen',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      final board = tester.getSize(find.byType(FretboardView));
      expect(tester.getSize(neckCanvas).width, closeTo(board.width, 0.5));

      await zoomIn(tester);

      expect(
        tester.getSize(neckCanvas).width,
        greaterThan(board.width),
        reason: 'zoomed in, there is more neck than screen',
      );
      expect(find.text('Fit the whole neck'), findsNothing);
    });

    testWidgets('the neck follows a new scale once zoomed in', (tester) async {
      usePhone(tester);
      await openScreen(tester);

      // Zoomed in far enough that the 8th fret and the 5th cannot both be
      // on screen, so following the selection means something again.
      await zoomIn(tester);
      await zoomIn(tester);

      // Shape 1 of C major starts at the 8th fret.
      final before = tester.getTopLeft(neckCanvas).dx;

      await pickScale(tester, 'Minor pentatonic');
      await tapLabel(tester, 'A');
      await tester.pumpAndSettle();

      // Still "shape 1", but now at the 5th fret — the neck must have moved.
      expect(find.textContaining('Frets 5\u20138'), findsOneWidget);
      expect(
        tester.getTopLeft(neckCanvas).dx,
        isNot(closeTo(before, 1)),
        reason: 'the neck should have slid to the new position',
      );
    });

    testWidgets('fit returns the whole neck in one press', (tester) async {
      usePhone(tester);
      await openScreen(tester);

      final board = tester.getSize(find.byType(FretboardView));

      await zoomIn(tester);
      await zoomIn(tester);
      expect(tester.getSize(neckCanvas).width, greaterThan(board.width));

      await tester.tap(find.byTooltip('Fit the whole neck'));
      await tester.pumpAndSettle();

      expect(tester.getSize(neckCanvas).width, closeTo(board.width, 0.5));
      expect(
        tester.getTopLeft(neckCanvas).dx,
        closeTo(tester.getTopLeft(find.byType(FretboardView)).dx, 0.5),
        reason: 'and slid back flush, not left part way along the neck',
      );
    });

    testWidgets('pinching the neck zooms it', (tester) async {
      usePhone(tester);
      await openScreen(tester);

      final board = tester.getSize(find.byType(FretboardView));
      expect(tester.getSize(neckCanvas).width, closeTo(board.width, 0.5));

      // Two fingers drawn apart. There is no scroll view behind this any
      // more precisely so that this gesture has nobody to argue with.
      final centre = tester.getCenter(find.byType(FretboardView));
      final left = await tester.startGesture(centre - const Offset(24, 0));
      final right = await tester.startGesture(centre + const Offset(24, 0));
      await tester.pump();

      await left.moveBy(const Offset(-70, 0));
      await right.moveBy(const Offset(70, 0));
      await tester.pump();

      await left.up();
      await right.up();
      await tester.pumpAndSettle();

      expect(
        tester.getSize(neckCanvas).width,
        greaterThan(board.width),
        reason: 'spreading two fingers should have magnified the neck',
      );
      expect(find.byTooltip('Fit the whole neck'), findsOneWidget);
    });

    testWidgets('a zoomed neck can be dragged along', (tester) async {
      usePhone(tester);
      await openScreen(tester);

      await zoomIn(tester);
      await zoomIn(tester);
      final before = tester.getTopLeft(neckCanvas).dx;

      // Dragged towards the nut, which is to the right.
      await tester.drag(find.byType(FretboardView), const Offset(80, 0));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(neckCanvas).dx,
        greaterThan(before),
        reason: 'one finger pans once there is more neck than screen',
      );
    });

    testWidgets('the fitted neck has nowhere to be dragged to',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      final before = tester.getTopLeft(neckCanvas).dx;

      await tester.drag(find.byType(FretboardView), const Offset(-120, 0));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(neckCanvas).dx,
        closeTo(before, 0.5),
        reason: 'the whole neck is already in view, so a drag must not be '
            'able to slide the first frets off the edge',
      );
    });

    testWidgets('a note still names itself when the neck is zoomed and slid',
        (tester) async {
      usePhone(tester);
      await openScreen(tester);

      await zoomIn(tester);

      // The neck has been magnified and slid, so a tap has to be translated
      // by both before it can be resolved to a string and a fret. This is
      // that arithmetic, end to end.
      final origin = tester.getTopLeft(neckCanvas);
      final painted = tester.getSize(neckCanvas);
      final geometry = FretboardGeometry(
        fretCount: ScaleVisualizerController.fretCount,
        stringCount: 6,
        boardHeight: painted.height - FretboardGeometry.fretNumberStrip,
        fretWidth: FretboardGeometry.fretWidthToFill(
          painted.width,
          ScaleVisualizerController.fretCount,
        ),
      );

      final target = origin + Offset(geometry.noteX(8), geometry.stringY(0));
      final board = tester.getRect(find.byType(FretboardView));
      expect(
        board.contains(target),
        isTrue,
        reason: 'the 8th fret should still be on screen at this zoom',
      );

      await tester.tapAt(target);
      await tester.pumpAndSettle();

      expect(find.textContaining('Root of C Ionian'), findsOneWidget);
      expect(find.textContaining('string 6, fret 8'), findsOneWidget);
    });

    testWidgets('tapping the neck names the note', (tester) async {
      usePhone(tester);
      await openScreen(tester);

      expect(find.textContaining('tap a note'), findsOneWidget);

      // The painted neck is addressed through the same geometry that drew
      // it, offset by wherever the scroll view has put the canvas. Tapping a
      // blind point on the neck would mostly land between the scale's notes.
      final origin = tester.getTopLeft(neckCanvas);
      final painted = tester.getSize(neckCanvas);
      // Sized to fit, so the fret width is whatever the screen allowed
      // rather than the fixed width the neck used to be drawn at.
      final geometry = FretboardGeometry(
        fretCount: ScaleVisualizerController.fretCount,
        stringCount: 6,
        boardHeight: painted.height - FretboardGeometry.fretNumberStrip,
        fretWidth: FretboardGeometry.fretWidthToFill(
          painted.width,
          ScaleVisualizerController.fretCount,
        ),
      );

      // C at the 8th fret of the low E string: the root the opening shape
      // is built on.
      await tester.tapAt(
        origin + Offset(geometry.noteX(8), geometry.stringY(0)),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Root of C Ionian'), findsOneWidget);
      expect(find.textContaining('string 6, fret 8'), findsOneWidget);

      // A fret the scale has no note on clears the readout rather than
      // naming something outside the scale.
      await tester.tapAt(
        origin + Offset(geometry.noteX(9), geometry.stringY(0)),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('tap a note'), findsOneWidget);
    });
  });
}
