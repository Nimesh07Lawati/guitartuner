import 'package:flutter/material.dart';

class BPMControls extends StatelessWidget {
  final int bpm;
  final VoidCallback onPlus;
  final VoidCallback onMinus;

  /// Lays out in a single row at a smaller size, for the capture screen.
  ///
  /// The full-size version is a tall block with a 42pt readout, which is
  /// right when the metronome *is* the screen. Over a camera preview it
  /// would cover the thing being filmed, so the same control is offered in a
  /// strip. Still the same widget rather than a second one, so the tempo
  /// control behaves and looks the same in both places.
  final bool compact;

  const BPMControls({
    super.key,
    required this.bpm,
    required this.onPlus,
    required this.onMinus,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (compact) return _buildCompact();

    return Column(
      children: [
        const Text(
          'BPM',
          style: TextStyle(
            color: Colors.white70,
            fontSize: 16,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w300,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Minus Button
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF2A2A2A),
              ),
              child: IconButton(
                onPressed: onMinus,
                icon: const Icon(Icons.remove),
                color: const Color(0xFFF27121),
                iconSize: 28,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ),

            const SizedBox(width: 20),

            // BPM Display
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF2A2A2A),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: const Color(0xFFF27121).withValues(alpha: 0.3),
                  width: 2,
                ),
              ),
              child: Text(
                '$bpm',
                style: const TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),

            const SizedBox(width: 20),

            // Plus Button
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF2A2A2A),
              ),
              child: IconButton(
                onPressed: onPlus,
                icon: const Icon(Icons.add),
                color: const Color(0xFFF27121),
                iconSize: 28,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompact() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _compactButton(Icons.remove, onMinus),
        const SizedBox(width: 10),
        // Fixed width so stepping 99 -> 100 does not shift the buttons
        // under the player's thumb.
        SizedBox(
          width: 54,
          child: Text(
            '$bpm',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        const Text(
          'BPM',
          style: TextStyle(
            color: Colors.white54,
            fontSize: 11,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(width: 10),
        _compactButton(Icons.add, onPlus),
      ],
    );
  }

  Widget _compactButton(IconData icon, VoidCallback onPressed) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0xFF2A2A2A),
      ),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon),
        color: const Color(0xFFF27121),
        iconSize: 20,
        padding: EdgeInsets.zero,
        // Still 40dp of tappable area: this sits over a camera preview and
        // gets used one-handed with a guitar in the way.
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      ),
    );
  }
}
