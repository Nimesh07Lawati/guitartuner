import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/idea_clip.dart';
import 'package:guitartuner/models/idea_filter.dart';

IdeaClip clip({
  required String id,
  String title = 'Riff',
  String notes = '',
  int bpm = 120,
  String? rootNote,
  String? scaleFamily,
  List<String> tags = const [],
  bool isFavorite = false,
  String tuningMode = 'Standard',
  int sizeBytes = 0,
  DateTime? createdAt,
}) {
  return IdeaClip(
    id: id,
    createdAt: createdAt ?? DateTime(2026, 12, 9),
    durationMs: 10000,
    title: title,
    notes: notes,
    bpm: bpm,
    timeSignature: 4,
    metronomeOn: true,
    tuningMode: tuningMode,
    rootNote: rootNote,
    scaleFamily: scaleFamily,
    tags: tags,
    isFavorite: isFavorite,
    sizeBytes: sizeBytes,
  );
}

List<String> idsOf(List<IdeaClip> clips) => [for (final c in clips) c.id];

void main() {
  group('search', () {
    test('an empty query matches everything', () {
      final clips = [clip(id: 'a'), clip(id: 'b')];

      expect(idsOf(const IdeaFilter().apply(clips)), ['a', 'b']);
    });

    test('whitespace alone is not a query', () {
      final clips = [clip(id: 'a')];

      expect(const IdeaFilter(query: '   ').apply(clips), hasLength(1));
      expect(const IdeaFilter(query: '   ').isNarrowed, isFalse);
    });

    test('matches the title, case-insensitively', () {
      final clips = [
        clip(id: 'a', title: 'Shuffle in A'),
        clip(id: 'b', title: 'Clean arpeggio'),
      ];

      expect(idsOf(const IdeaFilter(query: 'SHUFFLE').apply(clips)), ['a']);
    });

    test('matches notes, tags, the key and the tuning', () {
      final clips = [
        clip(id: 'notes', notes: 'goes into the bridge'),
        clip(id: 'tag', tags: ['chorus']),
        clip(id: 'key', rootNote: 'A', scaleFamily: 'minor'),
        clip(id: 'tuning', tuningMode: 'Half Step Down'),
      ];

      expect(idsOf(const IdeaFilter(query: 'bridge').apply(clips)), ['notes']);
      expect(idsOf(const IdeaFilter(query: 'chorus').apply(clips)), ['tag']);
      expect(idsOf(const IdeaFilter(query: 'a minor').apply(clips)), ['key']);
      expect(
        idsOf(const IdeaFilter(query: 'half step').apply(clips)),
        ['tuning'],
      );
    });

    test('the tempo is searchable as typed', () {
      final clips = [clip(id: 'a', bpm: 96), clip(id: 'b', bpm: 120)];

      expect(idsOf(const IdeaFilter(query: '96bpm').apply(clips)), ['a']);
    });

    test('every term must match, so a second word narrows', () {
      final clips = [
        clip(id: 'both', title: 'shuffle', tags: ['bridge']),
        clip(id: 'one', title: 'shuffle', tags: ['verse']),
      ];

      expect(
        idsOf(const IdeaFilter(query: 'shuffle').apply(clips)),
        ['both', 'one'],
      );
      expect(
        idsOf(const IdeaFilter(query: 'shuffle bridge').apply(clips)),
        ['both'],
      );
    });

    test('terms may match across different fields', () {
      final clips = [
        clip(id: 'a', title: 'shuffle', notes: 'for the bridge'),
      ];

      expect(
        idsOf(const IdeaFilter(query: 'bridge shuffle').apply(clips)),
        ['a'],
      );
    });
  });

  group('filters', () {
    test('favourites only', () {
      final clips = [
        clip(id: 'fav', isFavorite: true),
        clip(id: 'plain'),
      ];

      expect(
        idsOf(const IdeaFilter(favoritesOnly: true).apply(clips)),
        ['fav'],
      );
    });

    test('the tempo range is inclusive at both ends', () {
      final clips = [
        clip(id: '89', bpm: 89),
        clip(id: '90', bpm: 90),
        clip(id: '91', bpm: 91),
      ];

      expect(idsOf(const IdeaFilter(maxBpm: 90).apply(clips)), ['89', '90']);
      expect(idsOf(const IdeaFilter(minBpm: 90).apply(clips)), ['90', '91']);
      expect(
        idsOf(const IdeaFilter(minBpm: 90, maxBpm: 90).apply(clips)),
        ['90'],
      );
    });

    test('an open-ended range bounds only the end it is given', () {
      final clips = [clip(id: 'slow', bpm: 60), clip(id: 'fast', bpm: 200)];

      expect(idsOf(const IdeaFilter(minBpm: 131).apply(clips)), ['fast']);
      expect(idsOf(const IdeaFilter(maxBpm: 90).apply(clips)), ['slow']);
    });

    test('a key filter excludes clips with no key at all', () {
      final clips = [
        clip(id: 'a', rootNote: 'A'),
        clip(id: 'c', rootNote: 'C'),
        clip(id: 'none'),
      ];

      expect(idsOf(const IdeaFilter(rootNote: 'A').apply(clips)), ['a']);
    });

    test('filters combine', () {
      final clips = [
        clip(id: 'wanted', bpm: 80, isFavorite: true, title: 'shuffle'),
        clip(id: 'notFav', bpm: 80, title: 'shuffle'),
        clip(id: 'tooFast', bpm: 180, isFavorite: true, title: 'shuffle'),
        clip(id: 'wrongName', bpm: 80, isFavorite: true, title: 'arpeggio'),
      ];

      const filter = IdeaFilter(
        query: 'shuffle',
        favoritesOnly: true,
        maxBpm: 90,
      );

      expect(idsOf(filter.apply(clips)), ['wanted']);
    });

    test('isNarrowed reports whether anything is cutting the list down', () {
      expect(const IdeaFilter().isNarrowed, isFalse);
      expect(
        const IdeaFilter(sort: IdeaSort.oldestFirst).isNarrowed,
        isFalse,
        reason: 'ordering is not narrowing',
      );
      expect(const IdeaFilter(query: 'x').isNarrowed, isTrue);
      expect(const IdeaFilter(favoritesOnly: true).isNarrowed, isTrue);
      expect(const IdeaFilter(minBpm: 90).isNarrowed, isTrue);
      expect(const IdeaFilter(rootNote: 'A').isNarrowed, isTrue);
    });
  });

  group('sorting', () {
    final older = clip(
      id: 'older',
      createdAt: DateTime(2026, 1, 1),
      sizeBytes: 900,
    );
    final newer = clip(
      id: 'newer',
      createdAt: DateTime(2026, 12, 9),
      sizeBytes: 100,
    );

    test('newest first is the default', () {
      expect(idsOf(const IdeaFilter().apply([older, newer])), [
        'newer',
        'older',
      ]);
    });

    test('oldest first', () {
      expect(
        idsOf(const IdeaFilter(sort: IdeaSort.oldestFirst).apply([
          newer,
          older,
        ])),
        ['older', 'newer'],
      );
    });

    test('largest first', () {
      expect(
        idsOf(const IdeaFilter(sort: IdeaSort.largestFirst).apply([
          newer,
          older,
        ])),
        ['older', 'newer'],
      );
    });

    test('equal sizes fall back to date, so the order is stable', () {
      final a = clip(
        id: 'a',
        createdAt: DateTime(2026, 1, 1),
        sizeBytes: 500,
      );
      final b = clip(
        id: 'b',
        createdAt: DateTime(2026, 6, 1),
        sizeBytes: 500,
      );

      const filter = IdeaFilter(sort: IdeaSort.largestFirst);

      expect(idsOf(filter.apply([a, b])), ['b', 'a']);
      expect(idsOf(filter.apply([b, a])), ['b', 'a']);
    });
  });

  test('apply does not disturb the list it was given', () {
    final clips = [
      clip(id: 'a', createdAt: DateTime(2026, 1, 1)),
      clip(id: 'b', createdAt: DateTime(2026, 12, 9)),
    ];

    const IdeaFilter().apply(clips);

    expect(
      idsOf(clips),
      ['a', 'b'],
      reason: 'the controller keeps this list; sorting it in place would '
          'reorder the caller behind its back',
    );
  });

  group('copyWith', () {
    test('clearing the range drops both bounds', () {
      const filter = IdeaFilter(minBpm: 90, maxBpm: 130);

      final cleared = filter.copyWith(clearBpmRange: true);

      expect(cleared.minBpm, isNull);
      expect(cleared.maxBpm, isNull);
    });

    test('clearing the key leaves the rest alone', () {
      const filter = IdeaFilter(rootNote: 'A', query: 'shuffle');

      final cleared = filter.copyWith(clearRootNote: true);

      expect(cleared.rootNote, isNull);
      expect(cleared.query, 'shuffle');
    });
  });
}
