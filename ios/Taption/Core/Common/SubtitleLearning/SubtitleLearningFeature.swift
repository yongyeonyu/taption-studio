import Foundation

/// Reversible kill-switch for the Subtitle Learning UI.
///
/// Owner-directed disable (2026-07-16): the surface is hidden from users pending a
/// menu-window UI unification pass (tracked as a phase 6 follow-up). All Subtitle
/// Learning **core** models and **view** files are intentionally retained — this is
/// a visibility gate only. Flip this to `true` to restore the settings entry point
/// and the presentation sheet unchanged.
enum SubtitleLearningFeature {
    static let isEnabled = false
}
