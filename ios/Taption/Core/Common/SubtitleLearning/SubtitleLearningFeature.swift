import Foundation

/// Reversible visibility gate for the Subtitle Learning UI.
///
/// The owner-directed release state hides the entry point and presentation
/// surface while the menu-window UI is unified. Core models and views remain
/// intact so re-enabling is a single flag change.
enum SubtitleLearningFeature {
    static let isEnabled = false

    static func allowsPresentation(_ isRequested: Bool) -> Bool {
        isEnabled && isRequested
    }
}
