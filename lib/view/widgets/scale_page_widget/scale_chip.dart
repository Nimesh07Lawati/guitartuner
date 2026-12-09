import 'package:flutter/material.dart';

/// Side padding of the control panel under the neck.
///
/// Shared rather than repeated because the sideways-scrolling rows have to
/// pad their contents by exactly what the panel pads everything else by,
/// while still letting a chip scroll out under the screen edge.
const double kScalePanelInset = 16;

/// The one selectable pill used by every picker on the scale screen.
///
/// Roots, modes, positions and intervals are four different choices but the
/// same gesture, so they share a control. The only thing that varies is the
/// colour a chip takes when it is on: intervals carry their degree's colour,
/// everything else takes the app's orange.
class ScaleChip extends StatelessWidget {
  final String label;

  /// Second line, smaller — a position's mode, or a root's degree name.
  final String? sublabel;

  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final double minWidth;

  /// Tighter horizontal padding, for chips that sit in a fixed-width cell
  /// rather than sizing to their own label.
  final bool dense;

  const ScaleChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.sublabel,
    this.accent = const Color(0xFFF27121),
    this.minWidth = 0,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: BoxConstraints(minWidth: minWidth),
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 4 : 14,
          vertical: sublabel == null ? 8 : 6,
        ),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : Colors.white.withValues(alpha: 0.12),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontSize: 14,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            if (sublabel != null)
              Text(
                sublabel!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected
                      ? accent
                      : Colors.white.withValues(alpha: 0.38),
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Section heading above a row of chips, with an optional action on the right.
class ScaleSectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const ScaleSectionHeader({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          // Flexible rather than fixed: these headings are letter-spaced and
          // a couple of them are long, which at a large system font scale is
          // wider than a narrow phone.
          Flexible(
            child: Text(
              title.toUpperCase(),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.45),
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.4,
              ),
            ),
          ),
          const Spacer(),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}
