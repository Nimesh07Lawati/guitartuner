import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/idea_clip.dart';

/// Raised when storage will not cooperate, with something the screen can
/// actually show the player.
class IdeaStorageException implements Exception {
  /// Shown verbatim in the UI, so it is written for a guitar player rather
  /// than for a log file.
  final String message;

  /// The underlying failure, for a log line.
  final Object? cause;

  /// A take that was recorded but could not be filed, left where the camera
  /// put it. Surfaced rather than deleted: a clip in the wrong place is
  /// recoverable, and a deleted one is not.
  final String? strandedVideoPath;

  const IdeaStorageException(this.message, {this.cause, this.strandedVideoPath});

  @override
  String toString() => 'IdeaStorageException: $message (${cause ?? 'no cause'})';
}

/// Everything the app does to stored ideas.
///
/// An interface rather than a concrete class so the library screens can be
/// built and tested against an in-memory fake, and so moving the journal to
/// `sqflite` later is one new implementation instead of a rewrite.
abstract class IdeaRepository {
  /// Every stored clip, after reconciling the directory against its
  /// sidecars. Unordered — ordering is `IdeaFilter`'s job.
  Future<List<IdeaClip>> load();

  /// Files a just-finished take: moves [tempVideoPath] into storage under
  /// [draft]'s id and writes its sidecar.
  ///
  /// Throws [IdeaStorageException] with [IdeaStorageException.strandedVideoPath]
  /// set if the move fails, so the caller can tell the player where the take
  /// still is instead of losing it.
  Future<IdeaClip> adopt({
    required String tempVideoPath,
    required IdeaClip draft,
  });

  /// Rewrites one clip's sidecar after an edit.
  Future<void> save(IdeaClip clip);

  /// Removes the video and its sidecar. No trash — the confirm dialog is
  /// the only thing standing in front of this.
  Future<void> delete(IdeaClip clip);

  /// The clip's video, whether or not it exists.
  Future<File> videoFile(IdeaClip clip);

  /// Every file the journal occupies, videos and sidecars together.
  Future<int> totalBytes();

  /// Videos *and* sidecars, for handing the whole journal to another app.
  Future<List<File>> exportBundle();
}

/// The journal as files in the app's own documents directory.
///
/// `getApplicationDocumentsDirectory()/ideas/`, which is app-private: no
/// storage permission is needed on any Android version, and clips never
/// appear in the camera roll. That is the point of the feature, and also why
/// the gallery copy exists separately — app-private storage does not survive
/// an uninstall.
class FileIdeaRepository implements IdeaRepository {
  /// Overridden in tests with a temporary directory. Left null in the app so
  /// the real documents directory is resolved on first use.
  final Directory? _rootOverride;

  FileIdeaRepository({Directory? root}) : _rootOverride = root;

  static const String directoryName = 'ideas';

  /// Written next to the sidecar and renamed over it, so a sidecar is never
  /// seen half-written. Any left behind are debris from a kill mid-write and
  /// are swept on load.
  static const String _tempSuffix = '.tmp';

  Directory? _resolved;

  Future<Directory> _root() async {
    final existing = _resolved;
    if (existing != null) return existing;

    final Directory directory;

    try {
      final base = _rootOverride ?? await getApplicationDocumentsDirectory();
      directory = Directory('${base.path}/$directoryName');
    } on Object catch (error) {
      throw IdeaStorageException(
        'Could not find where your ideas are kept.',
        cause: error,
      );
    }

    try {
      await directory.create(recursive: true);
    } on Object catch (error) {
      // Not just FileSystemException: resolving the documents directory is
      // a platform call, and a platform call can fail in ways that are not
      // filesystem errors at all. Whatever went wrong, the answer is the
      // same — say so, rather than let it escape as an unhandled error and
      // take the screen down.
      throw IdeaStorageException(
        'Could not open the folder your ideas are kept in.',
        cause: error,
      );
    }

    return _resolved = directory;
  }

  @override
  Future<File> videoFile(IdeaClip clip) async =>
      File('${(await _root()).path}/${clip.videoFileName}');

  static File _sidecarFile(String id, Directory root) =>
      File('${root.path}/idea_$id.json');

  /// Lists the directory and makes the two halves agree.
  ///
  /// Both halves of a clip are written separately, and the app can be killed
  /// between them, so neither file can be assumed to imply the other:
  ///
  /// * a video with no sidecar is a take that was recorded but never filed —
  ///   adopted with defaults, its date read out of its filename, and given
  ///   the sidecar it should have had,
  /// * a sidecar with no video describes a clip that is gone, and is pruned.
  ///
  /// A sidecar that exists but will not parse is *not* pruned. Its video is
  /// still there and still playable, so it is re-adopted with defaults in
  /// place of throwing the recording away over unreadable tags.
  @override
  Future<List<IdeaClip>> load() async {
    final root = await _root();

    final videos = <String, File>{};
    final sidecars = <String, File>{};

    await for (final entity in root.list(followLinks: false)) {
      if (entity is! File) continue;

      final name = entity.uri.pathSegments.last;

      if (name.endsWith(_tempSuffix)) {
        await _deleteQuietly(entity);
        continue;
      }

      final id = _idFromFileName(name);
      if (id == null) continue;

      if (name.endsWith('.mp4')) {
        videos[id] = entity;
      } else if (name.endsWith('.json')) {
        sidecars[id] = entity;
      }
    }

    // Sidecars whose video is gone.
    for (final orphan in sidecars.keys.toSet().difference(videos.keys.toSet())) {
      await _deleteQuietly(sidecars[orphan]!);
    }

    final clips = <IdeaClip>[];

    for (final entry in videos.entries) {
      final id = entry.key;
      final sizeBytes = await _sizeOf(entry.value);

      IdeaClip? clip;
      final sidecar = sidecars[id];

      if (sidecar != null) {
        clip = await _readSidecar(sidecar, id);
      }

      if (clip == null) {
        clip = _defaultClipFor(id);
        // Give the recovered clip the sidecar it never got, so the next
        // load is an ordinary one and an edit has somewhere to go.
        await _writeSidecarQuietly(clip, root);
      }

      clips.add(clip.copyWith(sizeBytes: sizeBytes));
    }

    return clips;
  }

