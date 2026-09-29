import Foundation

/// Whether the export progress popup should say that heat is slowing the export
/// down, and which operations that claim is true for.
///
/// Split out of the view so the two rules behind it are pinned by tests instead
/// of by reading a `View` body. Both are the kind of thing that rots silently:
/// a new operation that throttles, or a policy that starts pacing one state
/// earlier, and the popup either lies or goes quiet without anyone noticing.
nonisolated enum SubtitleVideoExportThermalNotice {
    /// True for the operations whose render loop consults
    /// `ExportThermalThrottlePolicy`. The FCPXML and Luma packaging paths never
    /// do, so telling the user that heat is slowing *them* down would be false.
    static func applies(to operation: SubtitleVideoExportProgressOperation) -> Bool {
        switch operation {
        case .subtitleOnly, .videoWithSubtitles:
            return true
        case .fcpxmlIncludeVideo, .lumaProjectPackage, .smartCutVideo:
            return false
        }
    }

    /// `.serious` is where the policy starts inserting its duty-cycle sleep and
    /// `.critical` is where it pauses the export outright, so this is exactly the
    /// window in which the export is deliberately slower.
    static func isPacedForHeat(_ thermalState: ProcessInfo.ThermalState) -> Bool {
        switch thermalState {
        case .serious, .critical:
            return true
        case .nominal, .fair:
            return false
        @unknown default:
            return false
        }
    }

    static func shouldShow(
        operation: SubtitleVideoExportProgressOperation,
        thermalState: ProcessInfo.ThermalState
    ) -> Bool {
        applies(to: operation) && isPacedForHeat(thermalState)
    }
}
