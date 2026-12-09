import 'package:flutter/material.dart';

import '../../../models/idea_clip.dart';
import '../../../utils/display_format.dart';

/// One clip in the library.
///
/// There is deliberately no video thumbnail. A frame grabbed off a clip
/// filmed in a bedroom is a dark blur that tells you nothing, whereas the
/// tempo and the key are exactly what you are scanning for when you go
/// looking for a fragment weeks later — so the tempo *is* the artwork.
class IdeaCard extends StatelessWidget {
  final IdeaClip clip;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;

  const IdeaCard({
    super.key,
    required this.clip,
    required this.onTap,
    required this.onToggleFavorite,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1E1E1E),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            _TempoBlock(clip: clip),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      clip.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _subtitle(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                    if (clip.keyLabel != null || clip.tags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _Chips(clip: clip),
                    ],
                  ],
                ),
              ),
            ),
            IconButton(
              onPressed: onToggleFavorite,
              tooltip: clip.isFavorite
                  ? 'Remove from favourites'
                  : 'Add to favourites',
              icon: Icon(
                clip.isFavorite ? Icons.star : Icons.star_border,
                color: clip.isFavorite
                    ? const Color(0xFFF27121)
                    : Colors.white38,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _subtitle() {
    final parts = <String>[
      formatClipDate(clip.createdAt),
      // A recovered clip has no duration yet; showing '0:00' would be a
      // lie, so the field is simply left out until it is known.
      if (clip.durationMs > 0) formatClipDuration(clip.duration),
      if (clip.sizeBytes > 0) formatBytes(clip.sizeBytes),
    ];
    return parts.join(' · ');
  }
}

/// The tempo, as the card's cover art.
class _TempoBlock extends StatelessWidget {
  const _TempoBlock({required this.clip});

  final IdeaClip clip;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF8A2387),
            Color(0xFFF27121),
            Color(0xFFE94057),
          ],
          stops: [0.0, 0.5, 1.0],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '${clip.bpm}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
              height: 1,
            ),
          ),
          const Text(
            'BPM',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${clip.timeSignature}/4',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
          if (!clip.metronomeOn)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Icon(Icons.volume_off, size: 12, color: Colors.white70),
            ),
        ],
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({required this.clip});

  final IdeaClip clip;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (clip.keyLabel case final String key)
          _Chip(label: key, accent: true),
        // Two tags, then a count. A card that grows with however many tags
        // somebody added would break the list's rhythm.
        for (final tag in clip.tags.take(2)) _Chip(label: tag),
        if (clip.tags.length > 2) _Chip(label: '+${clip.tags.length - 2}'),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, this.accent = false});

  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent
            ? const Color(0xFFF27121).withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accent
              ? const Color(0xFFF27121).withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.12),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: accent ? const Color(0xFFF27121) : Colors.white70,
          fontSize: 11,
          fontWeight: accent ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
    );
  }
}
