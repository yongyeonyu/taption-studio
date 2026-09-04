@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechRuntimeKit
import UIKit

extension ContentViewModel {
    func prepareWhisperRecognitionVADWindowPlan(
        mediaURL: URL,
        duration: TimeInterval,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache? = nil,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault,
        requestID: UUID? = nil
    ) async -> WhisperRecognitionVADWindowPlan {
        func isCurrentRequest() -> Bool {
            requestID.map(isCurrentWhisperRecognitionRequest) ?? true
        }
        guard isCurrentRequest() else {
            return Self.staleWhisperRecognitionVADWindowPlan(
                duration: duration,
                vadWindowPolicy: vadWindowPolicy
            )
        }
        let cachedRanges = Self.whisperRecognitionVADSpeechRanges(
            from: waveformSpeechRanges,
            duration: duration
        )
        let transcriptSnapshot = transcriptStore.snapshot
        if !cachedRanges.isEmpty,
           let cachedProvenance = transcriptSnapshot.provenances.first(where: {
                $0.purpose == "vad_silence_boundaries"
            }) {
            let plan = Self.whisperRecognitionVADWindowPlan(
                source: "waveform_loaded_ranges",
                rawRanges: waveformSpeechRanges,
                speechRanges: cachedRanges,
                duration: duration,
                elapsed: 0,
                detectorLabel: "Waveform VAD",
                detectorSource: "waveform_cache",
                provenance: cachedProvenance,
                usesSharedClipAudioCache: false,
                sharedClipAudioCacheElapsed: 0,
                vadWindowPolicy: vadWindowPolicy
            )
            guard isCurrentRequest() else {
                return Self.staleWhisperRecognitionVADWindowPlan(
                    duration: duration,
                    vadWindowPolicy: vadWindowPolicy
                )
            }
            let fields = Self.whisperRecognitionVADFields(plan)
            whisperProgressiveLatestVADMetricFields = fields
            logAutomation("whisper_menu_vad_completed", fields: fields)
            return plan
        }

        if case .loading = waveformSpeechRegionLoadState,
           let existingTask = waveformSpeechRegionSession.loadTask {
            logAutomation(
                "whisper_menu_vad_started",
                fields: [
                    "vad_source": .string("waveform_existing_task"),
                    "status": .string("started")
                ]
            )
            let startedAt = ProcessInfo.processInfo.systemUptime
            let result = await existingTask.value
            return applyWhisperRecognitionVADResult(
                result,
                source: "waveform_existing_task",
                duration: duration,
                elapsedOverride: ProcessInfo.processInfo.systemUptime - startedAt,
                vadWindowPolicy: vadWindowPolicy,
                requestID: requestID
            )
        }

        let speechRegionRequestID = UUID()
        let vadURL = sharedClipAudioCache?.audioResult.audioURL ?? mediaURL
        let vadSource = sharedClipAudioCache == nil ? "speech_region_loader" : "shared_clip_audio_cache"
        let request = WaveformSpeechRegionLoadRequest(
            requestID: speechRegionRequestID,
            url: vadURL,
            sourceID: mediaURL.lastPathComponent,
            durationHint: duration > 0 ? duration : nil,
            // `vadURL` can be an extracted audio-only file with no video track;
            // without this hint the mapper silently falls back to 30 fps.
            fps: videoState.fps,
            sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings,
            noiseSuppressionEnabled: editorInterfaceSettings.waveformVADNoiseSuppressionEnabled
        )
        logAutomation(
            "whisper_menu_vad_started",
            fields: [
                "vad_source": .string(vadSource),
                "media_filename": .string(mediaURL.lastPathComponent),
                "noise_suppression": .string(request.noiseSuppressionEnabled ? "webrtc_apm_moderate" : "off"),
                "vad_uses_shared_clip_audio_cache": .bool(sharedClipAudioCache != nil),
                "vad_shared_clip_audio_cache_elapsed_sec": .double(sharedClipAudioCache?.elapsed ?? 0),
                "status": .string("started")
            ]
        )
        let startedAt = ProcessInfo.processInfo.systemUptime
        let result = await speechRegionLoader(request).value
        return applyWhisperRecognitionVADResult(
            result,
            source: vadSource,
            duration: duration,
            elapsedOverride: ProcessInfo.processInfo.systemUptime - startedAt,
            usesSharedClipAudioCache: sharedClipAudioCache != nil,
            sharedClipAudioCacheElapsed: sharedClipAudioCache?.elapsed ?? 0,
            vadWindowPolicy: vadWindowPolicy,
            requestID: requestID
        )
    }

