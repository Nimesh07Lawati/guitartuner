/// Whether the recorder is allowed to see and hear.
///
/// The same four states as `MicAccess`, and for the same reason: a refused
/// permission is not something the player can get out of by trying again
/// unless the screen offers the way out, and which way it offers depends on
/// whether the system will still show its prompt.
///
/// Separate from `MicAccess` rather than shared with it because the two
/// answer different questions. The tuner needs one permission and starts
/// listening on open; the recorder needs the camera *and* the microphone
/// before it can do anything, so this is the verdict on both together —
/// [granted] means both were granted.
enum CaptureAccess {
  /// Not asked yet, or the ask is still in flight.
  pending,

  granted,

  /// Refused, but the system will still show the prompt. Asking again works.
  denied,

  /// Refused permanently, or blocked by policy. Only the system settings
  /// screen can change it now.
  blocked,
}
