import 'dart:io';

import 'package:guitartuner/models/idea_clip.dart';
import 'package:guitartuner/utils/idea_repository.dart';

/// An [IdeaRepository] held in a map, for driving the library screens with
/// no filesystem involved.
class FakeIdeaRepository implements IdeaRepository {
  FakeIdeaRepository([List<IdeaClip> clips = const []]) {
    for (final clip in clips) {
      _clips[clip.id] = clip;
    }
  }

  final Map<String, IdeaClip> _clips = {};

  /// When set, every write throws it, for testing what a screen does with a
  /// storage failure.
  IdeaStorageException? failWrites;

  int loadCount = 0;
  final List<String> saved = [];
  final List<String> deleted = [];

  List<IdeaClip> get clips => _clips.values.toList();

  @override
  Future<List<IdeaClip>> load() async {
    loadCount++;
    return clips;
  }

  @override
  Future<IdeaClip> adopt({
    required String tempVideoPath,
    required IdeaClip draft,
  }) async {
    if (failWrites != null) throw failWrites!;
    _clips[draft.id] = draft;
    saved.add(draft.id);
    return draft;
  }

  @override
  Future<void> save(IdeaClip clip) async {
    if (failWrites != null) throw failWrites!;
    _clips[clip.id] = clip;
    saved.add(clip.id);
  }

  @override
  Future<void> delete(IdeaClip clip) async {
    _clips.remove(clip.id);
    deleted.add(clip.id);
  }

  @override
  Future<File> videoFile(IdeaClip clip) async =>
      File('/fake/ideas/${clip.videoFileName}');

  @override
  Future<int> totalBytes() async =>
      _clips.values.fold<int>(0, (sum, clip) => sum + clip.sizeBytes);

  @override
  Future<List<File>> exportBundle() async => [
    for (final clip in _clips.values) await videoFile(clip),
  ];
}
