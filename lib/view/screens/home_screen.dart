import 'package:flutter/material.dart';
import 'package:guitartuner/view/screens/tuner_screen/guitar_tuner_view.dart';
import 'package:guitartuner/view/screens/metronome_screen/metronome_view.dart';
import 'package:guitartuner/view/screens/scale_screen/scale_visualizer_view.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Electric Guitar Gradient AppBar
      appBar: AppBar(
        title: const Text(
          'Guitar Tools',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF8A2387), // Electric Purple
                Color(0xFFF27121), // Bright Orange
                Color(0xFFE94057), // Hot Pink
              ],
              stops: [0.0, 0.5, 1.0],
            ),
          ),
        ),
        foregroundColor: Colors.white,
      ),

      // Dark Background Gradient wrapped in SafeArea
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF141414), // Near Black
                Color(0xFF2D2D2D), // Dark Gray
                Color(0xFF1A1A1A), // Darker Gray
              ],
              stops: [0.1, 0.5, 0.9],
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // App Icon/Logo with accent color
                      const Icon(
                        Icons.music_note,
                        size: 80,
                        color: Color(
                          0xFFF27121,
                        ), // Using the orange from gradient
                      ),
                      const SizedBox(height: 20),

                      // App Title
                      Text(
                        'Guitar Tools',
                        style: TextStyle(
                          fontSize: 32,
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
                      const SizedBox(height: 10),

                      const Text(
                        'Your complete guitar companion',
                        style: TextStyle(fontSize: 16, color: Colors.white70),
                      ),
                      const SizedBox(height: 40),

                      // Tuner Button with Matching Electric Gradient
                      SizedBox(
                        width: 200,
                        height: 60,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFF8A2387), // Electric Purple
                                Color(0xFFF27121), // Bright Orange
                                Color(0xFFE94057), // Hot Pink
                              ],
                              stops: [0.0, 0.5, 1.0],
                            ),
                            borderRadius: BorderRadius.circular(15),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF8A2387,
                                ).withValues(alpha: 0.4),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const GuitarTunerScreen(),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.tune, size: 24),
                                SizedBox(width: 10),
                                Text(
                                  'Guitar Tuner',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Metronome Button
                      SizedBox(
                        width: 200,
                        height: 60,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const MetronomeScreen(),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.1,
                            ),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.2),
                                width: 1.5,
                              ),
                            ),
                            elevation: 5,
                            shadowColor: Colors.black.withValues(alpha: 0.3),
                          ),
                          child: const Text(
                            'Metronome',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Scale Visualizer Button
                      SizedBox(
                        width: 200,
                        height: 60,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const ScaleVisualizerScreen(),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.1,
                            ),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.2),
                                width: 1.5,
                              ),
                            ),
                            elevation: 5,
                            shadowColor: Colors.black.withValues(alpha: 0.3),
                          ),
                          child: const Text(
                            'Scale Visualizer',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),

                      // Guitar Strings
                      Container(
                        margin: const EdgeInsets.only(top: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildGuitarString(const Color(0xFF8A2387)),
                            const SizedBox(width: 8),
                            _buildGuitarString(const Color(0xFFF27121)),
                            const SizedBox(width: 8),
                            _buildGuitarString(const Color(0xFFE94057)),
                            const SizedBox(width: 8),
                            _buildGuitarString(const Color(0xFF8A2387)),
                            const SizedBox(width: 8),
                            _buildGuitarString(const Color(0xFFF27121)),
                            const SizedBox(width: 8),
                            _buildGuitarString(const Color(0xFFE94057)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom "Created by" text
            ],
          ),
        ),
      ),
    );
  }

  // Helper method to create guitar string visual
  Widget _buildGuitarString(Color color) {
    return Container(
      width: 3,
      height: 40,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.8), color.withValues(alpha: 0.3)],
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
    );
  }
}
