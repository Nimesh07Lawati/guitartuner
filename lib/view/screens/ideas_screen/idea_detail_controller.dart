
import 'package:flutter/foundation.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../../models/idea_clip.dart';
import '../../../utils/gallery_exporter.dart';
import '../../../utils/idea_repository.dart';

/// One clip, open: playback plus everything editable about it.
///
/// Edits are written through to the sidecar as they are made rather than
/// gathered behind a Save button. A journal entry is a few words and a
/// couple of tags, and an unsaved-changes dialog on something that small is
/// a worse outcome than the write itself.
class IdeaDetailController extends ChangeNotifier {
  IdeaDetailController({
    required IdeaClip clip,
    required IdeaRepository repository,
    GalleryExporter exporter = const GalleryExporter(),
  }) : _clip = clip,
       _repository = repository,
       _exporter = exporter;

  final IdeaRepository _repository;
  final GalleryExporter _exporter;

  IdeaClip _clip;
  IdeaClip get clip => _clip;

  VideoPlayerController? _player;
  VideoPlayerController? get player => _player;

  bool isPreparing = true;

  /// The video could not be opened. The metadata is still shown and still
  /// editable — a clip whose file is unplayable is not a clip whose notes
  /// should become unreachable.
  String? playbackError;

  String? error;
  String? notice;

  /// Set when something changed that the library behind this screen needs
  /// to pick up, so it can reload instead of guessing.
  bool isDirty = false;

  /// Set when the clip no longer exists, so the library knows to drop it
  /// and this screen knows to close.
  bool isDeleted = false;

  bool _disposed = false;

  Future<void> open() async {
    final file = await _repository.videoFile(_clip);

    if (!await file.exists()) {
      if (_disposed) return;
      isPreparing = false;
      playbackError = 'This clip\'s video file is missing.';
      _notify();
      return;
    }

    final player = VideoPlayerController.file(file);

    try {
      await player.initialize();
    } on Object catch (_) {
      await player.dispose();
      if (_disposed) return;
      isPreparing = false;
      playbackError = 'This clip could not be played.';
      _notify();
      return;
    }

    if (_disposed) {
      await player.dispose();
      return;
    }

    _player = player;
    isPreparing = false;
    _notify();

    await _adoptMeasuredDuration(player.value.duration);
  }

  /// Fills in the duration of a clip that was recovered without one.
  ///
  /// A take whose sidecar never got written is adopted with a duration of
  /// zero, because guessing one would be worse than an obviously absent
  /// number. Opening it is the first moment anything actually knows how
  /// long it is, so that is where the gap gets closed.
  Future<void> _adoptMeasuredDuration(Duration measured) async {
    if (_clip.durationMs != 0 || measured == Duration.zero) return;

    await _write(_clip.copyWith(durationMs: measured.inMilliseconds));
  }

  Future<void> togglePlayback() async {
    final player = _player;
    if (player == null) return;

    if (player.value.isPlaying) {
      await player.pause();
    } else {
      // Replay from the top rather than sitting at the end doing nothing.
      if (player.value.position >= player.value.duration) {
        await player.seekTo(Duration.zero);
      }
      await player.play();
    }
    _notify();
  }

  Future<void> seekTo(Duration position) async {
    await _player?.seekTo(position);
    _notify();
  }

  /// Jumps to where the music starts, skipping the count-in.
  ///
  /// The count-in is left in the recording on purpose — hearing the tempo
  /// counted is useful — but once you know the riff you do not need it
  /// again.
  Future<void> skipCountIn() async {
    if (_clip.musicStartOffsetMs <= 0) return;
    await seekTo(_clip.musicStart);
  }

  Future<void> setTitle(String value) {
    final trimmed = value.trim();
    return _write(
      _clip.copyWith(
        title: trimmed.isEmpty
            ? IdeaClip.defaultTitleFor(_clip.createdAt)
            : trimmed,
      ),
    );
  }

  Future<void> setNotes(String value) => _write(_clip.copyWith(notes: value));

  Future<void> setTuningMode(String value) =>
      _write(_clip.copyWith(tuningMode: value));

  Future<void> setKey({String? rootNote, String? scaleFamily}) {
    if (rootNote == null) return _write(_clip.copyWith(clearKey: true));
    return _write(
      _clip.copyWith(rootNote: rootNote, scaleFamily: scaleFamily ?? ''),
    );
  }

  Future<void> addTag(String tag) {
    final trimmed = tag.trim();
    if (trimmed.isEmpty) return Future.value();

    final existing = _clip.tags.map((t) => t.toLowerCase());
    if (existing.contains(trimmed.toLowerCase())) return Future.value();

    return _write(_clip.copyWith(tags: [..._clip.tags, trimmed]));
  }

  Future<void> removeTag(String tag) => _write(
    _clip.copyWith(tags: [
      for (final existing in _clip.tags)
        if (existing != tag) existing,
    ]),
  );

  Future<void> toggleFavorite() =>
      _write(_clip.copyWith(isFavorite: !_clip.isFavorite));

  Future<void> _write(IdeaClip updated) async {
    try {
      await _repository.save(updated);
      if (_disposed) return;
      _clip = updated;
      isDirty = true;
    } on IdeaStorageException catch (failure) {
      if (_disposed) return;
      error = failure.message;
    }
    _notify();
  }

  Future<void> share() async {
    try {
      final file = await _repository.videoFile(_clip);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          // The stored name is `idea_<id>.mp4`, which means nothing to
          // whoever receives it. This is the same descriptive name the
          // gallery copy gets.
          fileNameOverrides: [_clip.galleryFileName],
          text: _shareCaption(),
        ),
      );
    } on Object catch (_) {
      if (_disposed) return;
      error = 'That could not be shared.';
      _notify();
    }
  }

  /// The context the clip would otherwise arrive without.
  String _shareCaption() {
    final parts = <String>[
      _clip.title,
      '${_clip.bpm} bpm',
      '${_clip.timeSignature}/4',
      if (_clip.keyLabel case final String key) key,
      _clip.tuningMode,
    ];
    return parts.join(' · ');
  }

  Future<void> exportToGallery() async {
    try {
      if (!await _exporter.hasPermission() &&
          !await _exporter.requestPermission()) {
        if (_disposed) return;
        error = 'Saving to your gallery needs access to your photos.';
        _notify();
        return;
      }

      await _exporter.export(_clip, await _repository.videoFile(_clip));
      if (_disposed) return;
      notice = 'Copied to your ${GalleryExporter.albumName} album.';
    } on GalException catch (_) {
      if (_disposed) return;
      error = 'The gallery copy could not be written.';
    } on Object catch (_) {
      if (_disposed) return;
      error = 'The gallery copy could not be written.';
    }
    _notify();
  }

  /// Removes the video and the sidecar. There is no trash to recover it
  /// from — the confirm dialog in front of this is the only safeguard.
  Future<void> delete() async {
    // Stopped first: on both platforms the player holds the file open, and
    // deleting underneath it is how you get a decoder error instead of a
    // closed screen.
    await _player?.pause();

    try {
      await _repository.delete(_clip);
      if (_disposed) return;
      isDeleted = true;
      isDirty = true;
    } on IdeaStorageException catch (failure) {
      if (_disposed) return;
      error = failure.message;
    }
    _notify();
  }

  void dismissMessage() {
    error = null;
    notice = null;
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _player?.dispose();
    super.dispose();
  }
}

