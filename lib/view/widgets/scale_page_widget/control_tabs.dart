import 'package:flutter/material.dart';

/// Which group of controls the panel under the neck is showing.
///
/// The screen has four independent choices to offer — the scale, the root,
/// the position and the highlight — and stacking all four in one scroll meant
/// none of them read as a group and most of them were off screen. Splitting
/// them into named tabs puts one decision in front of the player at a time
/// and keeps the panel a fixed height, so nothing shifts under a finger.
enum ScaleTab {
  scale('Scale'),
  position('Position'),
  highlight('Highlight');

  const ScaleTab(this.label);

  final String label;
}

/// The segmented switch between the three control groups.
///
/// Each tab carries the value it currently holds — 'Position · 1 of 5' — so
/// the two tabs you are not looking at still answer what they are set to.
/// Without that the split would hide state the single scroll used to show.
class ScaleTabBar extends StatelessWidget {
  final ScaleTab selected;
  final ValueChanged<ScaleTab> onSelect;

  /// Current value per tab, shown as the second line.
  final Map<ScaleTab, String> values;

  const ScaleTabBar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.values,
  });

  static const Color _accent = Color(0xFFF27121);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final tab in ScaleTab.values)
            Expanded(
              child: _Tab(
                tab: tab,
                value: values[tab] ?? '',
                selected: tab == selected,
                onTap: () => onSelect(tab),
              ),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final ScaleTab tab;
  final String value;
  final bool selected;
  final VoidCallback onTap;

  const _Tab({
    required this.tab,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      // Transparent rather than the default, so the gap either side of a
      // tab's text still answers to a tap.
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        decoration: BoxDecoration(
          color: selected
              ? ScaleTabBar._accent.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? ScaleTabBar._accent.withValues(alpha: 0.9)
                : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white60,
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.bold : FontWeight.w600,
              ),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected
                    ? ScaleTabBar._accent
                    : Colors.white.withValues(alpha: 0.35),
                fontSize: 10,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
