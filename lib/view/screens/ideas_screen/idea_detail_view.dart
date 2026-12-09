import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../models/idea_clip.dart';
import '../../../models/note_name.dart';
import '../../../models/tuning_mode.dart';
import '../../../utils/display_format.dart';
import '../../../utils/idea_repository.dart';
import 'idea_detail_controller.dart';

/// One idea, open for playback and editing.
///
/// Pops `true` when anything changed, so the library behind it knows to
/// reload rather than guess.
class IdeaDetailScreen extends StatefulWidget {
  const IdeaDetailScreen({
    super.key,
    required this.clip,
    required this.repository,
  });

  final IdeaClip clip;
  final IdeaRepository repository;

  @override
  State<IdeaDetailScreen> createState() => _IdeaDetailScreenState();
}

class _IdeaDetailScreenState extends State<IdeaDetailScreen> {
  late final IdeaDetailController controller;
  late final TextEditingController _title;
  late final TextEditingController _notes;
  final TextEditingController _tag = TextEditingController();

  @override
  void initState() {
    super.initState();
    controller = IdeaDetailController(
      clip: widget.clip,
      repository: widget.repository,
    );
    _title = TextEditingController(text: widget.clip.title);
    _notes = TextEditingController(text: widget.clip.notes);
    controller.open();
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _tag.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        _handleMessages(context);
        _closeIfDeleted(context);

        final clip = controller.clip;

        // The system back gesture would otherwise pop with a null result
        // and the library behind this screen would not know to reload. This
        // intercepts it and pops with the same answer the back button gives.
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) Navigator.pop(context, controller.isDirty);
          },
          child: Scaffold(
            backgroundColor: const Color(0xFF141414),
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              foregroundColor: Colors.white,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () =>
                    Navigator.pop(context, controller.isDirty),
              ),
              title: const Text(
                'Idea',
                style: TextStyle(
                  fontWeight: FontWeight.w300,
                  letterSpacing: 1.5,
                ),
              ),
              centerTitle: true,
              actions: [
                IconButton(
                  tooltip: clip.isFavorite
                      ? 'Remove from favourites'
                      : 'Add to favourites',
                  onPressed: controller.toggleFavorite,
                  icon: Icon(
                    clip.isFavorite ? Icons.star : Icons.star_border,
                    color: clip.isFavorite
                        ? const Color(0xFFF27121)
                        : Colors.white70,
                  ),
                ),
                PopupMenuButton<String>(
                  color: const Color(0xFF2A2A2A),
                  onSelected: (action) => _runAction(context, action),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'share', child: Text('Share')),
                    PopupMenuItem(
                      value: 'gallery',
                      child: Text('Save to gallery'),
                    ),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  _Player(controller: controller),
                  const SizedBox(height: 16),
                  _ContextGrid(clip: clip),
                  const SizedBox(height: 20),
                  _titleField(),
                  const SizedBox(height: 16),
                  _keyRow(clip),
                  const SizedBox(height: 16),
                  _tuningRow(clip),
                  const SizedBox(height: 20),
                  _notesField(),
                  const SizedBox(height: 20),
                  _tagsSection(clip),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _titleField() {
    return _Labelled(
      label: 'Title',
      child: TextField(
        controller: _title,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        textInputAction: TextInputAction.done,
        decoration: _fieldDecoration('Name this idea'),
        // Written through on the way out of the field rather than on every
        // keystroke: one sidecar write per edit instead of one per letter.
        onEditingComplete: () {
          FocusScope.of(context).unfocus();
          controller.setTitle(_title.text);
        },
        onTapOutside: (_) {
          FocusScope.of(context).unfocus();
          controller.setTitle(_title.text);
        },
      ),
    );
  }

  Widget _notesField() {
    return _Labelled(
      label: 'Notes',
      child: TextField(
        controller: _notes,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        maxLines: 5,
        minLines: 3,
        decoration: _fieldDecoration(
          'What were you going for? What comes next?',
        ),
        onTapOutside: (_) {
          FocusScope.of(context).unfocus();
          controller.setNotes(_notes.text);
        },
      ),
    );
  }

  Widget _keyRow(IdeaClip clip) {
    return _Labelled(
      label: 'Key',
      child: Row(
        children: [
          Expanded(
            child: _Dropdown<String?>(
              value: clip.rootNote,
              hint: 'Root',
              items: [
                const DropdownMenuItem(value: null, child: Text('Unset')),
                for (final note in _rootNotes)
                  DropdownMenuItem(value: note, child: Text(note)),
              ],
              onChanged: (root) => controller.setKey(
                rootNote: root,
                scaleFamily: clip.scaleFamily,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Dropdown<String>(
              value: clip.scaleFamily?.isEmpty ?? true
                  ? _scaleFamilies.first
                  : clip.scaleFamily!,
              hint: 'Scale',
              // Pointless until there is a root to qualify, and a scale with
              // no root is not a key.
              onChanged: clip.rootNote == null
                  ? null
                  : (family) => controller.setKey(
                        rootNote: clip.rootNote,
                        scaleFamily: family,
                      ),
              items: [
                for (final family in _scaleFamilies)
                  DropdownMenuItem(
                    value: family,
                    child: Text(family.isEmpty ? 'Unset' : family),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tuningRow(IdeaClip clip) {
    final names = [
      for (final mode in TuningMode.allModes) mode.name,
      // Whatever the clip says, even if the app has since dropped that
      // tuning — a stored value must never vanish because it is not in a
      // list any more.
      if (!TuningMode.allModes.any((mode) => mode.name == clip.tuningMode))
        clip.tuningMode,
    ];

    return _Labelled(
      label: 'Tuning',
      child: _Dropdown<String>(
        value: clip.tuningMode,
        hint: 'Tuning',
        items: [
          for (final name in names)
            DropdownMenuItem(value: name, child: Text(name)),
        ],
        onChanged: (name) {
          if (name != null) controller.setTuningMode(name);
        },
      ),
    );
  }

  Widget _tagsSection(IdeaClip clip) {
    return _Labelled(
      label: 'Tags',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (clip.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final tag in clip.tags)
                    Chip(
                      label: Text(tag),
                      labelStyle: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                      backgroundColor: const Color(0xFF2A2A2A),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                      deleteIconColor: Colors.white54,
                      onDeleted: () => controller.removeTag(tag),
                    ),
                ],
              ),
            ),
          TextField(
            controller: _tag,
            style: const TextStyle(color: Colors.white, fontSize: 15),
            textInputAction: TextInputAction.done,
            decoration: _fieldDecoration('Add a tag').copyWith(
              suffixIcon: IconButton(
                icon: const Icon(Icons.add, color: Color(0xFFF27121)),
                onPressed: _submitTag,
              ),
            ),
            onSubmitted: (_) => _submitTag(),
          ),
        ],
      ),
    );
  }

  void _submitTag() {
    controller.addTag(_tag.text);
    _tag.clear();
  }

  Future<void> _runAction(BuildContext context, String action) async {
    switch (action) {
      case 'share':
        await controller.share();
      case 'gallery':
        await controller.exportToGallery();
      case 'delete':
        if (await _confirmDelete(context)) await controller.delete();
    }
  }

  /// There is no trash, so this dialog is the only thing between a tap and
  /// a clip being gone. It says so.
  Future<bool> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: const Text(
          'Delete this idea?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'The clip and its notes are removed for good. Any copy already in '
          'your gallery is left alone.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'Keep',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: Color(0xFFE94057)),
            ),
          ),
        ],
      ),
    );

    return confirmed ?? false;
  }

  void _closeIfDeleted(BuildContext context) {
    if (!controller.isDeleted) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, true);
    });
  }

  void _handleMessages(BuildContext context) {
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

  static InputDecoration _fieldDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Colors.white38, fontSize: 14),
    filled: true,
    fillColor: const Color(0xFF1E1E1E),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );

  /// Spelled with 'b' and '#' rather than the typographic signs, matching
  /// [NoteName] — Roboto has no glyph for either, so they come out as empty
  /// boxes on a lot of Android phones.
  static const List<String> _rootNotes = [
    'C', 'C#', 'Db', 'D', 'D#', 'Eb', 'E', 'F', 'F#', 'Gb',
    'G', 'G#', 'Ab', 'A', 'A#', 'Bb', 'B',
  ];

  static const List<String> _scaleFamilies = [
    '',
    'major',
    'minor',
    'major pentatonic',
    'minor pentatonic',
    'blues',
    'dorian',
    'mixolydian',
  ];
}

