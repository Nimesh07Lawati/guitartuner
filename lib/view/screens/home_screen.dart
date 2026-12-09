import 'package:flutter/material.dart';

import 'capture_screen/capture_view.dart';
import 'ideas_screen/ideas_view.dart';
import 'metronome_screen/metronome_view.dart';
import 'scale_screen/scale_visualizer_view.dart';
import 'tuner_screen/guitar_tuner_view.dart';

/// What one of the home grid's cards opens.
class _Tool {
  const _Tool({
    required this.label,
    required this.blurb,
    required this.icon,
    required this.open,
    this.isPrimary = false,
  });

  final String label;
  final String blurb;
  final IconData icon;
  final WidgetBuilder open;

  /// Gets the app's gradient instead of a flat card. One card at a time, or
  /// the gradient stops meaning "start here".
  final bool isPrimary;
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// Laid out as a scrolling grid rather than the stack of 200x60 buttons
  /// this used to be.
  ///
  /// Three buttons centred vertically already left no room, and the fourth
  /// and fifth would have run off the bottom of a small phone — which is
  /// the same density problem the scale visualiser had to be rebuilt for. A
  /// grid also puts five tools on one screen without any of them having to
  /// shrink.
  static const List<_Tool> _tools = [
    _Tool(
      label: 'Guitar Tuner',
      blurb: 'Tune by ear or by eye',
      icon: Icons.tune,
      open: _openTuner,
      isPrimary: true,
    ),
    _Tool(
      label: 'Record Idea',
      blurb: 'Capture a riff with the click',
      icon: Icons.videocam,
      open: _openCapture,
    ),
    _Tool(
      label: 'My Ideas',
      blurb: 'Every fragment you have kept',
      icon: Icons.video_library,
      open: _openIdeas,
    ),
    _Tool(
      label: 'Metronome',
      blurb: 'Keep time',
      icon: Icons.av_timer,
      open: _openMetronome,
    ),
    _Tool(
      label: 'Scale Visualizer',
      blurb: 'Shapes on the neck',
      icon: Icons.grid_on,
      open: _openScales,
    ),
  ];

  // Torn-off builders, so the tool list can stay a `const`.
  static Widget _openTuner(BuildContext _) => const GuitarTunerScreen();
  static Widget _openCapture(BuildContext _) => const CaptureScreen();
  static Widget _openIdeas(BuildContext _) => const IdeasScreen();
  static Widget _openMetronome(BuildContext _) => const MetronomeScreen();
  static Widget _openScales(BuildContext _) => const ScaleVisualizerScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Guitar Tools',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: const DecoratedBox(
          decoration: BoxDecoration(gradient: _appGradient),
        ),
        foregroundColor: Colors.white,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF141414),
              Color(0xFF2D2D2D),
              Color(0xFF1A1A1A),
            ],
            stops: [0.1, 0.5, 0.9],
          ),
        ),
        child: SafeArea(
          child: CustomScrollView(
            slivers: [
              const SliverToBoxAdapter(child: _Masthead()),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                sliver: SliverGrid(
                  // Sized by extent rather than by aspect ratio, which is
                  // load-bearing: an aspect ratio ties a card's height to
                  // its width, so on a 320dp phone the cards came out
                  // 105dp tall and the blurb overflowed the bottom. A
                  // fixed height is the same on every phone, and the
                  // column count falls out of how many 240dp cards fit —
                  // two on a phone, more on a tablet.
                  gridDelegate:
                      const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 240,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        mainAxisExtent: 158,
                      ),
                  delegate: SliverChildBuilderDelegate(
                    childCount: _tools.length,
                    (context, index) => _ToolCard(tool: _tools[index]),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: _GuitarStrings()),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }
}

const LinearGradient _appGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [
    Color(0xFF8A2387), // Electric Purple
    Color(0xFFF27121), // Bright Orange
    Color(0xFFE94057), // Hot Pink
  ],
  stops: [0.0, 0.5, 1.0],
);

class _Masthead extends StatelessWidget {
  const _Masthead();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
      child: Column(
        children: [
          const Icon(Icons.music_note, size: 56, color: Color(0xFFF27121)),
          const SizedBox(height: 12),
          Text(
            'Guitar Tools',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              shadows: [
                Shadow(
                  blurRadius: 6.0,
                  color: Colors.black.withValues(alpha: 0.4),
                  offset: const Offset(2.0, 2.0),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Your complete guitar companion',
            style: TextStyle(fontSize: 14, color: Colors.white70),
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool});

  final _Tool tool;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      color: tool.isPrimary
          ? Colors.transparent
          : Colors.white.withValues(alpha: 0.08),
      child: Ink(
        decoration: BoxDecoration(
          gradient: tool.isPrimary ? _appGradient : null,
          borderRadius: BorderRadius.circular(18),
          border: tool.isPrimary
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: tool.open),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(tool.icon, size: 30, color: Colors.white),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Both capped and ellipsised: 'Scale Visualizer'
                    // needs two lines on a narrow card, and a blurb that
                    // wrapped to a third would push the card's contents
                    // past its bottom edge.
                    Text(
                      tool.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tool.blurb,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 12,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuitarStrings extends StatelessWidget {
  const _GuitarStrings();

  static const List<Color> _colors = [
    Color(0xFF8A2387),
    Color(0xFFF27121),
    Color(0xFFE94057),
    Color(0xFF8A2387),
    Color(0xFFF27121),
    Color(0xFFE94057),
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final color in _colors)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Container(
                width: 3,
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      color.withValues(alpha: 0.8),
                      color.withValues(alpha: 0.3),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.3),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
