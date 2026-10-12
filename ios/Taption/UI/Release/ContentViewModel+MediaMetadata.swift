import AVFoundation
import Foundation

extension ContentViewModel {
        /// Sources the 영상 정보 popup reads metadata from, each paired with the
        /// runtime asset this model already resolved for it.
        ///
        /// Owner (build 39, device): a project reopen attaches runtime media
        /// without running the media-open metadata sweep, so the popup has to
        /// read the source itself. A Photos-backed clip carries a `ph://`
        /// `sourceURL` that `AVURLAsset` cannot open, which is why the runtime
        /// asset — not the URL — is the load input here.
        var videoInfoSourceReferences: [VideoInfoUsedSourceReference] {
            var assetsBySourceKey: [String: AVAsset] = [:]
            for clip in nleTimelineClips {
                let key = VideoPresentationState.usedVideoSourceKey(for: clip)
                guard assetsBySourceKey[key] == nil,
                      let asset = nleRuntimeAssetByClipID[clip.id] else { continue }
                assetsBySourceKey[key] = asset
            }
            return videoState.usedVideoSourceReferences(for: nleTimelineClips).map { reference in
                VideoInfoUsedSourceReference(
                    key: reference.key,
                    url: reference.url,
                    asset: assetsBySourceKey[reference.key]
                )
            }
        }

        func applyVideoMetadata(_ metadata: VideoFileMetadata, sourceName: String) {
            let fps = FrameClockSync.normalizeFPS(metadata.fps)
            let totalFrames = FrameClockSync.frameCount(duration: metadata.duration, fps: fps)
            videoState = VideoPresentationState(
                currentTime: 0,
                duration: FrameClockSync.time(for: totalFrames, fps: fps),
                currentFrame: 0,
                totalFrames: totalFrames,
                fps: fps,
                resolution: metadata.resolution,
                sourceName: sourceName,
                details: metadata.details,
                sourceTimecode: metadata.sourceTimecode
            )
            playbackController.updateSourceFPS(fps)
            if needsPostMetadataImportedSubtitleNormalization {
                let quantized = quantizeSubtitleSegments(subtitles, fps: fps)
                let normalized = absorbingShortImportedSilenceGaps(in: quantized, fps: fps)
                subtitles = automaticallyAlignedImportedSubtitles(
                    normalized,
                    context: "video_metadata"
                )
                needsPostMetadataImportedSubtitleNormalization = false
                // Source-subtitle structure: a subtitle file opened BEFORE its
                // video deferred ingest until this metadata arrived; the frame
                // grid is now known, so the file registers as source truth.
                // Gated no-op for legacy sessions.
                registerImportedSubtitleFileSourceDomainIfPossible(context: "video_metadata")
            }
            if !waveformCache.isEmpty {
                waveformCache = waveformCache.updatingDescriptor(
                    duration: videoState.durationFrameTime,
                    fps: videoState.fps,
                    sourceID: sourceName
                )
            }
            snapSpeechRangesToFPS(fps)
            timelineCutBoundaryCandidates = .empty
            timelineMarkers = .empty
            // Beta-device fixtures stage deterministic markers BEFORE async
            // metadata lands; restage after this reset so the staged marker
            // popup state (663 4-B) survives metadata arrival. No-op outside
            // TAPTION_BETA_DEVICE_TEST runs.
            #if TAPTION_TESTS_APP
            stageBetaDeviceTestMarkersIfNeeded(reason: "video_metadata_reset")
            #endif
            logAutomation(
                "cut_boundary_candidate_store_updated",
                fields: [
                    "source": .string("plain_video"),
                    "status": .string("pending_low_resolution_prescan"),
                    "total_frames": .int(totalFrames),
                    "candidate_count": .int(0),
                    "cut_exact_candidate_count": .int(0),
                    "cut_detected_candidate_count": .int(0),
                    "immutable_candidate_array": .bool(true),
                    "drag_time_analysis_count": .int(0)
                ]
            )
            logAutomation(
                "media_codec_route_diagnostic",
                fields: Self.appendingCodecRouteAutomationFields(
                    to: [
                        "status": .string("ok"),
                        "source": .string("video_metadata"),
                        "source_codec": .string(metadata.details.codec ?? AppUIStrings.videoInfoUnknownValue),
                        "source_name": .string(sourceName)
                    ],
                    sourceCodecLabel: metadata.details.codec
                )
            )
            applyPendingNLETimelineMediaOpenIfNeeded(
                requestID: metadataRequestID,
                metadata: metadata,
                sourceName: sourceName
            )
            applyFrameQuantizationOverlapCorrectionIfNeeded(context: "video_metadata")
            autoRepairImportedSubtitleErrorsIfNeeded(context: "video_metadata")
            createPreloadedVoiceInputPlaceholderIfNeeded()
            prewarmLoadedProjectEditingRuntime(source: "media_metadata_apply")
            applyForcedGlobalCanvasOverlapIfNeeded()
            ensureVADDisplayAnalysisIfNeeded(reason: "media_metadata_ready")
        }

