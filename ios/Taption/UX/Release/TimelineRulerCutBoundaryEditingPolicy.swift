import Foundation

/// Direct cut-boundary editing on the timeline ruler (triangle pins: drag to
/// adjust, stationary long-press on a pin to delete, on empty ruler to add).
///
/// Default ON (owner approved 2026-07-10). `AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING=0`
/// still force-disables it for A/B or fallback.
nonisolated enum TimelineRulerCutBoundaryEditingPolicy {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()
}
