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
        case autoCaption = "auto_caption"
        case cutAnalysis = "cut_analysis"
        case vad = "vad"
        case translation = "translation"

        /// Percent step that must be crossed before the log is updated again.
        var reportingStepPercent: Int {
            switch self {
            case .waveformExtraction, .burnedVideoExport, .speakerDiarization:
                // ~24.7s cold decode: 10% steps land roughly every 2.5s, which
                // is inside the 8s dwell so the row is never blank mid-run.
                return 10
            case .autoCaption, .cutAnalysis, .vad, .translation:
                return 5
            }
        }
    }

    /// Returns the whole-percent value to report, or nil when this tick does not
    /// cross a new bucket, stage, or heartbeat interval. Resets automatically
    /// when the operation restarts under a new request ID.
    func statusLogProgressPercentToReport(
        operation: StatusLogProgressOperation,
        fraction: Double,
        requestID: UUID?,
        stageKey: String? = nil,
        detailCount: Int? = nil,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime,
        heartbeatInterval: TimeInterval? = nil
    ) -> Int? {
        guard fraction.isFinite else { return nil }
        let key = operation.rawValue
        let requestChanged = requestID != nil && statusLogProgressRequestIDByOperation[key] != requestID
        if let requestID, requestChanged {
            statusLogProgressRequestIDByOperation[key] = requestID
            statusLogProgressBucketByOperation[key] = nil
            statusLogProgressLastPostedUptimeByOperation[key] = nil
            statusLogProgressLastStageByOperation[key] = nil
            statusLogProgressLastDetailCountByOperation[key] = nil
        }
        let stageChanged = stageKey != nil && statusLogProgressLastStageByOperation[key] != stageKey
        let detailChanged = detailCount != nil && statusLogProgressLastDetailCountByOperation[key] != detailCount
        let percent = min(100, max(0, Int((fraction * 100).rounded(.down))))
        let step = operation.reportingStepPercent
        let bucket = percent / step
        let bucketChanged = statusLogProgressBucketByOperation[key] != bucket
        let heartbeatDue: Bool
        if let heartbeatInterval, heartbeatInterval > 0 {
            let lastPosted = statusLogProgressLastPostedUptimeByOperation[key]
            heartbeatDue = lastPosted == nil || (now - (lastPosted ?? 0)) >= heartbeatInterval
        } else {
            heartbeatDue = false
        }
        guard requestChanged || stageChanged || bucketChanged || (heartbeatDue && (detailChanged || percent < 100)) else {
            return nil
        }
        statusLogProgressBucketByOperation[key] = bucket
        statusLogProgressLastPostedUptimeByOperation[key] = now
        if let stageKey {
            statusLogProgressLastStageByOperation[key] = stageKey
        }
        if let detailCount {
            statusLogProgressLastDetailCountByOperation[key] = detailCount
        }
        return bucketChanged && !stageChanged && !heartbeatDue ? bucket * step : percent
    }

    private func resetStatusLogProgressState(for operation: StatusLogProgressOperation, requestID: UUID?) {
        let key = operation.rawValue
        statusLogProgressRequestIDByOperation[key] = requestID
        statusLogProgressBucketByOperation[key] = nil
        statusLogProgressLastPostedUptimeByOperation[key] = nil
        statusLogProgressLastStageByOperation[key] = nil
        statusLogProgressLastDetailCountByOperation[key] = nil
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

    // MARK: - Cut analysis

    func reportCutAnalysisStarted(requestID: UUID) {
        guard !isBatchCaptionQueueWorker else { return }
        resetStatusLogProgressState(for: .cutAnalysis, requestID: requestID)
        EditorStatusEventCenter.post(AppUIStrings.cutAnalysisStartingStatusMessage)
    }

    func reportCutAnalysisProgress(
        requestID: UUID,
        fraction: Double,
        detectedCutCount: Int,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        guard !isBatchCaptionQueueWorker else { return }
        let safeCount = max(0, detectedCutCount)
        let stageKey = safeCount > 0 ? "with_count" : "percent_only"
        guard let percent = statusLogProgressPercentToReport(
            operation: .cutAnalysis,
            fraction: fraction,
            requestID: requestID,
            stageKey: stageKey,
            detailCount: safeCount,
            now: now,
            heartbeatInterval: 5.0
        ) else {
            return
        }
        if safeCount > 0 {
            EditorStatusEventCenter.post(
                AppUIStrings.cutAnalysisProgressWithCountTemplate,
                replacements: [
                    "{percent}": String(percent),
                    "{count}": String(safeCount)
                ]
            )
        } else {
            EditorStatusEventCenter.post(
                AppUIStrings.cutAnalysisProgressTemplate,
                replacements: ["{percent}": String(percent)]
            )
        }
    }

    // MARK: - Auto Caption (Whisper / Apple Speech / Cohere / Cartesia / ElevenLabs)

    func reportAutoCaptionStarted(requestID: UUID) {
        guard !isBatchCaptionQueueWorker else { return }
        resetStatusLogProgressState(for: .autoCaption, requestID: requestID)
        EditorStatusEventCenter.post(AppUIStrings.autoCaptionStartingStatusMessage)
    }

    func reportAutoCaptionModelLoading(requestID: UUID) {
        guard !isBatchCaptionQueueWorker else { return }
        EditorStatusEventCenter.post(AppUIStrings.autoCaptionModelLoadingStatusMessage)
        statusLogProgressLastStageByOperation[StatusLogProgressOperation.autoCaption.rawValue] = "model_loading"
        statusLogProgressRequestIDByOperation[StatusLogProgressOperation.autoCaption.rawValue] = requestID
        statusLogProgressLastPostedUptimeByOperation[StatusLogProgressOperation.autoCaption.rawValue] =
            ProcessInfo.processInfo.systemUptime
    }

    func reportAutoCaptionProgress(
        requestID: UUID,
        fraction: Double,
        stageTemplate: String = AppUIStrings.autoCaptionStatusProgressTemplate,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        guard !isBatchCaptionQueueWorker else { return }
        guard let percent = statusLogProgressPercentToReport(
            operation: .autoCaption,
            fraction: fraction,
            requestID: requestID,
            stageKey: stageTemplate,
            now: now,
            heartbeatInterval: 4.0
        ) else {
            return
        }
        EditorStatusEventCenter.post(
            stageTemplate,
            replacements: ["{percent}": String(percent)]
        )
    }

    // MARK: - Voice regions (VAD)

    func reportVADStarted(requestID: UUID) {
        guard !isBatchCaptionQueueWorker else { return }
        resetStatusLogProgressState(for: .vad, requestID: requestID)
        EditorStatusEventCenter.post(AppUIStrings.vadStartingStatusMessage)
    }

    func reportVADProgress(
        requestID: UUID,
        fraction: Double,
        now: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        guard !isBatchCaptionQueueWorker else { return }
        guard let percent = statusLogProgressPercentToReport(
            operation: .vad,
            fraction: fraction,
            requestID: requestID,
            now: now,
            heartbeatInterval: 5.0
        ) else {
            return
        }
        EditorStatusEventCenter.post(
            AppUIStrings.vadProgressTemplate,
            replacements: ["{percent}": String(percent)]
        )
    }

    func reportVADCompleted(speechRangeCount: Int) {
        guard !isBatchCaptionQueueWorker else { return }
        if speechRangeCount > 0 {
            EditorStatusEventCenter.post(
                AppUIStrings.vadCompletedStatusTemplate,
                replacements: ["{count}": String(speechRangeCount)]
            )
        } else {
            EditorStatusEventCenter.post(AppUIStrings.vadCompletedEmptyStatusMessage)
        }
    }

    func reportVADFailed() {
        guard !isBatchCaptionQueueWorker else { return }
        EditorStatusEventCenter.post(AppUIStrings.vadFailedStatusMessage)
    }
}
