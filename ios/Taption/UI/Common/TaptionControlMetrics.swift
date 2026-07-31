import CoreGraphics
import SwiftUI

/// Shared visible sizing for textual app actions. The visible control stays
/// compact while callers keep a 44-point outer hit region where space allows.
enum TaptionControlMetrics {
    static let popupTitleFontSize: CGFloat = TaptionTypographyMetrics.screenTitleFontSize
    static let textButtonFontSize: CGFloat = 14
    static let textButtonVisibleHeight: CGFloat = 36
    static let minimumTouchTargetHeight: CGFloat = 44
    static let textButtonHorizontalPadding: CGFloat = 16
}

/// Shared visual hierarchy for the editor chrome.
///
/// General Korean/UI copy uses the system face. Call sites opt into a
/// monospaced design only for timecodes, frames and other numeric readouts.
/// These are visual tokens only; they do not alter hit targets or layout
/// ownership.
nonisolated enum TaptionTypographyMetrics {
    static let screenTitleFontSize: CGFloat = 18
    static let panelTitleFontSize: CGFloat = 14
    static let bodyFontSize: CGFloat = 14
    static let buttonFontSize: CGFloat = 14
    static let metadataFontSize: CGFloat = 11
    static let timecodeFontSize: CGFloat = 12
    static let standardIconSize: CGFloat = 18
}

/// Taption Studio Soft surface geometry, adapted from the Taption Plan visual
/// hierarchy while preserving the editor's exact timeline geometry.
nonisolated enum TaptionDesignMetrics {
    static let microCornerRadius: CGFloat = 6
    static let controlCornerRadius: CGFloat = 10
    static let cardCornerRadius: CGFloat = 14
    static let popupCornerRadius: CGFloat = 18
    static let sheetCornerRadius: CGFloat = 22

    static let compactSpacing: CGFloat = 8
    static let standardSpacing: CGFloat = 12
    static let standardPadding: CGFloat = 16

    static let cardShadowRadius: CGFloat = 4
    static let cardShadowOffsetY: CGFloat = 1
    static let popupShadowRadius: CGFloat = 18
    static let popupShadowOffsetY: CGFloat = 10

    /// True modal work is separated from the editor by a restrained scrim.
    /// Contextual controls such as subtitle split deliberately render without
    /// this layer so the surrounding editor stays interactive.
    static let modalScrimOpacity: Double = 0.26
}

extension View {
    func taptionSoftControlChrome(border: Color) -> some View {
        clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
            .stroke(border, lineWidth: 1)
        )
    }

    func taptionSoftCardChrome(border: Color) -> some View {
        clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(border, lineWidth: 1)
        )
    }
}
