import 'package:flutter/material.dart';

/// A dot per beat in the bar, lit on the beat that is sounding.
///
/// Listens to the beat notifier directly instead of taking an `int`, so a
/// click repaints this row and nothing else — the camera preview above it
/// must not be rebuilt several times a second.
class BeatDots extends StatelessWidget {
  final int beatsPerBar;
  final ValueNotifier<int> currentBeat;

  /// Greys the whole row out when the click is switched off.
  final bool isActive;

  const BeatDots({
    super.key,
    required this.beatsPerBar,
    required this.currentBeat,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: currentBeat,
      builder: (_, beat, __) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var position = 1; position <= beatsPerBar; position++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: _Dot(
                  isLit: isActive && beat == position,
                  isDownbeat: position == 1,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.isLit, required this.isDownbeat});

  final bool isLit;
  final bool isDownbeat;

  @override
  Widget build(BuildContext context) {
    // The downbeat is the brighter colour even when unlit, so the top of the
    // bar is findable at a glance without waiting for it to come round.
    final accent = isDownbeat
        ? const Color(0xFFE94057)
        : const Color(0xFFF27121);

    final size = isDownbeat ? 10.0 : 8.0;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isLit ? accent : accent.withValues(alpha: 0.25),
        boxShadow: isLit
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.6),
                  blurRadius: 8,
                ),
              ]
            : null,
      ),
    );
  }
}
