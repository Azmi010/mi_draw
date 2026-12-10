/// Controls whether a scene or app-state mutation is recorded into history.
enum CaptureUpdateAction {
  /// Captures the mutation immediately into the store and records an undo step.
  immediately,

  /// Updates the store snapshot without recording an undo step (e.g. remote sync).
  never,

  /// Defers history recording until the next [immediately] commit (e.g. drag ticks).
  eventually,
}
