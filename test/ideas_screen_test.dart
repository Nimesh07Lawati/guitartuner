import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/idea_clip.dart';
import 'package:guitartuner/models/idea_filter.dart';
import 'package:guitartuner/utils/idea_repository.dart';
import 'package:guitartuner/view/screens/ideas_screen/ideas_controller.dart';
import 'package:guitartuner/view/screens/ideas_screen/ideas_view.dart';
import 'package:guitartuner/view/widgets/ideas_page_widget/idea_card.dart';

import 'fakes/fake_idea_repository.dart';

IdeaClip clip({
  required String id,
  String title = 'Riff',
  String notes = '',
  int bpm = 120,
  String? rootNote,
  String? scaleFamily,
  List<String> tags = const [],
  bool isFavorite = false,
  int sizeBytes = 1000000,
  DateTime? createdAt,
}) {
  return IdeaClip(
    id: id,
    createdAt: createdAt ?? DateTime(2026, 12, 9, 14, 30),
    durationMs: 12000,
    title: title,
    notes: notes,
    bpm: bpm,
    timeSignature: 4,
    metronomeOn: true,
    tuningMode: 'Standard',
    rootNote: rootNote,
    scaleFamily: scaleFamily,
    tags: tags,
    isFavorite: isFavorite,
    sizeBytes: sizeBytes,
  );
}

