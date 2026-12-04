import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class PendulumVisualizer extends StatefulWidget {
  final int beats;

  /// The sounding beat, 1-based, or 0 when nothing is.
  ///
  /// A listenable rather than a plain value so a beat rebuilds only the beat
  /// indicators and the caption below them. It used to arrive as an `int`,
  /// which meant every beat rebuilt this whole widget and the screen around
  /// it — on the same isolate as the scheduler that was trying to sound the
  /// next one on time.
  final ValueListenable<int> currentBeat;

  final bool isPlaying;
  final Duration beatInterval;

  const PendulumVisualizer({
    super.key,
    required this.beats,
    required this.currentBeat,
    required this.isPlaying,
    required this.beatInterval,
  });

  @override
  State<PendulumVisualizer> createState() => _PendulumVisualizerState();
}

class _PendulumVisualizerState extends State<PendulumVisualizer>
    with SingleTickerProviderStateMixin {
  late AnimationController _swingController;
  late Animation<double> _swingAnimation;

  // The swing must never take longer than the beat itself, or a fast
  // tempo restarts it mid-motion every beat and it visibly glitches
  // instead of swinging.
  Duration _swingDurationFor(Duration beatInterval) {
    final capped = beatInterval * 0.9;
    const maxDuration = Duration(milliseconds: 300);
    return capped < maxDuration ? capped : maxDuration;
  }

  @override
  void initState() {
    super.initState();
    _swingController = AnimationController(
      vsync: this,
      duration: _swingDurationFor(widget.beatInterval),
    );

    _swingAnimation = Tween<double>(begin: -0.3, end: 0.3).animate(
      CurvedAnimation(parent: _swingController, curve: Curves.easeInOut),
    );

    widget.currentBeat.addListener(_onBeat);
  }

  @override
  void didUpdateWidget(PendulumVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.currentBeat != oldWidget.currentBeat) {
      oldWidget.currentBeat.removeListener(_onBeat);
      widget.currentBeat.addListener(_onBeat);
    }

    if (widget.beatInterval != oldWidget.beatInterval) {
      _swingController.duration = _swingDurationFor(widget.beatInterval);
    }

    // Stop animation when not playing
    if (!widget.isPlaying && oldWidget.isPlaying) {
      _swingController.reset();
    }
  }

  @override
  void dispose() {
    widget.currentBeat.removeListener(_onBeat);
    _swingController.dispose();
    super.dispose();
  }

  /// Swings the pendulum on each beat.
  ///
  /// Not conditioned on `widget.isPlaying`: the first beat is sounded from
  /// inside the controller's `start()`, before the rebuild that sets
  /// isPlaying has run, and a beat never arrives while stopped anyway.
  void _onBeat() {
    if (widget.currentBeat.value == 0) return;

    _swingController
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Beat indicators with improved styling
        Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(25),
          ),
          child: ValueListenableBuilder<int>(
            valueListenable: widget.currentBeat,
            builder: (context, currentBeat, _) => Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(
                widget.beats,
                (i) => _indicator(i + 1, currentBeat),
              ),
            ),
          ),
        ),

        const SizedBox(height: 40),

        // Animated Pendulum. The boundary keeps its per-frame repaints off
        // the indicators above and the caption below, which do not move
        // while it swings.
        RepaintBoundary(
          child: SizedBox(
            height: 180,
            child: AnimatedBuilder(
              animation: _swingAnimation,
              builder: (context, child) {
                return Transform.rotate(
                  angle: widget.isPlaying ? _swingAnimation.value : 0,
                  child: child,
                );
              },
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  // Pendulum string
                  Container(
                    width: 4,
                    height: 140,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF8A2387),
                          Color(0xFFF27121),
                          Color(0xFFE94057),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Pendulum weight
                  Positioned(
                    top: 130,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: const RadialGradient(
                          colors: [Color(0xFFF27121), Color(0xFF8A2387)],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFFF27121,
                            ).withValues(alpha: 0.3),
                            blurRadius: 15,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Container(
                          width: 15,
                          height: 15,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Pivot point (outside rotation)
        Container(
          width: 20,
          height: 20,
          decoration: const BoxDecoration(
            color: Color(0xFFF27121),
            shape: BoxShape.circle,
          ),
        ),

        const SizedBox(height: 20),

        // Current beat indicator when playing
        if (widget.isPlaying)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(20),
            ),
            child: ValueListenableBuilder<int>(
              valueListenable: widget.currentBeat,
              builder: (context, currentBeat, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: currentBeat == 1
                          ? Colors.green
                          : const Color(0xFFF27121),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Beat $currentBeat of ${widget.beats}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _indicator(int beat, int currentBeat) {
    final active = beat == currentBeat && widget.isPlaying;
    final colour = beat == 1 ? Colors.green : const Color(0xFFF27121);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: active ? colour : Colors.white24,
        shape: BoxShape.circle,
        border: active ? null : Border.all(color: Colors.white38, width: 1),
        boxShadow: active
            ? [
                BoxShadow(
                  color: colour.withValues(alpha: 0.5),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Center(
        child: Text(
          '$beat',
          style: TextStyle(
            color: active ? Colors.black : Colors.white,
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
            fontSize: 16,
          ),
        ),
      ),
    );
  }
}
