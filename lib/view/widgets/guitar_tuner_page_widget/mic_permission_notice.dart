import 'package:flutter/material.dart';

import '../../../../models/mic_access.dart';

/// Shown in place of nothing when the tuner cannot hear.
///
/// This replaced the start/stop button. The button's job was to begin
/// listening, which the screen now does on open, but it was also the only
/// control that could recover from a refused microphone — so removing it
/// without putting this here would leave a dead tuner and no way back.
class MicPermissionNotice extends StatelessWidget {
  final MicAccess access;

  /// Ask the system again. Only reachable from [MicAccess.denied].
  final VoidCallback onRequest;

  /// Open the app's settings page, for when the system will no longer ask.
  final VoidCallback onOpenSettings;

  const MicPermissionNotice({
    super.key,
    required this.access,
    required this.onRequest,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    if (access == MicAccess.granted || access == MicAccess.pending) {
      return const SizedBox.shrink();
    }

    final blocked = access == MicAccess.blocked;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF2D2D2D),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          const Icon(Icons.mic_off, color: Colors.orange, size: 28),
          const SizedBox(height: 10),
          Text(
            blocked
                ? 'Microphone access is turned off for this app. Turn it on in '
                    'Settings to use the tuner.'
                : 'The tuner needs the microphone to hear your guitar.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade300),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: blocked ? onOpenSettings : onRequest,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                blocked ? 'Open Settings' : 'Allow microphone',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
