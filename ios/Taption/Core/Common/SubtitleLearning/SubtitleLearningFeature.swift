import Foundation

/// Reversible visibility gate for the Subtitle Learning UI.
///
/// 2026-07-29 owner release decision: translation ships enabled. This flag is
/// the single switch for all four entry points — the Settings > System row,
/// the presentation-sheet binding, the settings-popup open route, and the
/// translateEnglish / spellCorrection special buttons. Flipping it back to
/// `false` restores the previous hidden state without touching any other code.
enum SubtitleLearningFeature {
    static let isEnabled = true

    static func allowsPresentation(_ isRequested: Bool) -> Bool {
        isEnabled && isRequested
    }
}