/// Playback, with the controls the app's own dark UI calls for rather than
/// the platform's.
class _Player extends StatelessWidget {
  const _Player({required this.controller});

  final IdeaDetailController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.isPreparing) {
      return const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(
          child: CircularProgressIndicator(color: Color(0xFFF27121)),
        ),
      );
    }

    final player = controller.player;

    if (player == null) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            const Icon(Icons.videocam_off, color: Colors.orange, size: 32),
            const SizedBox(height: 12),
            Text(
              controller.playbackError ?? 'This clip cannot be played.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: player.value.aspectRatio,
            child: Stack(
              alignment: Alignment.center,
              children: [
                VideoPlayer(player),
                // Rebuilt from the player's own notifier, so the position
                // bar and the play icon follow playback without this whole
                // screen rebuilding thirty times a second.
                ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: player,
                  builder: (_, value, __) => GestureDetector(
                    onTap: controller.togglePlayback,
                    child: AnimatedOpacity(
                      opacity: value.isPlaying ? 0 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.25),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.play_arrow,
                          size: 56,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<VideoPlayerValue>(
          valueListenable: player,
          builder: (_, value, __) => Row(
            children: [
              IconButton(
                onPressed: controller.togglePlayback,
                icon: Icon(
                  value.isPlaying ? Icons.pause : Icons.play_arrow,
                  color: const Color(0xFFF27121),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    activeTrackColor: const Color(0xFFF27121),
                    inactiveTrackColor: Colors.white24,
                    thumbColor: const Color(0xFFF27121),
                    overlayShape: SliderComponentShape.noOverlay,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                  ),
                  child: Slider(
                    value: _clamp(value.position, value.duration),
                    max: value.duration.inMilliseconds
                        .clamp(1, 1 << 31)
                        .toDouble(),
                    onChanged: (position) => controller.seekTo(
                      Duration(milliseconds: position.round()),
                    ),
                  ),
                ),
              ),
              Text(
                '${formatClipDuration(value.position)} / '
                '${formatClipDuration(value.duration)}',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
        if (controller.clip.musicStartOffsetMs > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: controller.skipCountIn,
              icon: const Icon(Icons.skip_next, size: 18),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFF27121),
              ),
              label: Text(
                'Music starts at '
                '${formatClipDuration(controller.clip.musicStart)}',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ),
      ],
    );
  }

  static double _clamp(Duration position, Duration duration) {
    final max = duration.inMilliseconds;
    if (max <= 0) return 0;
    return position.inMilliseconds.clamp(0, max).toDouble();
  }
}

/// The context the camera roll could never have held.
class _ContextGrid extends StatelessWidget {
  const _ContextGrid({required this.clip});

  final IdeaClip clip;

  @override
  Widget build(BuildContext context) {
    final facts = <({String label, String value})>[
      (label: 'Tempo', value: '${clip.bpm} bpm'),
      (label: 'Time', value: '${clip.timeSignature}/4'),
      (label: 'Recorded', value: formatClipDate(clip.createdAt)),
      if (clip.durationMs > 0)
        (label: 'Length', value: formatClipDuration(clip.duration)),
      if (clip.sizeBytes > 0)
        (label: 'Size', value: formatBytes(clip.sizeBytes)),
      (
        label: 'Click',
        value: clip.metronomeOn
            ? '${clip.beatOffsetsMs.length} beats recorded'
            : 'Off',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Wrap(
        spacing: 24,
        runSpacing: 14,
        children: [
          for (final fact in facts)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fact.label.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 10,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  fact.value,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 11,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    required this.value,
    required this.items,
    required this.onChanged,
    required this.hint,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          items: items,
          onChanged: onChanged,
          isExpanded: true,
          hint: Text(hint, style: const TextStyle(color: Colors.white38)),
          dropdownColor: const Color(0xFF2A2A2A),
          style: const TextStyle(color: Colors.white, fontSize: 14),
          icon: const Icon(Icons.arrow_drop_down, color: Color(0xFFF27121)),
        ),
      ),
    );
  }
}
