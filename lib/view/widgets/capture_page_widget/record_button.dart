import 'package:flutter/material.dart';

/// The one control that has to be unmissable.
///
/// A ring with a filled centre that becomes a square while recording, which
/// is the convention every camera app uses — and worth following here,
/// because this gets tapped while holding a guitar.
class RecordButton extends StatelessWidget {
  final bool isRecording;

  /// Null while a take is being filed, which is the one moment the button
  /// must not be tappable: a second take cannot start until the previous
  /// one is safely out of the OS cache.
  final VoidCallback? onPressed;

  const RecordButton({super.key, required this.isRecording, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    return Semantics(
      button: true,
      label: isRecording ? 'Stop recording' : 'Start recording',
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: enabled ? 0.9 : 0.3),
              width: 4,
            ),
          ),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: isRecording ? 26 : 56,
              height: isRecording ? 26 : 56,
              decoration: BoxDecoration(
                color: const Color(0xFFE94057)
                    .withValues(alpha: enabled ? 1 : 0.4),
                borderRadius: BorderRadius.circular(isRecording ? 6 : 28),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
