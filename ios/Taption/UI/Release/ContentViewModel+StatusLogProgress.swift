import Foundation

/// Owner directive: the bottom status log was too quiet about long work.
///
/// The three operations wired here (waveform extraction, burn-in export,
/// speaker diarization) all already publish a 0…1 progress value that never
/// reached the log — waveform extraction reported *nothing at all*, which is
/// the "first few dozen seconds look frozen" complaint (measured 24.7s).
///
/// Two properties make this safe to add to a three-row log:
/// - **Bucketing** here: a percentage is only forwarded when it crosses a whole
///   step, so a 25-second extraction posts about ten times, not a hundred.
/// - **Coalescing** in `BottomMenuStatusLogState`: successive posts for one
///   operation rewrite the same row, so a running operation occupies exactly
///   one of the three slots no matter how long it runs.
///
/// Messages travel `EditorStatusEventCenter` as *template + substitutions*
/// rather than through `@Published var statusMessage`, which keeps them
/// localizable (a pre-filled template matches no catalog source) and keeps a
/// long extraction from republishing the view model on every tick.
extension ContentViewModel {
    enum StatusLogProgressOperation: String {
        case waveformExtraction = "waveform_extraction"
        case burnedVideoExport = "burned_video_export"
        case speakerDiarization = "speaker_diarization"

        /// Percent step that must be crossed before the log is updated again.
        var reportingStepPercent: Int {
            switch self {
            case .waveformExtraction:
                // ~24.7s cold decode: 10% steps land roughly every 2.5s, which
                // is inside the 8s dwell so the row is never blank mid-run.
                return 10
            case .burnedVideoExport, .speakerDiarization:
                return 10
            }
        }
    }

    /// Returns the whole-percent value to report, or nil when this tick does not
    /// cross a new bucket. Resets automatically when the operation restarts
    /// under a new request ID.
    func statusLogProgressPercentToReport(
        operation: StatusLogProgressOperation,
        fraction: Double,
        requestID: UUID?
    ) -> Int? {
        guard fraction.isFinite else { return nil }
        let key = operation.rawValue
        if let requestID, statusLogProgressRequestIDByOperation[key] != requestID {
            statusLogProgressRequestIDByOperation[key] = requestID
            statusLogProgressBucketByOperation[key] = nil
        }
        let percent = min(100, max(0, Int((fraction * 100).rounded(.down))))
        let step = operation.reportingStepPercent
        let bucket = percent / step
        guard statusLogProgressBucketByOperation[key] != bucket else { return nil }
        statusLogProgressBucketByOperation[key] = bucket
        return bucket * step
    }

    func clearStatusLogProgress(operation: StatusLogProgressOperation) {
        statusLogProgressBucketByOperation[operation.rawValue] = nil
        statusLogProgressRequestIDByOperation[operation.rawValue] = nil
    }

    // MARK: - Waveform extraction

    func reportWaveformExtractionProgress(requestID: UUID, fraction: Double) {
        // Only while this session is actually waiting on that decode: stale
        // posts from a cancelled load must not resurrect the row.
        guard case .loading(let currentRequestID) = waveformLoadState,
              currentRequestID == requestID else {
            return
        }
        guard let percent = statusLogProgressPercentToReport(
            operation: .waveformExtraction,
            fraction: fraction,
            requestID: requestID
        ) else {
            return
        }
        EditorStatusEventCenter.post(
            AppUIStrings.loadingWaveformProgressMessage,
            replacements: ["{percent}": String(percent)]
        )
    }

    // MARK: - Burn-in export / diarization

    func reportBurnedVideoExportProgress(_ fraction: Double) {
        guard let percent = statusLogProgressPercentToReport(
            operation: .burnedVideoExport,
            fraction: fraction,
            requestID: nil
        ) else {
            return
        }
        EditorStatusEventCenter.post(
            AppUIStrings.subtitleVideoExportProgressTemplate,
            replacements: ["{percent}": String(percent)]
        )
    }

    func reportSpeakerDiarizationProgress(_ fraction: Double) {
        guard let percent = statusLogProgressPercentToReport(
            operation: .speakerDiarization,
            fraction: fraction,
            requestID: nil
        ) else {
            return
        }
        EditorStatusEventCenter.post(
            AppUIStrings.speakerRecognitionProgressTemplate,
            replacements: ["{percent}": String(percent)]
        )
    }
}
