import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:guitartuner/models/idea_clip.dart';
import 'package:guitartuner/utils/idea_repository.dart';

/// Driven against a real temporary directory rather than a fake
/// filesystem. Everything interesting here is about what the OS actually
/// does — a rename arriving atomically, a cross-device move falling back to
/// a copy, a listing with a half-written file in it — and a mock of `dart:io`
/// would only test the mock.
void main() {
  late Directory root;
  late FileIdeaRepository repository;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('idea_repo_test');
    repository = FileIdeaRepository(root: root);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Directory ideasDir() => Directory('${root.path}/ideas');

  IdeaClip draft({
    String id = '20261209_143052_a7f3',
    DateTime? createdAt,
    int bpm = 120,
    String title = 'Riff',
  }) {
    return IdeaClip(
      id: id,
      createdAt: createdAt ?? DateTime(2026, 12, 9, 14, 30, 52),
      durationMs: 12000,
      title: title,
      bpm: bpm,
      timeSignature: 4,
      metronomeOn: true,
      countInBeats: 4,
      musicStartOffsetMs: 2200,
      beatOffsetsMs: const [200, 700, 1200, 1700, 2200],
      tuningMode: 'Standard',
    );
  }

  Future<File> fakeTake({String contents = 'video-bytes'}) async {
    final temp = File('${root.path}/cache/take.mp4');
    await temp.create(recursive: true);
    await temp.writeAsString(contents);
    return temp;
  }

  Future<void> writeVideo(String id, {String contents = 'v'}) async {
    final file = File('${ideasDir().path}/idea_$id.mp4');
    await file.create(recursive: true);
    await file.writeAsString(contents);
  }

  Future<void> writeSidecar(String id, Object json) async {
    final file = File('${ideasDir().path}/idea_$id.json');
    await file.create(recursive: true);
    await file.writeAsString(jsonEncode(json));
  }

  group('adopting a finished take', () {
    test('moves the video out of the cache and writes the sidecar', () async {
      final temp = await fakeTake();

      final filed = await repository.adopt(
        tempVideoPath: temp.path,
        draft: draft(),
      );

      final video = File('${ideasDir().path}/idea_${filed.id}.mp4');
      final sidecar = File('${ideasDir().path}/idea_${filed.id}.json');

      expect(await video.exists(), isTrue);
      expect(await sidecar.exists(), isTrue);
      expect(
        await temp.exists(),
        isFalse,
        reason: 'the cache copy must not be left behind to be evicted',
      );
      expect(await video.readAsString(), 'video-bytes');
    });

    test('reports the size it actually took on disk', () async {
      final temp = await fakeTake(contents: '0123456789');

      final filed = await repository.adopt(
        tempVideoPath: temp.path,
        draft: draft(),
      );

      expect(filed.sizeBytes, 10);
    });

    test('the sidecar holds the beat log the take recorded', () async {
      final temp = await fakeTake();

      final filed = await repository.adopt(
        tempVideoPath: temp.path,
        draft: draft(),
      );

      final sidecar = File('${ideasDir().path}/idea_${filed.id}.json');
      final json = jsonDecode(await sidecar.readAsString()) as Map;

      expect(json['beatOffsetsMs'], [200, 700, 1200, 1700, 2200]);
      expect(json['musicStartOffsetMs'], 2200);
      expect(json['countInBeats'], 4);
    });

    test('a missing take is reported with where it was expected', () async {
      await expectLater(
        repository.adopt(
          tempVideoPath: '${root.path}/cache/not-there.mp4',
          draft: draft(),
        ),
        throwsA(
          isA<IdeaStorageException>().having(
            (failure) => failure.strandedVideoPath,
            'strandedVideoPath',
            '${root.path}/cache/not-there.mp4',
          ),
        ),
      );
    });
  });

  group('the sidecar write', () {
    test('round-trips through a load', () async {
      final temp = await fakeTake();
      final filed = await repository.adopt(
        tempVideoPath: temp.path,
        draft: draft(title: 'Turnaround in A'),
      );

      final loaded = await repository.load();

      expect(loaded, hasLength(1));
      expect(loaded.single.id, filed.id);
      expect(loaded.single.title, 'Turnaround in A');
      expect(loaded.single.beatOffsetsMs, [200, 700, 1200, 1700, 2200]);
    });

    test('leaves no temporary file behind', () async {
      final temp = await fakeTake();
      await repository.adopt(tempVideoPath: temp.path, draft: draft());

      final names = [
        for (final entity in ideasDir().listSync())
          entity.uri.pathSegments.last,
      ];

      expect(names.any((name) => name.endsWith('.tmp')), isFalse);
    });

    test('an edit replaces the previous sidecar rather than appending',
        () async {
      final temp = await fakeTake();
      final filed = await repository.adopt(
        tempVideoPath: temp.path,
        draft: draft(title: 'First name'),
      );

      await repository.save(filed.copyWith(title: 'Second name'));

      final sidecar = File('${ideasDir().path}/idea_${filed.id}.json');
      final json = jsonDecode(await sidecar.readAsString()) as Map;

      expect(json['title'], 'Second name');

      final loaded = await repository.load();
      expect(loaded, hasLength(1));
      expect(loaded.single.title, 'Second name');
    });

    test('a half-written sidecar left by a kill is swept on load', () async {
      await writeVideo('20261209_143052_a7f3');
      await writeSidecar('20261209_143052_a7f3', {
        'id': '20261209_143052_a7f3',
        'title': 'Real',
      });

      final debris = File(
        '${ideasDir().path}/idea_20261209_143052_a7f3.json.tmp',
      );
      await debris.writeAsString('{"title": "half-writt');

      final loaded = await repository.load();

      expect(await debris.exists(), isFalse);
      expect(loaded.single.title, 'Real');
    });
  });

  group('reconciliation on load', () {
    test('a video with no sidecar is adopted with its date intact', () async {
      await writeVideo('20261209_143052_a7f3');

      final loaded = await repository.load();

      expect(loaded, hasLength(1));
      expect(loaded.single.id, '20261209_143052_a7f3');
      expect(loaded.single.createdAt, DateTime(2026, 12, 9, 14, 30, 52));
      expect(
        loaded.single.durationMs,
        0,
        reason: 'nothing knows how long it is yet, and a guess would be '
            'worse than an obviously absent number',
      );
    });

    test('an adopted video is given the sidecar it never got', () async {
      await writeVideo('20261209_143052_a7f3');

      await repository.load();

      final sidecar = File(
        '${ideasDir().path}/idea_20261209_143052_a7f3.json',
      );
      expect(await sidecar.exists(), isTrue);
    });

    test('a sidecar whose video is gone is pruned', () async {
      await writeSidecar('20261209_143052_a7f3', {
        'id': '20261209_143052_a7f3',
      });

      final loaded = await repository.load();

      expect(loaded, isEmpty);
      expect(
        await File(
          '${ideasDir().path}/idea_20261209_143052_a7f3.json',
        ).exists(),
        isFalse,
      );
    });

    test('an unreadable sidecar costs the tags, not the recording', () async {
      await writeVideo('20261209_143052_a7f3');
      final sidecar = File(
        '${ideasDir().path}/idea_20261209_143052_a7f3.json',
      );
      await sidecar.writeAsString('{not json at all');

      final loaded = await repository.load();

      expect(
        loaded,
        hasLength(1),
        reason: 'the video is still there and still playable',
      );
      expect(loaded.single.createdAt, DateTime(2026, 12, 9, 14, 30, 52));
      // Rewritten as valid JSON, so the next load is an ordinary one.
      expect(jsonDecode(await sidecar.readAsString()), isA<Map>());
    });

    test('a sidecar holding a JSON array, not an object, is survivable',
        () async {
      await writeVideo('20261209_143052_a7f3');
      await writeSidecar('20261209_143052_a7f3', ['not', 'an', 'object']);

      final loaded = await repository.load();

      expect(loaded, hasLength(1));
    });

    test('files that are not ours are left alone', () async {
      await ideasDir().create(recursive: true);
      final stray = File('${ideasDir().path}/notes.txt');
      await stray.writeAsString('hello');
      final wrongShape = File('${ideasDir().path}/idea_nope.mp4');
      await wrongShape.writeAsString('x');

      final loaded = await repository.load();

      expect(loaded, isEmpty);
      expect(
        await stray.exists(),
        isTrue,
        reason: 'deleting a file we do not recognise is not ours to do',
      );
      expect(await wrongShape.exists(), isTrue);
    });

    test('loads several clips at once', () async {
      await writeVideo('20261209_143052_a7f3');
      await writeVideo('20261210_090000_b1c2');
      await writeVideo('20261211_181500_c3d4');

      final loaded = await repository.load();

      expect(loaded.map((clip) => clip.id).toSet(), {
        '20261209_143052_a7f3',
        '20261210_090000_b1c2',
        '20261211_181500_c3d4',
      });
    });

    test('an empty journal loads as empty, not as an error', () async {
      expect(await repository.load(), isEmpty);
      expect(await ideasDir().exists(), isTrue);
    });
  });

  group('deleting', () {
    test('removes both halves', () async {
      final temp = await fakeTake();
      final filed = await repository.adopt(
        tempVideoPath: temp.path,
        draft: draft(),
      );

      await repository.delete(filed);

      expect(
        await File('${ideasDir().path}/idea_${filed.id}.mp4').exists(),
        isFalse,
      );
      expect(
        await File('${ideasDir().path}/idea_${filed.id}.json').exists(),
        isFalse,
      );
      expect(await repository.load(), isEmpty);
    });

    test('deleting something already gone is not an error', () async {
      await expectLater(repository.delete(draft()), completes);
    });
  });

  group('totals and export', () {
    test('totalBytes counts videos and sidecars together', () async {
      final temp = await fakeTake(contents: '0123456789');
      await repository.adopt(tempVideoPath: temp.path, draft: draft());

      final total = await repository.totalBytes();
      final sidecarSize = await File(
        '${ideasDir().path}/idea_20261209_143052_a7f3.json',
      ).length();

      expect(total, 10 + sidecarSize);
    });

    test('the export bundle carries both halves of every clip', () async {
      await writeVideo('20261209_143052_a7f3');
      await writeVideo('20261210_090000_b1c2');
      await repository.load();

      final bundle = await repository.exportBundle();
      final names = [
        for (final file in bundle) file.uri.pathSegments.last,
      ];

      expect(names, hasLength(4));
      expect(names, contains('idea_20261209_143052_a7f3.mp4'));
      expect(names, contains('idea_20261209_143052_a7f3.json'));
      expect(names, contains('idea_20261210_090000_b1c2.mp4'));
      expect(names, contains('idea_20261210_090000_b1c2.json'));
    });

    test('the bundle leaves out debris and strays', () async {
      await writeVideo('20261209_143052_a7f3');
      await File('${ideasDir().path}/idea_x.json.tmp').writeAsString('x');
      await File('${ideasDir().path}/readme.txt').writeAsString('x');

      final bundle = await repository.exportBundle();

      expect(bundle, hasLength(1));
      expect(bundle.single.path, endsWith('idea_20261209_143052_a7f3.mp4'));
    });
  });

  test('videoFile points at the clip inside the ideas directory', () async {
    final file = await repository.videoFile(draft());

    expect(file.path, '${ideasDir().path}/idea_20261209_143052_a7f3.mp4');
  });
}
