import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import '../../../models/idea_clip.dart';
import '../../../models/idea_filter.dart';
import '../../../utils/idea_repository.dart';

/// The idea library's state.
///
/// Holds every clip in memory and re-filters on each change. That is the
/// right shape for this: loading is one directory listing plus a small read
/// per clip, a sidecar is well under a kilobyte, and a journal of a few
/// thousand fragments is a few megabytes of JSON. Paging would buy nothing
/// and would make search stop working on what is off screen.
class IdeasController extends ChangeNotifier {
  IdeasController({required IdeaRepository repository})
    : _repository = repository;

  final IdeaRepository _repository;

  IdeaRepository get repository => _repository;

  List<IdeaClip> _all = const [];
  IdeaFilter filter = const IdeaFilter();

  bool isLoading = true;
  String? error;
  String? notice;

  /// Every byte the journal occupies, videos and sidecars together.
  int totalBytes = 0;

  bool _disposed = false;

  /// Nothing has been recorded yet, as opposed to nothing matching the
  /// filter. The two need different empty states and only one of them is
  /// the player's fault.
  bool get isEmpty => _all.isEmpty;

  List<IdeaClip> get visible => filter.apply(_all);

  int get totalCount => _all.length;

  /// The keys that actually appear in the library, for the filter chips.
  /// Offering a chip for a key nothing is tagged with would be a dead end.
  List<String> get availableRoots {
    final roots = <String>{
      for (final clip in _all)
        if (clip.rootNote case final String root) root,
    };
    return roots.toList()..sort();
  }

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();

    try {
      final clips = await _repository.load();
      final bytes = await _repository.totalBytes();
      if (_disposed) return;

      _all = clips;
      totalBytes = bytes;
    } on IdeaStorageException catch (failure) {
      if (_disposed) return;
      error = failure.message;
    } on Object catch (_) {
      if (_disposed) return;
      error = 'Your ideas could not be loaded.';
    }

    isLoading = false;
    _notify();
  }

  void setQuery(String value) {
    filter = filter.copyWith(query: value);
    _notify();
  }

  void toggleFavoritesOnly() {
    filter = filter.copyWith(favoritesOnly: !filter.favoritesOnly);
    _notify();
  }

  void setBpmRange(int? min, int? max) {
    filter = min == null && max == null
        ? filter.copyWith(clearBpmRange: true)
        : filter.copyWith(minBpm: min, maxBpm: max);
    _notify();
  }

  void setRootNote(String? root) {
    filter = root == null
        ? filter.copyWith(clearRootNote: true)
        : filter.copyWith(rootNote: root);
    _notify();
  }

  void setSort(IdeaSort sort) {
    filter = filter.copyWith(sort: sort);
    _notify();
  }

  void clearFilters() {
    filter = IdeaFilter(sort: filter.sort);
    _notify();
  }

  Future<void> toggleFavorite(IdeaClip clip) =>
      replace(clip.copyWith(isFavorite: !clip.isFavorite));

  /// Writes an edited clip through and swaps it into the list.
  ///
  /// The list is updated after the write rather than before, so what is on
  /// screen is what is on disk. An optimistic update would mean a failed
  /// write leaves the library showing an edit that no longer exists
  /// anywhere.
  Future<void> replace(IdeaClip updated) async {
    try {
      await _repository.save(updated);
      if (_disposed) return;

      _all = [
        for (final clip in _all)
          if (clip.id == updated.id) updated else clip,
      ];
    } on IdeaStorageException catch (failure) {
      if (_disposed) return;
      error = failure.message;
    }
    _notify();
  }

  Future<void> delete(IdeaClip clip) async {
    await _repository.delete(clip);
    if (_disposed) return;

    _all = [
      for (final existing in _all)
        if (existing.id != clip.id) existing,
    ];

    totalBytes = (totalBytes - clip.sizeBytes).clamp(0, totalBytes);
    notice = 'Deleted "${clip.title}".';
    _notify();
  }

  /// Hands every video *and* every sidecar to another app.
  ///
  /// Both halves, because the point of this is moving the journal to a new
  /// phone — videos alone would arrive with no tempos, no titles and no
  /// notes. There is no file picker in the app, so the share sheet is the
  /// route out: "Save to Files", Drive, or anything else that takes a pile
  /// of attachments.
  Future<void> exportAll() async {
    if (_all.isEmpty) {
      notice = 'There is nothing to export yet.';
      _notify();
      return;
    }

    try {
      final files = await _repository.exportBundle();
      if (_disposed) return;

      if (files.isEmpty) {
        notice = 'There is nothing to export yet.';
        _notify();
        return;
      }

      await SharePlus.instance.share(
        ShareParams(
          files: [for (final file in files) XFile(file.path)],
          subject: 'Guitar Tools ideas',
          title: 'Export ideas',
        ),
      );
    } on Object catch (_) {
      if (_disposed) return;
      error = 'That export could not be started.';
      _notify();
    }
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
    super.dispose();
  }
}
