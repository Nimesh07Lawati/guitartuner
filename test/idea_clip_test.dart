import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/idea_clip.dart';
import 'package:guitartuner/models/lens_direction.dart';

IdeaClip clipAt(
  DateTime when, {
  int bpm = 120,
  String? rootNote,
  String? scaleFamily,
  String title = 'Riff',
}) {
  return IdeaClip(
    id: IdeaClip.newId(when, random: Random(1)),
    createdAt: when,
    durationMs: 12000,
    title: title,
    bpm: bpm,
    timeSignature: 4,
    metronomeOn: true,
    tuningMode: 'Standard',
    rootNote: rootNote,
    scaleFamily: scaleFamily,
  );
}

void main() {
  group('ids', () {
    test('carry the date and time, plus four hex characters', () {
      final id = IdeaClip.newId(
        DateTime(2026, 12, 9, 14, 30, 52),
        random: Random(7),
      );

      expect(id, matches(r'^20261209_143052_[0-9a-f]{4}$'));
    });

    test('round-trip back to the capture date', () {
      final when = DateTime(2026, 12, 9, 14, 30, 52);
      final id = IdeaClip.newId(when, random: Random(3));

      expect(IdeaClip.idToDate(id), when);
    });

    test('two takes in the same second do not collide', () {
      final when = DateTime(2026, 12, 9, 14, 30, 52);
      final ids = {
        for (var seed = 0; seed < 50; seed++)
          IdeaClip.newId(when, random: Random(seed)),
      };

      // Same second, so any difference has to come from the suffix.
      expect(ids.length, greaterThan(40));
    });

    test('a filename that is not ours yields no date', () {
      expect(IdeaClip.idToDate('not-an-id'), isNull);
      expect(IdeaClip.idToDate(''), isNull);
    });

    test('a date that cannot exist is rejected rather than rolled over', () {
      // Month 13 would silently become January of the next year.
      expect(IdeaClip.idToDate('20261309_143052_a7f3'), isNull);
    });
  });

  group('titles', () {
    test('the default names the date and time', () {
      expect(
        IdeaClip.defaultTitleFor(DateTime(2026, 12, 9, 14, 30)),
        'Idea 2026-12-09 14:30',
      );
    });

    test('single-digit months, days and times are padded', () {
      expect(
        IdeaClip.defaultTitleFor(DateTime(2027, 1, 5, 9, 7)),
        'Idea 2027-01-05 09:07',
      );
    });
  });

  group('the gallery filename', () {
    test('carries the date, time, tempo and key', () {
      final clip = clipAt(
        DateTime(2026, 12, 9, 14, 30),
        rootNote: 'A',
        scaleFamily: 'minor',
      );

      expect(clip.galleryFileName, 'Idea 2026-12-09 1430 120bpm A minor.mp4');
    });

    test('omits the key when nobody has said what it is', () {
      final clip = clipAt(DateTime(2026, 12, 9, 14, 30));

      expect(clip.galleryFileName, 'Idea 2026-12-09 1430 120bpm.mp4');
    });

    test('a root with no scale is still a usable label', () {
      final clip = clipAt(DateTime(2026, 12, 9, 14, 30), rootNote: 'F#');

      expect(clip.galleryFileName, 'Idea 2026-12-09 1430 120bpm F#.mp4');
    });

    test('strips characters a filesystem would reject', () {
      // A key typed by hand could contain anything.
      final clip = clipAt(
        DateTime(2026, 12, 9, 14, 30),
        rootNote: 'A/B',
        scaleFamily: 'minor: "blues"',
      );

      expect(clip.galleryFileName, isNot(contains('/')));
      expect(clip.galleryFileName, isNot(contains(':')));
      expect(clip.galleryFileName, isNot(contains('"')));
      expect(clip.galleryFileName, endsWith('.mp4'));
    });

    test('collapses the gaps that stripping leaves behind', () {
      expect(IdeaClip.sanitizeForFileName('a  //  b'), 'a b');
    });

    test('a name stripped down to nothing still has one', () {
      expect(IdeaClip.sanitizeForFileName('///'), 'Idea');
      expect(IdeaClip.sanitizeForFileName(''), 'Idea');
    });
  });

  group('stored filenames', () {
    test('derive from the id, so no path is persisted', () {
      final clip = clipAt(DateTime(2026, 12, 9, 14, 30, 52));

      expect(clip.videoFileName, 'idea_${clip.id}.mp4');
      expect(clip.sidecarFileName, 'idea_${clip.id}.json');
      expect(clip.toJson().keys, isNot(contains('path')));
    });
  });

  group('the sidecar', () {
    test('round-trips every field', () {
      final original = IdeaClip(
        id: '20261209_143052_a7f3',
        createdAt: DateTime(2026, 12, 9, 14, 30, 52),
        durationMs: 18500,
        title: 'Turnaround in A',
        notes: 'Joins the bridge.\nSecond line.',
        bpm: 96,
        timeSignature: 3,
        metronomeOn: true,
        countInBeats: 3,
        musicStartOffsetMs: 2100,
        beatOffsetsMs: const [220, 845, 1470, 2095],
        tuningMode: 'Half Step Down',
        rootNote: 'A',
        scaleFamily: 'minor',
        tags: const ['bridge', 'shuffle'],
        isFavorite: true,
        lensDirection: LensDirection.front,
      );

      final restored = IdeaClip.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.createdAt, original.createdAt);
      expect(restored.durationMs, original.durationMs);
      expect(restored.title, original.title);
      expect(restored.notes, original.notes);
      expect(restored.bpm, original.bpm);
      expect(restored.timeSignature, original.timeSignature);
      expect(restored.metronomeOn, original.metronomeOn);
      expect(restored.countInBeats, original.countInBeats);
      expect(restored.musicStartOffsetMs, original.musicStartOffsetMs);
      expect(restored.beatOffsetsMs, original.beatOffsetsMs);
      expect(restored.tuningMode, original.tuningMode);
      expect(restored.rootNote, original.rootNote);
      expect(restored.scaleFamily, original.scaleFamily);
      expect(restored.tags, original.tags);
      expect(restored.isFavorite, original.isFavorite);
      expect(restored.lensDirection, original.lensDirection);
      expect(restored.schemaVersion, IdeaClip.currentSchemaVersion);
    });

    test('an empty sidecar still yields a clip, given a filename to go on', () {
      final restored = IdeaClip.fromJson(
        const {},
        fallbackId: '20261209_143052_a7f3',
      );

      expect(restored.id, '20261209_143052_a7f3');
      // The date came out of the id, not out of thin air.
      expect(restored.createdAt, DateTime(2026, 12, 9, 14, 30, 52));
      expect(restored.bpm, 120);
      expect(restored.timeSignature, 4);
      expect(restored.metronomeOn, isFalse);
      expect(restored.title, 'Idea 2026-12-09 14:30');
    });

    test('values of the wrong type are ignored, not fatal', () {
      final restored = IdeaClip.fromJson(const {
        'id': '20261209_143052_a7f3',
        'bpm': 'ninety-six',
        'durationMs': 1200.7,
        'tags': ['keep', 42, '', '  spaced  '],
        'beatOffsetsMs': [100, 'nope', 300],
        'isFavorite': 'yes',
        'lensDirection': 'sideways',
      });

      expect(restored.bpm, 120, reason: 'unparseable, so the default');
      expect(restored.durationMs, 1201, reason: 'a double is rounded');
      expect(restored.tags, ['keep', 'spaced']);
      expect(restored.beatOffsetsMs, [100, 300]);
      expect(
        restored.isFavorite,
        isFalse,
        reason: 'only a real true counts, so a stray string cannot favourite '
            'a clip',
      );
      expect(restored.lensDirection, LensDirection.back);
    });

    test('a numeric string is still read as a number', () {
      final restored = IdeaClip.fromJson(const {
        'id': '20261209_143052_a7f3',
        'bpm': '96',
      });

      expect(restored.bpm, 96);
    });

    test('a sidecar with no id at all and no fallback is refused', () {
      expect(
        () => IdeaClip.fromJson(const {'bpm': 96}),
        throwsA(isA<FormatException>()),
      );
    });

    test('an unreadable date falls back to the id', () {
      final restored = IdeaClip.fromJson(const {
        'id': '20261209_143052_a7f3',
        'createdAt': 'last Tuesday',
      });

      expect(restored.createdAt, DateTime(2026, 12, 9, 14, 30, 52));
    });
  });

  group('copyWith', () {
    test('clearing the key removes both halves', () {
      final clip = clipAt(
        DateTime(2026, 12, 9, 14, 30),
        rootNote: 'A',
        scaleFamily: 'minor',
      );

      final cleared = clip.copyWith(clearKey: true);

      expect(cleared.rootNote, isNull);
      expect(cleared.scaleFamily, isNull);
      expect(cleared.keyLabel, isNull);
    });

    test('leaves the beat log and the capture facts alone', () {
      final clip = IdeaClip(
        id: '20261209_143052_a7f3',
        createdAt: DateTime(2026, 12, 9),
        durationMs: 1000,
        title: 'Riff',
        bpm: 96,
        timeSignature: 3,
        metronomeOn: true,
        beatOffsetsMs: const [0, 625],
        tuningMode: 'Standard',
      );

      final renamed = clip.copyWith(title: 'Better name');

      expect(renamed.bpm, 96);
      expect(renamed.timeSignature, 3);
      expect(renamed.beatOffsetsMs, [0, 625]);
      expect(renamed.createdAt, clip.createdAt);
    });
  });
}
