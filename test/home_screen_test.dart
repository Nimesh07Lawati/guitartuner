import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/view/screens/home_screen.dart';
import 'package:guitartuner/view/screens/ideas_screen/ideas_view.dart';

/// Shrinks the viewport to a small phone for one test.
void useSmallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 480);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('every tool is reachable from home', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    // The grid builds lazily, so each card has to be scrolled to rather
    // than assumed on screen — which is the point of the layout: five tools
    // fit without any of them being cut off.
    for (final label in const [
      'Guitar Tuner',
      'Record Idea',
      'My Ideas',
      'Metronome',
      'Scale Visualizer',
    ]) {
      await tester.scrollUntilVisible(
        find.text(label),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(label), findsOneWidget, reason: '$label is reachable');
    }
  });

  testWidgets('nothing overflows on a small phone', (tester) async {
    // The old layout was a vertically centred column of 200x60 buttons. A
    // fourth and fifth would have run off the bottom of a screen this size,
    // which is the density problem this grid replaced.
    useSmallPhone(tester);

    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping a card opens that tool', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Ideas'));

    // Pumped through the route transition rather than settled: the library
    // opens on a loading spinner, and with no path_provider behind a test
    // binding it has nothing to finish loading from, so there is no settled
    // state to wait for. What is being checked here is the navigation.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(IdeasScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