    private func applyWhisperRecognitionVADResult(
        _ result: WaveformSpeechRegionLoadResult,
        source: String,
        duration: TimeInterval,
        elapsedOverride: TimeInterval? = nil,
        usesSharedClipAudioCache: Bool = false,
        sharedClipAudioCacheElapsed: TimeInterval = 0,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault,
        requestID: UUID? = nil
    ) -> WhisperRecognitionVADWindowPlan {
        let isCurrentRequest = requestID.map(isCurrentWhisperRecognitionRequest) ?? true
        let elapsed = max(0, elapsedOverride ?? (Double(result.elapsedMilliseconds) / 1000))
        if result.isCancelled {
            let plan = WhisperRecognitionVADWindowPlan(
                runtimeStatus: "cancelled",
                source: source,
                vadWindowPolicy: vadWindowPolicy,
                speechRanges: [],
                rawRangeCount: result.extraction.speechRanges.count,
                rangeCount: 0,
                coverage: 0,
                duration: max(0, duration),
                elapsed: elapsed,
                detectorLabel: result.extraction.detectorLabel,
                detectorSource: result.extraction.detectorSource,
                failureCategory: "cancelled",
                provenance: result.extraction.provenance,
                usesSharedClipAudioCache: usesSharedClipAudioCache,
                sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed
            )
            guard isCurrentRequest else { return plan }
            let fields = Self.whisperRecognitionVADFields(plan)
            whisperProgressiveLatestVADMetricFields = fields
            logAutomation("whisper_menu_vad_cancelled", fields: fields)
            return plan
        }
        if result.extraction.failureDescription != nil {
            let plan = WhisperRecognitionVADWindowPlan(
                runtimeStatus: "unavailable",
                source: source,
                vadWindowPolicy: vadWindowPolicy,
                speechRanges: [],
                rawRangeCount: result.extraction.speechRanges.count,
                rangeCount: 0,
                coverage: 0,
                duration: max(0, duration),
                elapsed: elapsed,
                detectorLabel: result.extraction.detectorLabel,
                detectorSource: result.extraction.detectorSource,
                failureCategory: result.extraction.failureDescription,
                usesSharedClipAudioCache: usesSharedClipAudioCache,
                sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed
            )
            guard isCurrentRequest else { return plan }
            let fields = Self.whisperRecognitionVADFields(plan)
            whisperProgressiveLatestVADMetricFields = fields
            logAutomation("whisper_menu_vad_failed", fields: fields)
            return plan
        }

        let speechRanges = Self.whisperRecognitionVADSpeechRanges(
            from: result.extraction.speechRanges,
            duration: duration
        )
        let plan = Self.whisperRecognitionVADWindowPlan(
            source: source,
            rawRanges: result.extraction.speechRanges,
            speechRanges: speechRanges,
            duration: duration,
            elapsed: elapsed,
            detectorLabel: result.extraction.detectorLabel,
            detectorSource: result.extraction.detectorSource,
            provenance: result.extraction.provenance,
            usesSharedClipAudioCache: usesSharedClipAudioCache,
            sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed,
            vadWindowPolicy: vadWindowPolicy
        )
        guard isCurrentRequest else { return plan }
        let fields = Self.whisperRecognitionVADFields(plan)
        whisperProgressiveLatestVADMetricFields = fields
        logAutomation("whisper_menu_vad_completed", fields: fields)
        return plan
    }

    private static func staleWhisperRecognitionVADWindowPlan(
        duration: TimeInterval,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID
    ) -> WhisperRecognitionVADWindowPlan {
        WhisperRecognitionVADWindowPlan(
            runtimeStatus: "cancelled",
            source: "stale_recognition_request",
            vadWindowPolicy: vadWindowPolicy,
            speechRanges: [],
            rawRangeCount: 0,
            rangeCount: 0,
            coverage: 0,
            duration: max(0, duration),
            elapsed: 0,
            detectorLabel: "",
            detectorSource: "",
            failureCategory: "stale_recognition_request",
            usesSharedClipAudioCache: false,
            sharedClipAudioCacheElapsed: 0
        )
    }

