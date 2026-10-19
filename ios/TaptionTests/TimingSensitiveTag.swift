import Testing

extension Tag {
    /// Waits on the main actor or a wall-clock budget, so it starves when the
    /// whole Swift Testing suite runs in parallel. The serial lane owns it:
    /// see `docs/quality_validation/VALIDATION.md`, Test execution.
    @Tag static var timingSensitive: Self
}