  /// What a clip looks like when only its video survived.
  ///
  /// The duration is left at zero rather than guessed — the player reads it
  /// off the video when the clip is opened, and a made-up number would be
  /// worse than an obviously absent one.
  static IdeaClip _defaultClipFor(String id) {
    final createdAt = IdeaClip.idToDate(id) ?? DateTime.now();
    return IdeaClip(
      id: id,
      createdAt: createdAt,
      durationMs: 0,
      title: IdeaClip.defaultTitleFor(createdAt),
      notes: 'Recovered after the app closed before this take was filed.',
      bpm: 120,
      timeSignature: 4,
      metronomeOn: false,
      tuningMode: 'Standard',
    );
  }

  Future<IdeaClip?> _readSidecar(File file, String id) async {
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      return IdeaClip.fromJson(decoded, fallbackId: id);
    } on Object {
      // Unreadable, truncated, or hand-edited into nonsense. The caller
      // falls back to defaults rather than dropping a playable clip.
      return null;
    }
  }

  @override
  Future<IdeaClip> adopt({
    required String tempVideoPath,
    required IdeaClip draft,
  }) async {
    final root = await _root();
    final destination = File('${root.path}/${draft.videoFileName}');
    final source = File(tempVideoPath);

    try {
      await _move(source, destination);
    } on Object catch (error) {
      throw IdeaStorageException(
        'The take was recorded but could not be saved to your ideas.',
        cause: error,
        strandedVideoPath: tempVideoPath,
      );
    }

    final filed = draft.copyWith(sizeBytes: await _sizeOf(destination));

    try {
      await _writeSidecar(filed, root);
    } on Object catch (error) {
      // The video is safely in place; only its tags failed. Losing the
      // metadata is survivable — the next load adopts it with defaults —
      // and deleting the recording over it would not be.
      throw IdeaStorageException(
        'The clip was saved, but its tempo and notes could not be written.',
        cause: error,
      );
    }

    return filed;
  }

  /// Rename where possible, copy where not.
  ///
  /// `stopVideoRecording` hands back a file in the OS cache, which is
  /// usually on the same filesystem as the documents directory — in which
  /// case a rename is instant and atomic. It is not guaranteed to be,
  /// though, and a cross-device rename throws, so the copy is the fallback
  /// rather than the default.
  static Future<void> _move(File source, File destination) async {
    try {
      await source.rename(destination.path);
      return;
    } on FileSystemException {
      // Fall through to copy.
    }

    await source.copy(destination.path);
    await _deleteQuietly(source);
  }

  @override
  Future<void> save(IdeaClip clip) async {
    final root = await _root();
    try {
      await _writeSidecar(clip, root);
    } on Object catch (error) {
      throw IdeaStorageException(
        'That change could not be saved.',
        cause: error,
      );
    }
  }

  /// Writes the sidecar to a temporary file and renames it into place.
  ///
  /// The rename is the atomic step: a reader either sees the previous
  /// sidecar or the new one, never a half-written file. Writing in place
  /// would make every interrupted write a corrupt clip.
  Future<void> _writeSidecar(IdeaClip clip, Directory root) async {
    final target = _sidecarFile(clip.id, root);
    final temp = File('${target.path}$_tempSuffix');

    await temp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(clip.toJson()),
      flush: true,
    );
    await temp.rename(target.path);
  }

  Future<void> _writeSidecarQuietly(IdeaClip clip, Directory root) async {
    try {
      await _writeSidecar(clip, root);
    } on Object {
      // Recovery is best-effort: the clip is still returned and still
      // playable, it just stays unfiled until a write succeeds.
    }
  }

  @override
  Future<void> delete(IdeaClip clip) async {
    final root = await _root();
    await _deleteQuietly(File('${root.path}/${clip.videoFileName}'));
    await _deleteQuietly(_sidecarFile(clip.id, root));
  }

  @override
  Future<int> totalBytes() async {
    final root = await _root();
    var total = 0;

    await for (final entity in root.list(followLinks: false)) {
      if (entity is File) total += await _sizeOf(entity);
    }

    return total;
  }

  @override
  Future<List<File>> exportBundle() async {
    final root = await _root();
    final files = <File>[];

    await for (final entity in root.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      if (name.endsWith(_tempSuffix)) continue;
      if (_idFromFileName(name) == null) continue;
      files.add(entity);
    }

    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  /// `idea_20261209_143052_a7f3.mp4` -> `20261209_143052_a7f3`.
  ///
  /// Returns null for anything that is not one of ours, so a stray file
  /// dropped in the directory is ignored rather than half-adopted.
  static String? _idFromFileName(String name) {
    final match = RegExp(r'^idea_(\d{8}_\d{6}_[0-9a-f]{4})\.(mp4|json)$')
        .firstMatch(name);
    return match?.group(1);
  }

  static Future<int> _sizeOf(File file) async {
    try {
      return await file.length();
    } on FileSystemException {
      return 0;
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // Already gone, or held open by the player. Either way there is
      // nothing useful to say about it.
    }
  }
}