        /// Phase-2 apply for the staged metadata load: patches the display-only
        /// extended metadata (video-info popup fields, codec label, source
        /// timecode) into the already-presented timeline state. Never touches
        /// duration/fps/totalFrames — those applied exactly in phase 1, so
        /// frame identity (NLE clip `mediaFrameCount`, waveform identity,
        /// frame sidecars) is untouched by this late arrival.
        func applyVideoMetadataDetails(
            _ details: VideoFileExtendedMetadata,
            sourceTimecode: VideoSourceTimecode?,
            sourceName: String
        ) {
            var updatedState = videoState
            updatedState.details = details
            updatedState.sourceTimecode = sourceTimecode
            videoState = updatedState
            logAutomation(
                "media_codec_route_diagnostic",
                fields: Self.appendingCodecRouteAutomationFields(
                    to: [
                        "status": .string("ok"),
                        "source": .string("video_metadata_details"),
                        "source_codec": .string(details.codec ?? AppUIStrings.videoInfoUnknownValue),
                        "source_name": .string(sourceName)
                    ],
                    sourceCodecLabel: details.codec
                )
            )
        }

        /// One `media_metadata_load_stage` row per staged-load stage plus a
        /// `<phase>_total` summary row (total includes executor hops around the
        /// load, so `total - sum(stages)` exposes scheduling latency).
        func logMediaMetadataLoadStages(
            _ timings: [VideoFileMetadataStageTiming],
            phase: String,
            phaseElapsedMilliseconds: Int,
            deferredDelayMilliseconds: Int,
            sourceName: String
        ) {
            for timing in timings {
                logAutomation(
                    "media_metadata_load_stage",
                    fields: [
                        "stage": .string(timing.stage),
                        "phase": .string(phase),
                        "elapsed_ms": .int(timing.elapsedMilliseconds),
                        "source_name": .string(sourceName),
                        "status": .string("ok")
                    ]
                )
            }
            logAutomation(
                "media_metadata_load_stage",
                fields: [
                    "stage": .string("\(phase)_total"),
                    "phase": .string(phase),
                    "elapsed_ms": .int(phaseElapsedMilliseconds),
                    "deferred_delay_ms": .int(deferredDelayMilliseconds),
                    "source_name": .string(sourceName),
                    "status": .string("ok")
                ]
            )
        }

        nonisolated static func mediaMetadataElapsedMilliseconds(since startedAt: TimeInterval) -> Int {
            max(0, Int(((ProcessInfo.processInfo.systemUptime - startedAt) * 1000).rounded()))
        }

        func applyProjectTimelineMetadata(_ mappedFields: AISSProjectMappedFields) {
            cancelBackgroundCutBoundaryDetection(reason: "project_timeline_metadata")
            let fps = FrameClockSync.normalizeFPS(mappedFields.primaryFPS)
            let totalFrames = max(0, mappedFields.totalFrames)
            let initialFrame = mappedFields.lastPlayheadFrame
            videoState = VideoPresentationState(
                currentTime: FrameClockSync.time(for: initialFrame, fps: fps),
                duration: mappedFields.totalDuration,
                currentFrame: initialFrame,
                totalFrames: totalFrames,
                fps: fps,
                resolution: mappedFields.mediaAsset?.sourceSize ?? .zero,
                sourceName: mappedFields.mediaAsset?.displayName ?? mappedFields.title
            )
            if initialFrame > 0 {
                seek(toFrame: initialFrame, exact: true, clearsSelection: false)
            }
            if !waveformCache.isEmpty {
                waveformCache = waveformCache.updatingDescriptor(
                    duration: videoState.durationFrameTime,
                    fps: videoState.fps,
                    sourceID: videoState.sourceName
                )
            }
            snapSpeechRangesToFPS(fps)
            let cutBoundaryStore = TimelineCutBoundaryCandidateStore.projectMetadata(
                clips: mappedFields.clips,
                cutBoundaries: mappedFields.cutBoundaries,
                totalFrames: totalFrames
            )
            replaceNLETimeline(
                with: mappedFields.clips,
                selectedClipID: mappedFields.selectedNLEClipID ?? mappedFields.clips.first?.id,
                primaryFPS: fps
            )
            timelineCutBoundaryCandidates = cutBoundaryStore
            applyLoadedProjectMarkers(mappedFields.markers)
            logAutomation(
                "cut_boundary_candidate_store_updated",
                fields: [
                    "source": .string("project_clip_metadata"),
                    "status": .string(cutBoundaryStore.isEmpty ? "empty_no_stitched_clip_boundaries" : "ok"),
                    "clip_count": .int(mappedFields.clips.count),
                    "project_cut_boundary_count": .int(mappedFields.cutBoundaries.count),
                    "total_frames": .int(totalFrames),
                    "candidate_count": .int(cutBoundaryStore.count),
                    "cut_exact_candidate_count": .int(cutBoundaryStore.exactCount),
                    "cut_detected_candidate_count": .int(cutBoundaryStore.detectedCount),
                    "immutable_candidate_array": .bool(true),
                    "drag_time_analysis_count": .int(0)
                ]
            )
            createPreloadedVoiceInputPlaceholderIfNeeded()
        }
}
