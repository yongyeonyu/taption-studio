import SwiftUI

/// Phase 3 (A5): resolves the tint of the main-playback scissors (cut) button
/// from the current cut target. Follows the established editor convention —
/// subtitle target = blue, clip target = yellow (the canonical clip-selection
/// yellow, `NLEClipStripVisualStyle.selectedClipBoxStroke`). Also serves the
/// catalog cut buttons (파란가위 / 노란가위) so both surfaces stay in sync.
nonisolated enum ScissorsTintPolicy {
    /// Semantic tint bucket — kept separate from `Color` so the mapping is
    /// unit-testable without comparing opaque `Color` values.
    nonisolated enum Tint: String, Sendable, Equatable {
        case subtitleBlue
        case clipYellow
    }

    nonisolated static func tint(for target: TimelineSliceEditTarget) -> Tint {
        switch target {
        case .subtitle:
            return .subtitleBlue
        case .clip:
            return .clipYellow
        }
    }

    nonisolated static func tint(for role: SpecialButtonCatalog.TintRole) -> Tint? {
        switch role {
        case .subtitleCut:
            return .subtitleBlue
        case .clipCut:
            return .clipYellow
        case .neutral:
            return nil
        }
    }

    @MainActor
    static func color(for tint: Tint) -> Color {
        switch tint {
        case .subtitleBlue:
            return EditorAccentThemeRuntime.currentTheme.subtitleCutTint
        case .clipYellow:
            return NLEClipStripVisualStyle.selectedClipBoxStroke
        }
    }

    /// Convenience: the scissors color for a cut target.
    @MainActor
    static func color(for target: TimelineSliceEditTarget) -> Color {
        color(for: tint(for: target))
    }
}
