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

    /// The THM018 ladder paces the export only on its degraded rung
    /// (`.critical`), where the loop spends its duty-cycle sleep and, as a
    /// last resort, pauses. Below that the export runs at full speed, so the
    /// popup must stay quiet or it would claim a slowdown that is not happening.
    static func isPacedForHeat(_ thermalState: ProcessInfo.ThermalState) -> Bool {
        ThermalWorkloadPolicy.isDegraded(thermalState)
    }

    static func shouldShow(
        operation: SubtitleVideoExportProgressOperation,
        thermalState: ProcessInfo.ThermalState
    ) -> Bool {
        applies(to: operation) && isPacedForHeat(thermalState)
    }
}