    static func whisperRecognitionVADWindowPlan(
        source: String,
        rawRanges: [WaveformSpeechRange],
        speechRanges: [RecognitionTimeRange],
        duration: TimeInterval,
        elapsed: TimeInterval,
        detectorLabel: String,
        detectorSource: String,
        provenance: SpeechAnalysisProvenance? = nil,
        usesSharedClipAudioCache: Bool = false,
        sharedClipAudioCacheElapsed: TimeInterval = 0,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) -> WhisperRecognitionVADWindowPlan {
        let coverage = speechRanges.reduce(0) { total, range in
            total + max(0, range.end - range.start)
        }
        return WhisperRecognitionVADWindowPlan(
            runtimeStatus: speechRanges.isEmpty ? "empty" : "complete",
            source: source,
            vadWindowPolicy: vadWindowPolicy,
            speechRanges: speechRanges,
            rawRangeCount: rawRanges.count,
            rangeCount: speechRanges.count,
            coverage: coverage,
            duration: max(0, duration),
            elapsed: max(0, elapsed),
            detectorLabel: detectorLabel,
            detectorSource: detectorSource,
            provenance: provenance,
            usesSharedClipAudioCache: usesSharedClipAudioCache,
            sharedClipAudioCacheElapsed: max(0, sharedClipAudioCacheElapsed)
        )
    }

    static func whisperRecognitionDisabledVADWindowPlan(
        duration: TimeInterval
    ) -> WhisperRecognitionVADWindowPlan {
        WhisperRecognitionVADWindowPlan(
            runtimeStatus: "disabled",
            source: "proof_policy_disabled",
            vadWindowPolicy: .disabled,
            speechRanges: [],
            rawRangeCount: 0,
            rangeCount: 0,
            coverage: 0,
            duration: max(0, duration),
            elapsed: 0,
            detectorLabel: "",
            detectorSource: "",
            usesSharedClipAudioCache: false,
            sharedClipAudioCacheElapsed: 0
        )
    }

    static func whisperRecognitionVADFields(
        _ plan: WhisperRecognitionVADWindowPlan
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "vad_runtime_status": .string(plan.runtimeStatus),
            "vad_source": .string(plan.source),
            "vad_window_policy": .string(plan.vadWindowPolicy.rawValue),
            "vad_policy": .string(plan.vadWindowPolicy.rawValue),
            "vad_raw_range_count": .int(plan.rawRangeCount),
            "vad_range_count": .int(plan.rangeCount),
            "vad_segment_count": .int(plan.rangeCount),
            "vad_coverage_sec": .double(plan.coverage),
            "vad_coverage_ratio": .double(plan.coverageRatio),
            "vad_elapsed_sec": .double(plan.elapsed),
            "runtime_vad_elapsed_sec": .double(plan.elapsed),
            "vad_detector_label": .string(plan.detectorLabel),
            "vad_detector_source": .string(plan.detectorSource),
            "vad_uses_shared_clip_audio_cache": .bool(plan.usesSharedClipAudioCache),
            "vad_shared_clip_audio_cache_elapsed_sec": .double(plan.sharedClipAudioCacheElapsed),
            "status": .string(plan.runtimeStatus == "complete" || plan.runtimeStatus == "empty" ? "ok" : plan.runtimeStatus)
        ]
        if let failureCategory = plan.failureCategory {
            fields["vad_failure_category"] = .string(failureCategory)
        }
        return fields
    }

    nonisolated static func whisperRecognitionVADLaneStatus(
        _ runtimeStatus: String
    ) -> WhisperRecognitionEnsembleLaneStatus {
        switch runtimeStatus {
        case "complete", "empty":
            return .complete
        case "pending", "running":
            return .running
        case "disabled", "not_run":
            return .off
        case "cancelled", "failed", "unavailable":
            return .failed
        default:
            return .blocked
        }
    }
}
