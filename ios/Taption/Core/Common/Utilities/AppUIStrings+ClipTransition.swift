import Foundation

/// Clip transition copy added with the extended effect catalog (TRN015D).
extension AppUIStrings {
    static let clipTransitionRevealTitle = "Reveal"
    static let clipTransitionSplitWipeTitle = "Split"
    static let clipTransitionBoxIrisTitle = "Box Iris"
    static let clipTransitionDiagonalWipeTitle = "Diagonal Wipe"
    static let clipTransitionRevealSummary = "A slides away to reveal B."
    static let clipTransitionSplitWipeSummary = "B opens from the center line."
    static let clipTransitionBoxIrisSummary = "Reveal B through a growing rectangle."
    static let clipTransitionDiagonalWipeSummary = "Reveal B from one corner to the opposite corner."
    static let clipTransitionOrientationTitle = "Orientation"
    static let clipTransitionVerticalSeamTitle = "Vertical line"
    static let clipTransitionHorizontalSeamTitle = "Horizontal line"
    static let clipTransitionTopLeftToBottomRightTitle = "Top left to bottom right"
    static let clipTransitionTopRightToBottomLeftTitle = "Top right to bottom left"
    static let clipTransitionBottomLeftToTopRightTitle = "Bottom left to top right"
    static let clipTransitionBottomRightToTopLeftTitle = "Bottom right to top left"

    static func fcpxmlExportReadyWithTransitionSubstitutesMessage(
        _ filename: String,
        _ count: Int
    ) -> String {
        "Final Cut Pro files ready: \(filename). \(count) transitions have no matching Final Cut Pro transition and were exported as Cross Dissolve. Keep exported files together."
    }

    static func fcpxmlExportCompletedWithTransitionSubstitutesMessage(
        _ filename: String,
        _ count: Int
    ) -> String {
        "Final Cut Pro files exported: \(filename). \(count) transitions were exported as Cross Dissolve."
    }
}
