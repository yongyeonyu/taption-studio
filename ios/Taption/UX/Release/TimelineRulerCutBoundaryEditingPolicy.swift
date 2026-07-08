import Foundation

/// Dark flag for direct cut-boundary editing on the timeline ruler.
///
/// Default off until connected-iPad proof closes the ruler drag / add / delete
/// workflow. Set `AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING=1` to enable.
nonisolated enum TimelineRulerCutBoundaryEditingPolicy {
    nonisolated static let defaultIsEnabled = false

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
