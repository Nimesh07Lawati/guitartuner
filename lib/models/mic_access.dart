/// Whether the tuner is allowed to listen.
///
/// The tuner starts itself on open and has no start button, so a refused
/// microphone is not a state the player can get out of by trying again —
/// unless the screen offers the way out. Which of the two ways it offers
/// depends on this.
enum MicAccess {
  /// Not asked yet, or the ask is still in flight.
  pending,

  granted,

  /// Refused, but the system will still show the prompt. Asking again works.
  denied,

  /// Refused permanently, or blocked by policy. Only the system settings
  /// screen can change it now.
  blocked,
}
