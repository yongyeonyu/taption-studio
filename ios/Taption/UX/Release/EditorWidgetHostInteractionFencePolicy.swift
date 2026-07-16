import Foundation

/// Audit lever #1 (NLE_REACTIVE_BODY_REEVAL_COST_AUDIT_20260707 Q4): the
/// editor widget host sits inside ONE `TimelineInteractionReader`, so every
/// pan/pinch/zoom publish re-evaluates all six top-level widget bodies
/// through the host's `AnyView` box — the dominant low-zoom (overview)
/// gesture cost after the segment track itself stopped materializing
/// per-segment nodes below the arrow/editing threshold.
///
/// Behind this flag the reader moves INSIDE the host: only widgets that
/// actually consume interaction state re-evaluate per tick.
/// - `.interactionReader` — timeline surfaces that render from zoom/viewport
///   every tick (waveform, subtitle segments).
/// - `.editingGateReader` — the subtitle editor consumes exactly one
///   zoom-derived Bool (the arrow/editing gate), so it re-evaluates only when
///   the gate flips, not per tick.
/// - `.none` — widgets with no interaction-state input (video player, bottom
///   menu, keyboard edit bar) stop re-evaluating during timeline gestures.
///
/// Launch-frozen, default OFF (`AISS_NLE_WIDGET_HOST_FENCE=1` to enable)
/// until connected-device proof: flag-off/on A/B of low-zoom pan/pinch body
/// evals and frame time, plus editing-gate flip correctness at the arrow
/// threshold.
nonisolated enum EditorWidgetHostInteractionFencePolicy {
    nonisolated enum Fence: Equatable {
        case interactionReader
        case editingGateReader
        case none
    }

    nonisolated static let defaultIsEnabled = false

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_WIDGET_HOST_FENCE") else {
            return defaultIsEnabled
        }
        return isEnabled(rawValue: String(cString: rawValue))
    }()

    /// Pure core so the launch-frozen flag parse stays unit-testable.
    nonisolated static func isEnabled(rawValue: String) -> Bool {
        switch rawValue.lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }

    nonisolated static func fence(for kind: EditorWidgetKind) -> Fence {
        switch kind {
        case .waveform, .subtitleSegments:
            return .interactionReader
        case .subtitleEditor:
            return .editingGateReader
        case .videoPlayer, .bottomMenu, .keyboardEditBar:
            return .none
        }
    }
}
