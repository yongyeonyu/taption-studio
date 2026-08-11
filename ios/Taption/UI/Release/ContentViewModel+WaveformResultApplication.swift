import Foundation
import os

extension ContentViewModel {

        func applyWaveformLoadResult(_ result: WaveformAsyncLoadResult, filename: String) {
            let applyStartedUptime = ProcessInfo.processInfo.systemUptime
            let applySignpost = PerfSignpost.waveformSignposter.beginAnimationInterval(
                PerfSignpost.WaveformPhase.loadApply.signpostName
            )
            // 660 attribution: `input_touch_trackpad_drag_summary` reported
            // 440.63 ms of the worst busy pass as `unattributed`. The waveform
            // apply is one of the few main-actor paths that can land inside a
            // gesture, so it now carries a name the probe can charge.
            MainActorStallProbe.shared.beginScope("waveform_load_apply")
            defer {
                MainActorStallProbe.shared.endScope("waveform_load_apply")
                PerfSignpost.waveformSignposter.endInterval(
                    PerfSignpost.WaveformPhase.loadApply.signpostName,
                    applySignpost
                )
            }
            guard waveformRequestID == result.requestID else {
                var rejectionFields = result.cacheDiagnostics.automationFields()
                rejectionFields["filename"] = .string(filename)
                rejectionFields["request_id"] = .string(
                    result.requestID.uuidString
                )
                rejectionFields["active_request_id"] = .string(
                    waveformRequestID.uuidString
                )
                rejectionFields["stale_result_rejected"] = .bool(true)
                logAutomation(
                    "waveform_cache_result_rejected",
                    fields: rejectionFields
                )
                return
            }
            waveformLoadTask = nil
            waveformProgressApplicationState.reset(for: result.requestID)
            if result.isCancelled {
                waveformLoadState = .cancelled(requestID: result.requestID)
                resumePendingCutBoundaryWaveformReadinessWaiter()
                var cancellationFields =
                    result.cacheDiagnostics.automationFields()
                cancellationFields["filename"] = .string(filename)
                cancellationFields["request_id"] = .string(
                    result.requestID.uuidString
                )
                cancellationFields["elapsed_ms"] = .int(
                    result.elapsedMilliseconds
                )
                cancellationFields["cache_source"] = .string(
                    result.cacheSource
                )
                cancellationFields["status"] = .string(
                    result.cacheSource == "stale_rejected"
                        ? "stale_rejected"
                        : "cancelled"
                )
                logAutomation(
                    "waveform_load_cancelled",
                    fields: cancellationFields
                )
                return
            }

            let resolvedWaveformPeaks = result.waveform.waveform
            // FrameClockSync deliberately represents an unknown/zero-duration
            // media placeholder as one frame. Do not let that synthetic 1/fps
            // duration overwrite the extractor's real fallback duration.
            let hasResolvedVideoDuration = videoState.totalFrames > 1
            let resolvedWaveformCache = result.cache.updatingDescriptor(
                duration: hasResolvedVideoDuration
                    ? videoState.durationFrameTime
                    : result.cache.descriptor.duration,
                fps: videoState.fps,
                sourceID: result.cache.descriptor.sourceID
            )
            let resolvedWaveformLoadState: WaveformLoadState = resolvedWaveformPeaks.isEmpty
                ? .empty(requestID: result.requestID)
                : .loaded(
                    requestID: result.requestID,
                    peakCount: resolvedWaveformPeaks.count,
                    cacheLevelCount: resolvedWaveformCache.levels.count
                )
            // The publish itself is the expensive half: one `replace` rebuilds
            // the whole waveform panel body (clip strip blocks, GPU scene
            // configuration, retained page, accessibility sentinel). Name it
            // separately from the rest of the apply so the device log can tell
            // "state assembly" from "SwiftUI invalidation" without a guess.
            MainActorStallProbe.measure("waveform_presentation_publish") {
                waveformPresentationStore.replace(
                    peaks: resolvedWaveformPeaks,
                    cache: resolvedWaveformCache,
                    loadState: resolvedWaveformLoadState
                )
            }
            resumePendingCutBoundaryWaveformReadinessWaiter()
            let mainActorApplyElapsedMS = max(
                0,
                (ProcessInfo.processInfo.systemUptime - applyStartedUptime) * 1_000
            )
            WaveformTimelineCoverageDiagnostics.record(
                reason: "waveform_loaded",
                peaks: resolvedWaveformPeaks,
                cache: resolvedWaveformCache,
                totalFrames: videoState.totalFrames,
                fps: videoState.normalizedFPS,
                speechRanges: waveformSpeechRanges
            )
            var loadedFields = result.cacheDiagnostics.automationFields()
            loadedFields["filename"] = .string(filename)
            loadedFields["request_id"] = .string(
                result.requestID.uuidString
            )
            loadedFields["peak_count"] = .int(waveformPeaks.count)
            loadedFields["source_peak_count"] = .int(
                result.waveform.waveform.count
            )
            loadedFields["cache_level_count"] = .int(
                waveformCache.levels.count
            )
            loadedFields["duration"] = .double(
                waveformCache.descriptor.duration
            )
            loadedFields["elapsed_ms"] = .int(result.elapsedMilliseconds)
            loadedFields["main_actor_apply_elapsed_ms"] = .double(
                (mainActorApplyElapsedMS * 100).rounded() / 100
            )
            loadedFields["async"] = .bool(true)
            loadedFields["cache_hit"] = .bool(result.cacheHit)
            loadedFields["cache_source"] = .string(result.cacheSource)
            loadedFields["state"] = .string(
                waveformLoadState.accessibilityValue
            )
            loadedFields["status"] = .string(
                result.waveform.waveform.isEmpty ? "empty" : "ok"
            )
            logAutomation("waveform_loaded", fields: loadedFields)
            // Promote the timeline waveform into source ("producer") domain so
            // the next trim re-slices instead of re-decoding.
            MainActorStallProbe.measure("waveform_source_peak_promote") {
                promoteWaveformPeaksToSourceDomainIfPossible(
                    result: result,
                    filename: filename
                )
            }
            if !resolvedWaveformPeaks.isEmpty,
               result.cacheSource != "project_bundle" {
                scheduleProjectBundledWaveformPeakSaveAfterLoad(
                    peaks: resolvedWaveformPeaks,
                    duration: resolvedWaveformCache.descriptor.duration,
                    filename: filename
                )
            }
            if waveformLoadState.usesFallbackTimeline {
                logAutomation(
                    "waveform_fallback_enabled",
                    fields: [
                        "filename": .string(filename),
                        "duration": .double(waveformCache.descriptor.duration),
                        "total_frames": .int(videoState.totalFrames),
                        "fps": .double(videoState.fps),
                        "status": .string("active")
                    ]
                )
            }
        }

}
