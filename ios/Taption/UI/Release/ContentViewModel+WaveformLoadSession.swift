import Foundation

/// Waveform and VAD media-load request lifecycle.
///
/// This owner cancels prior work and initializes the next request context.
/// File and asset start scheduling belongs to its dedicated owner.
extension ContentViewModel {

        /// Cancels only the waveform PEAKS load. A peaks reload must use this:
        /// a manual VAD run, pending or running, belongs to its own request.
        func cancelWaveformPeaksLoad() {
            deferredWaveformStartTask?.cancel()
            deferredWaveformStartTask = nil
            waveformCachedPreviewTask?.cancel()
            waveformCachedPreviewTask = nil
            waveformLoadTask?.cancel()
            waveformLoadTask = nil
            waveformProgressApplicationState.reset()
            waveformPartialReadyUptime = nil
        }

        func cancelWaveformLoad(resetState: Bool) {
            let cancelledSpeechRegionWork = waveformSpeechRegionSession.loadTask != nil
                || waveformSpeechRegionCombinedLoadTask != nil
                || waveformSpeechRegionSession.continuedAnalysisLease != nil
            cancelWaveformPeaksLoad()
            waveformSpeechRegionCombinedLoadTask?.cancel()
            waveformSpeechRegionCombinedLoadTask = nil
            waveformSpeechRegionSession.cancel(resetRequestID: resetState)
            if cancelledSpeechRegionWork {
                finishWaveformVADContinuedAnalysis(success: false)
            }
            resetWaveformSpeechRegionDisplayProgress()
            if resetState {
                waveformLoadState = .idle
                waveformSpeechRegionLoadState = .idle
            } else if case .loading(let requestID, _) = waveformSpeechRegionLoadState {
                // Nothing is left to finish the lane once its work is cancelled.
                waveformSpeechRegionLoadState = .cancelled(requestID: requestID)
            }
        }


        func beginMediaLoadSession() -> MediaLoadSessionContext {
            cancelBackgroundCutBoundaryDetection(
                reason: "media_load_session_started",
                restoresProgressivePlayback: false
            )
            let metadataRequestID = UUID()
            self.metadataRequestID = metadataRequestID
            metadataLoadTask?.cancel()
            cancelWaveformLoad(resetState: false)

            let waveformRequestID = UUID()
            self.waveformRequestID = waveformRequestID
            waveformProgressApplicationState.reset(for: waveformRequestID)
            waveformPartialReadyUptime = nil
            let speechRegionRequestID: UUID? = nil

            let priorWaveformPeakCount = waveformPeaks.count
            let priorWaveformCacheLevelCount = waveformCache.levels.count
            let priorSpeechRangeCount = waveformSpeechRanges.count
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: waveformRequestID)
            )
            waveformSpeechRanges = []
            waveformSpeechRegionLoadState = .idle
            resetWaveformSpeechRegionDisplayProgress()
            if priorWaveformPeakCount > 0
                || priorWaveformCacheLevelCount > 0
                || priorSpeechRangeCount > 0 {
                logAutomation(
                    "project_open_waveform_surface_cleared",
                    fields: fieldsWithProjectOpenTrace([
                        "waveform_request_id": .string(waveformRequestID.uuidString),
                        "prior_waveform_peak_count": .int(priorWaveformPeakCount),
                        "prior_waveform_cache_level_count": .int(priorWaveformCacheLevelCount),
                        "prior_speech_range_count": .int(priorSpeechRangeCount),
                        "status": .string("hidden_until_complete")
                    ], context: currentProjectOpenTraceContext())
                )
            }

            markProjectOpenMediaAttachStartedIfNeeded(
                source: "media_load_session",
                requestID: metadataRequestID
            )
            return MediaLoadSessionContext(
                metadataRequestID: metadataRequestID,
                waveformRequestID: waveformRequestID,
                speechRegionRequestID: speechRegionRequestID
            )
        }

}
