import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/note_name.dart';
import 'package:guitartuner/models/scale_mode.dart';
import 'package:guitartuner/models/tuning_mode.dart';
import 'package:guitartuner/view/screens/scale_screen/scale_visualizer_controller.dart';
import 'package:guitartuner/view/screens/scale_screen/scale_visualizer_view.dart';
import 'package:guitartuner/view/widgets/scale_page_widget/fretboard_geometry.dart';
import 'package:guitartuner/view/widgets/scale_page_widget/fretboard_view.dart';

void main() {
  group('controller', () {
    test('opens on C major, first position, roots highlighted', () {
      final controller = ScaleVisualizerController();

      expect(controller.scale.name, 'C Ionian');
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

      controller.selectMode(ScaleMode.mixolydian);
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

      controller.selectMode(ScaleMode.phrygian);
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

  group('screen', () {
    testWidgets('renders the neck and the controls', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: ScaleVisualizerScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Scale Visualizer'), findsOneWidget);
      expect(find.byType(FretboardView), findsOneWidget);
      // Named in the panel heading and again on its own position chip.
      expect(find.text('C Ionian'), findsWidgets);
      expect(find.text('C D E F G A B'), findsOneWidget);
      expect(find.text('Triad 1·3·5'), findsOneWidget);
    });

    testWidgets('picking a mode and an interval updates the readout',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: ScaleVisualizerScreen()),
      );
      await tester.pumpAndSettle();

      // The mode row sits below the fold on a phone, so it has to be
      // scrolled to before it can be tapped.
      await tester.ensureVisible(find.text('Dorian'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dorian'));
      await tester.pumpAndSettle();
      expect(find.text('C Dorian'), findsWidgets);
      expect(find.text('C D Eb F G A Bb'), findsOneWidget);
      expect(find.text('Same notes as Bb major'), findsOneWidget);

      await tester.ensureVisible(find.text('Triad 1·3·5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Triad 1·3·5'));
      await tester.pumpAndSettle();
      // Dorian's triad is minor, and the chips say so.
      expect(find.text('b3'), findsWidgets);
    });

    testWidgets('tapping the neck names the note', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: ScaleVisualizerScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tap any note on the neck'), findsOneWidget);

      // The painted neck is addressed through the same geometry that drew
      // it, offset by wherever the scroll view has put the canvas. Tapping a
      // blind point on the neck would mostly land between the scale's notes.
      final canvas = find.descendant(
        of: find.byType(FretboardView),
        matching: find.byType(CustomPaint),
      );
      final origin = tester.getTopLeft(canvas);
      final painted = tester.getSize(canvas);
      final geometry = FretboardGeometry(
        fretCount: 17,
        stringCount: 6,
        boardHeight: painted.height - FretboardGeometry.fretNumberStrip,
      );

      // C at the 8th fret of the low E string: the root the opening shape
      // is built on.
      await tester.tapAt(
        origin + Offset(geometry.noteX(8), geometry.stringY(0)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tap any note on the neck'), findsNothing);
      expect(find.textContaining('Root of C Ionian'), findsOneWidget);
      expect(find.textContaining('string 6, fret 8'), findsOneWidget);

      // A fret the scale has no note on clears the readout rather than
      // naming something outside the scale.
      await tester.tapAt(
        origin + Offset(geometry.noteX(9), geometry.stringY(0)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tap any note on the neck'), findsOneWidget);
    });
  });
}
