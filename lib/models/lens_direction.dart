/// Which camera a take was shot on.
///
/// The `camera` plugin's own `CameraLensDirection` is not used in the model
/// or anywhere above [CaptureSession], so that nothing outside the capture
/// layer has to depend on the plugin — and so a stored clip keeps meaning
/// the same thing if the plugin's enum ever changes shape.
enum LensDirection {
  back,
  front,

  /// A clip-on or USB camera. Nothing offers to switch *to* one, but a clip
  /// shot on one should still describe itself honestly.
  external;

  /// The stored spelling. Kept stable — sidecars on disk contain these.
  String get storedName => name;

  static LensDirection fromStoredName(String? value) {
    return LensDirection.values.firstWhere(
      (direction) => direction.storedName == value,
      orElse: () => LensDirection.back,
    );
  }
}
