import 'package:flutter/material.dart';

import '../../../models/idea_clip.dart';
import '../../../models/idea_filter.dart';
import '../../../utils/display_format.dart';
import '../../../utils/idea_repository.dart';
import '../../widgets/ideas_page_widget/idea_card.dart';
import 'idea_detail_view.dart';
import 'ideas_controller.dart';

/// The idea library.
///
/// Takes its repository rather than building one, so a widget test can drive
/// the whole screen against an in-memory fake.
class IdeasScreen extends StatefulWidget {
  const IdeasScreen({super.key, this.repository});

  /// Left null in the app, where the real file-backed journal is used.
  final IdeaRepository? repository;

  @override
  State<IdeasScreen> createState() => _IdeasScreenState();
}

class _IdeasScreenState extends State<IdeasScreen> {
  late final IdeasController controller;
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    controller = IdeasController(
      repository: widget.repository ?? FileIdeaRepository(),
    );
    controller.load();
  }

  @override
  void dispose() {
    _search.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        _showMessages(context);

        return Scaffold(
          backgroundColor: const Color(0xFF141414),
          appBar: AppBar(
            title: const Text(
              'My Ideas',
              style: TextStyle(fontWeight: FontWeight.w300, letterSpacing: 1.5),
            ),
            centerTitle: true,
            backgroundColor: Colors.transparent,
            elevation: 0,
            foregroundColor: Colors.white,
            actions: [
              PopupMenuButton<IdeaSort>(
                icon: const Icon(Icons.sort),
                tooltip: 'Sort',
                color: const Color(0xFF2A2A2A),
                initialValue: controller.filter.sort,
                onSelected: controller.setSort,
                itemBuilder: (_) => [
                  for (final sort in IdeaSort.values)
                    PopupMenuItem(value: sort, child: Text(sort.label)),
                ],
              ),
              IconButton(
                onPressed: controller.isEmpty ? null : controller.exportAll,
                tooltip: 'Export all',
                icon: const Icon(Icons.ios_share),
              ),
            ],
          ),
          body: SafeArea(child: _body()),
        );
      },
    );
  }

  Widget _body() {
    if (controller.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFF27121)),
      );
    }

    if (controller.isEmpty) return const _NothingRecordedYet();

    final visible = controller.visible;

    return Column(
      children: [
        _SearchField(
          controller: _search,
          onChanged: controller.setQuery,
        ),
        _FilterBar(controller: controller),
        _StorageLine(
          shown: visible.length,
          total: controller.totalCount,
          bytes: controller.totalBytes,
        ),
        Expanded(
          child: visible.isEmpty
              ? _NothingMatches(onClear: controller.clearFilters)
              : RefreshIndicator(
                  color: const Color(0xFFF27121),
                  backgroundColor: const Color(0xFF1E1E1E),
                  onRefresh: controller.load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: visible.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final clip = visible[index];
                      return IdeaCard(
                        clip: clip,
                        onTap: () => _open(clip),
                        onToggleFavorite: () =>
                            controller.toggleFavorite(clip),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _open(IdeaClip clip) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => IdeaDetailScreen(
          clip: clip,
          repository: controller.repository,
        ),
      ),
    );

    // Reload rather than patch. The detail screen can rename, retag,
    // favourite, delete and fill in a missing duration, and a reload is one
    // directory listing — cheaper than keeping two copies of the truth in
    // step.
    if (changed == true && mounted) await controller.load();
  }

  /// Surfaces a message once, after the frame that produced it.
  ///
  /// Showing a snack bar during `build` throws, and this is called from
  /// inside an [AnimatedBuilder] — hence the post-frame callback and the
  /// clear immediately after, so the same message cannot be shown twice by
  /// the next unrelated rebuild.
  void _showMessages(BuildContext context) {
    final message = controller.error ?? controller.notice;
    if (message == null) return;

    final isError = controller.error != null;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller.dismissMessage();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? const Color(0xFFE94057)
              : const Color(0xFF2A2A2A),
        ),
      );
    });
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: 'Search titles, notes, tags',
          hintStyle: const TextStyle(color: Colors.white38),
          prefixIcon: const Icon(Icons.search, color: Colors.white38),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close, color: Colors.white38),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
          filled: true,
          fillColor: const Color(0xFF1E1E1E),
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(30),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

/// Favourites, tempo bands and keys, as one scrolling row of chips.
class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.controller});

  final IdeasController controller;

  /// Bands rather than a slider. "Something slow" is the actual thought
  /// when hunting for a fragment; 94 to 112 bpm is not.
  static const List<({String label, int? min, int? max})> _bands = [
    (label: 'Slow', min: null, max: 90),
    (label: 'Mid', min: 91, max: 130),
    (label: 'Fast', min: 131, max: null),
  ];

  @override
  Widget build(BuildContext context) {
    final filter = controller.filter;

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _Pill(
            label: 'Favourites',
            icon: Icons.star,
            selected: filter.favoritesOnly,
            onTap: controller.toggleFavoritesOnly,
          ),
          for (final band in _bands)
            _Pill(
              label: band.label,
              selected:
                  filter.minBpm == band.min && filter.maxBpm == band.max,
              onTap: () {
                final alreadyOn =
                    filter.minBpm == band.min && filter.maxBpm == band.max;
                controller.setBpmRange(
                  alreadyOn ? null : band.min,
                  alreadyOn ? null : band.max,
                );
              },
            ),
          for (final root in controller.availableRoots)
            _Pill(
              label: root,
              selected: filter.rootNote == root,
              onTap: () => controller.setRootNote(
                filter.rootNote == root ? null : root,
              ),
            ),
          if (filter.isNarrowed)
            _Pill(
              label: 'Clear',
              icon: Icons.close,
              selected: false,
              onTap: controller.clearFilters,
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFF27121);

    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
      child: Material(
        color: selected
            ? accent.withValues(alpha: 0.2)
            : const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected
                    ? accent.withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 14,
                    color: selected ? accent : Colors.white54,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? accent : Colors.white70,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StorageLine extends StatelessWidget {
  const _StorageLine({
    required this.shown,
    required this.total,
    required this.bytes,
  });

  final int shown;
  final int total;
  final int bytes;

  @override
  Widget build(BuildContext context) {
    final count = shown == total
        ? '$total ${total == 1 ? 'idea' : 'ideas'}'
        : '$shown of $total';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
      child: Row(
        children: [
          Text(
            count,
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
          const Spacer(),
          Text(
            formatBytes(bytes),
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _NothingRecordedYet extends StatelessWidget {
  const _NothingRecordedYet();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.video_library_outlined,
              size: 64,
              color: Color(0xFFF27121),
            ),
            const SizedBox(height: 20),
            const Text(
              'No ideas yet',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Record a riff and it lands here with its tempo, time '
              'signature and tuning already attached.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade400, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

class _NothingMatches extends StatelessWidget {
  const _NothingMatches({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Nothing matches',
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: onClear,
            child: const Text(
              'Clear filters',
              style: TextStyle(color: Color(0xFFF27121)),
            ),
          ),
        ],
      ),
    );
  }
}
