import 'package:flutter/material.dart';

import '../../../models/capture_access.dart';

/// Shown in place of the preview when the recorder cannot see or hear.
///
/// The same shape as `MicPermissionNotice`, and for the same reason: a
/// refused permission leaves a screen that cannot do its job, so the screen
/// has to carry the way out. Which way depends on whether the system will
/// still show its own prompt.
class CapturePermissionNotice extends StatelessWidget {
  final CaptureAccess access;

  /// Ask the system again. Only reachable from [CaptureAccess.denied].
  final VoidCallback onRequest;

  /// Open the app's settings page, for when the system will no longer ask.
  final VoidCallback onOpenSettings;

  /// A camera that failed for a reason other than permission — no camera at
  /// all, or one the platform would not start.
  final String? failure;

  const CapturePermissionNotice({
    super.key,
    required this.access,
    required this.onRequest,
    required this.onOpenSettings,
    this.failure,
  });

  @override
  Widget build(BuildContext context) {
    final blocked = access == CaptureAccess.blocked;
    final permissionProblem =
        access == CaptureAccess.denied || access == CaptureAccess.blocked;

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: const Color(0xFF2D2D2D),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              permissionProblem ? Icons.videocam_off : Icons.error_outline,
              color: Colors.orange,
              size: 32,
            ),
            const SizedBox(height: 12),
            Text(
              _message(blocked, permissionProblem),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey.shade300),
            ),
            if (permissionProblem) ...[
              const SizedBox(height: 16),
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
                    blocked ? 'Open Settings' : 'Allow camera and mic',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _message(bool blocked, bool permissionProblem) {
    if (blocked) {
      return 'Camera or microphone access is turned off for this app. Turn '
          'both on in Settings to record ideas.';
    }
    if (permissionProblem) {
      return 'Recording an idea needs the camera to see your hands and the '
          'microphone to hear the guitar and the click.';
    }
    return failure ?? 'The camera is not available right now.';
  }
}
