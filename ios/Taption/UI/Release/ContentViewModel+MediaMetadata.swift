import Foundation

extension ContentViewModel {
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