Future<void> pumpLibrary(WidgetTester tester, FakeIdeaRepository repo) async {
  await tester.pumpWidget(
    MaterialApp(home: IdeasScreen(repository: repo)),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('the empty state', () {
    testWidgets('says nothing has been recorded, not that nothing matches',
        (tester) async {
      await pumpLibrary(tester, FakeIdeaRepository());

      expect(find.text('No ideas yet'), findsOneWidget);
      expect(find.text('Nothing matches'), findsNothing);
      // Nothing to search or filter, so neither is offered.
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('exporting is not offered with nothing to export',
        (tester) async {
      await pumpLibrary(tester, FakeIdeaRepository());

      final button = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.ios_share),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('the list', () {
    testWidgets('shows a card per clip, with its tempo', (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', title: 'Shuffle in A', bpm: 96),
          clip(id: 'b', title: 'Clean arpeggio', bpm: 72),
        ]),
      );

      expect(find.text('Shuffle in A'), findsOneWidget);
      expect(find.text('Clean arpeggio'), findsOneWidget);
      expect(find.text('96'), findsOneWidget);
      expect(find.text('72'), findsOneWidget);
    });

    testWidgets('shows the key and the tags a clip carries', (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(
            id: 'a',
            rootNote: 'A',
            scaleFamily: 'minor',
            tags: ['bridge', 'shuffle'],
          ),
        ]),
      );

      expect(find.text('A minor'), findsOneWidget);
      expect(find.text('bridge'), findsOneWidget);
      expect(find.text('shuffle'), findsOneWidget);
    });

    testWidgets('collapses a long tag list rather than growing the card',
        (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', tags: ['one', 'two', 'three', 'four']),
        ]),
      );

      expect(find.text('one'), findsOneWidget);
      expect(find.text('two'), findsOneWidget);
      expect(find.text('three'), findsNothing);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('reports the count and the storage used', (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', sizeBytes: 30000000),
          clip(id: 'b', sizeBytes: 30000000),
        ]),
      );

      expect(find.text('2 ideas'), findsOneWidget);
      expect(find.text('60 MB'), findsOneWidget);
    });

    testWidgets('a single clip is not "1 ideas"', (tester) async {
      await pumpLibrary(tester, FakeIdeaRepository([clip(id: 'a')]));

      expect(find.text('1 idea'), findsOneWidget);
    });

    testWidgets('newest first by default', (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'old', title: 'Older', createdAt: DateTime(2026, 1, 1)),
          clip(id: 'new', title: 'Newer', createdAt: DateTime(2026, 12, 9)),
        ]),
      );

      final newer = tester.getTopLeft(find.text('Newer')).dy;
      final older = tester.getTopLeft(find.text('Older')).dy;
      expect(newer, lessThan(older));
    });
  });

  group('searching', () {
    testWidgets('narrows the list as you type', (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', title: 'Shuffle in A'),
          clip(id: 'b', title: 'Clean arpeggio'),
        ]),
      );

      await tester.enterText(find.byType(TextField), 'shuffle');
      await tester.pumpAndSettle();

      expect(find.text('Shuffle in A'), findsOneWidget);
      expect(find.text('Clean arpeggio'), findsNothing);
    });

    testWidgets('finds a clip by its notes', (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', title: 'Untitled', notes: 'goes into the bridge'),
          clip(id: 'b', title: 'Other'),
        ]),
      );

      await tester.enterText(find.byType(TextField), 'bridge');
      await tester.pumpAndSettle();

      expect(find.text('Untitled'), findsOneWidget);
      expect(find.text('Other'), findsNothing);
    });

    testWidgets('a query matching nothing offers a way back', (tester) async {
      await pumpLibrary(tester, FakeIdeaRepository([clip(id: 'a')]));

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();

      expect(find.text('Nothing matches'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();

      expect(find.text('Riff'), findsOneWidget);
    });
  });

  group('filtering', () {
    testWidgets('favourites only', (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', title: 'Kept', isFavorite: true),
          clip(id: 'b', title: 'Ordinary'),
        ]),
      );

      await tester.tap(find.text('Favourites'));
      await tester.pumpAndSettle();

      expect(find.text('Kept'), findsOneWidget);
      expect(find.text('Ordinary'), findsNothing);
    });

    testWidgets('a tempo band, and tapping it again turns it off',
        (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', title: 'Ballad', bpm: 70),
          clip(id: 'b', title: 'Thrash', bpm: 190),
        ]),
      );

      await tester.tap(find.text('Slow'));
      await tester.pumpAndSettle();
      expect(find.text('Ballad'), findsOneWidget);
      expect(find.text('Thrash'), findsNothing);

      await tester.tap(find.text('Slow'));
      await tester.pumpAndSettle();
      expect(find.text('Thrash'), findsOneWidget);
    });

    testWidgets('only offers keys that something is actually tagged with',
        (tester) async {
      await pumpLibrary(
        tester,
        FakeIdeaRepository([
          clip(id: 'a', rootNote: 'A', scaleFamily: 'minor'),
          clip(id: 'b'),
        ]),
      );

      // The filter row offers 'A' because something carries it, and does
      // not offer 'C', which nothing does.
      expect(find.widgetWithText(InkWell, 'A'), findsOneWidget);
      expect(find.widgetWithText(InkWell, 'C'), findsNothing);
      expect(find.text('A minor'), findsOneWidget);
    });
  });

  group('favouriting from the list', () {
    testWidgets('writes through to storage', (tester) async {
      final repo = FakeIdeaRepository([clip(id: 'a')]);
      await pumpLibrary(tester, repo);

      await tester.tap(find.byIcon(Icons.star_border));
      await tester.pumpAndSettle();

      expect(repo.saved, ['a']);
      expect(repo.clips.single.isFavorite, isTrue);
      expect(
        find.descendant(
          of: find.byType(IdeaCard),
          matching: find.byIcon(Icons.star),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a failed write leaves the list showing what is on disk',
        (tester) async {
      final repo = FakeIdeaRepository([clip(id: 'a')])
        ..failWrites = const IdeaStorageExceptionStub();
      await pumpLibrary(tester, repo);

      await tester.tap(find.byIcon(Icons.star_border));
      await tester.pumpAndSettle();

      expect(
        find.byIcon(Icons.star_border),
        findsOneWidget,
        reason: 'an optimistic update would leave the library showing an '
            'edit that exists nowhere',
      );
    });
  });

  group('the controller', () {
    test('surfaces a load failure without pretending the list is empty', () async {
      final repo = _FailingLoadRepository();
      final controller = IdeasController(repository: repo);
      addTearDown(controller.dispose);

      await controller.load();

      expect(controller.error, 'nope');
      expect(controller.isLoading, isFalse);
    });

    test('deleting drops the clip and its share of the storage total',
        () async {
      final target = clip(id: 'a', sizeBytes: 5000);
      final repo = FakeIdeaRepository([target, clip(id: 'b', sizeBytes: 3000)]);
      final controller = IdeasController(repository: repo);
      addTearDown(controller.dispose);

      await controller.load();
      expect(controller.totalBytes, 8000);

      await controller.delete(target);

      expect(controller.totalCount, 1);
      expect(controller.totalBytes, 3000);
      expect(repo.deleted, ['a']);
    });

    test('clearing filters keeps the chosen order', () async {
      final controller = IdeasController(repository: FakeIdeaRepository());
      addTearDown(controller.dispose);

      controller.setSort(IdeaSort.largestFirst);
      controller.setQuery('shuffle');
      controller.toggleFavoritesOnly();

      controller.clearFilters();

      expect(controller.filter.isNarrowed, isFalse);
      expect(
        controller.filter.sort,
        IdeaSort.largestFirst,
        reason: 'ordering is a preference, not a filter to be cleared',
      );
    });

    test('exporting nothing says so instead of opening a share sheet',
        () async {
      final controller = IdeasController(repository: FakeIdeaRepository());
      addTearDown(controller.dispose);

      await controller.load();
      await controller.exportAll();

      expect(controller.notice, contains('nothing to export'));
    });
  });
}

/// A stand-in storage failure, since [IdeaStorageException]'s constructor
/// is const and takes named arguments the test does not care about.
class IdeaStorageExceptionStub extends IdeaStorageException {
  const IdeaStorageExceptionStub() : super('That change could not be saved.');
}

class _FailingLoadRepository extends FakeIdeaRepository {
  @override
  Future<List<IdeaClip>> load() async =>
      throw const IdeaStorageException('nope');
}
