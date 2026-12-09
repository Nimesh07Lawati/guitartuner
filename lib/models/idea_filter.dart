import 'idea_clip.dart';

/// How the library is ordered.
enum IdeaSort {
  newestFirst('Newest'),
  oldestFirst('Oldest'),
  largestFirst('Largest');

  const IdeaSort(this.label);

  final String label;
}

/// The library's search and filter state, and the one place that decides
/// what a query matches.
///
/// Pulled out of the library screen so the matching rules can be tested
/// without building a widget — and so "does this clip match" has a single
/// answer rather than one per call site.
class IdeaFilter {
  final String query;
  final bool favoritesOnly;

  /// Inclusive bounds on tempo, or null for no bound on that end.
  final int? minBpm;
  final int? maxBpm;

  /// Matches [IdeaClip.keyLabel]'s root, e.g. 'A'. Null means any key, and
  /// is not the same as a clip having no key at all.
  final String? rootNote;

  final IdeaSort sort;

  const IdeaFilter({
    this.query = '',
    this.favoritesOnly = false,
    this.minBpm,
    this.maxBpm,
    this.rootNote,
    this.sort = IdeaSort.newestFirst,
  });

  /// Whether anything is narrowing the library down. Drives the "clear
  /// filters" affordance, and tells the empty state whether to say "no
  /// ideas yet" or "nothing matches".
  bool get isNarrowed =>
      query.trim().isNotEmpty ||
      favoritesOnly ||
      minBpm != null ||
      maxBpm != null ||
      rootNote != null;

  IdeaFilter copyWith({
    String? query,
    bool? favoritesOnly,
    int? minBpm,
    int? maxBpm,
    String? rootNote,
    bool clearBpmRange = false,
    bool clearRootNote = false,
    IdeaSort? sort,
  }) {
    return IdeaFilter(
      query: query ?? this.query,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      minBpm: clearBpmRange ? null : (minBpm ?? this.minBpm),
      maxBpm: clearBpmRange ? null : (maxBpm ?? this.maxBpm),
      rootNote: clearRootNote ? null : (rootNote ?? this.rootNote),
      sort: sort ?? this.sort,
    );
  }

  /// Every term in [query] must appear somewhere in the clip.
  ///
  /// All terms rather than any, because narrowing is what a search box is
  /// for: typing a second word should cut the list down, not open it up.
  /// Terms match across the title, the notes, the tags and the key, so
  /// 'minor shuffle' finds a clip titled "shuffle" tagged in A minor.
  bool matches(IdeaClip clip) {
    if (favoritesOnly && !clip.isFavorite) return false;
    if (minBpm != null && clip.bpm < minBpm!) return false;
    if (maxBpm != null && clip.bpm > maxBpm!) return false;

    if (rootNote != null && clip.rootNote?.toLowerCase() != rootNote!.toLowerCase()) {
      return false;
    }

    final terms = query.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((term) => term.isEmpty);
    if (terms.isEmpty) return true;

    final haystack = [
      clip.title,
      clip.notes,
      ...clip.tags,
      clip.keyLabel ?? '',
      clip.tuningMode,
      '${clip.bpm}bpm',
    ].join(' ').toLowerCase();

    return terms.every(haystack.contains);
  }

  /// Filters and orders [clips], leaving the input untouched.
  List<IdeaClip> apply(List<IdeaClip> clips) {
    final result = clips.where(matches).toList();

    switch (sort) {
      case IdeaSort.newestFirst:
        result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case IdeaSort.oldestFirst:
        result.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case IdeaSort.largestFirst:
        // Ties broken by date, so the order is stable rather than however
        // the directory listing happened to come back.
        result.sort((a, b) {
          final bySize = b.sizeBytes.compareTo(a.sizeBytes);
          return bySize != 0 ? bySize : b.createdAt.compareTo(a.createdAt);
        });
    }

    return result;
  }
}
