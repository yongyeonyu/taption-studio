import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

@MainActor
extension ContentViewModelTests {
    @Test func mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let firstRequestID = UUID()
        model.metadataRequestID = firstRequestID
        model.beginPendingNLETimelineMediaOpen(
            requestID: firstRequestID,
            source: .file(URL(fileURLWithPath: "/tmp/First.mov")),
            sourceName: "First.mov"
        )
        model.applyVideoMetadata(
            VideoFileMetadata(
                duration: 3,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                details: .empty,
                sourceTimecode: nil
            ),
            sourceName: "First.mov"
        )

        #expect(model.nleTimelinePrimaryFPS == 30)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.totalFrames == 90)

        let secondRequestID = UUID()
        model.metadataRequestID = secondRequestID
        model.beginPendingNLETimelineMediaOpen(
            requestID: secondRequestID,
            source: .file(URL(fileURLWithPath: "/tmp/Second.mov")),
            sourceName: "Second.mov"
        )
        model.applyVideoMetadata(
            VideoFileMetadata(
                duration: 2,
                fps: 24,
                resolution: CGSize(width: 1280, height: 720),
                details: .empty,
                sourceTimecode: nil
            ),
            sourceName: "Second.mov"
        )

        #expect(model.nleTimelinePrimaryFPS == 30)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.nleTimelineClips[1].sourceFrameCount == 48)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.totalFrames == 150)
        #expect(model.videoState.currentFrame == 90)
        #expect(model.videoState.sourceName == "2 clips")
        #expect(model.timelineCutBoundaryCandidates.count > 0)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated"
                && fields["mode"] == .string("append")
                && fields["clip_count"] == .int(2)
                && fields["selected_clip_id"] == .string("clip_1_second")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("multiclip_import_elapsed_ms", in: fields)
        })

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.currentFrame == 0)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_focus_changed"
                && fields["clip_id"] == .string("clip_0_first")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_focus_elapsed_ms", in: fields)
        })
        #expect(model.moveSelectedNLEClipFocus(.next))
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.currentFrame == 90)
        #expect(model.moveSelectedNLEClipFocus(.next))
        #expect(model.selectedNLEClipID == "clip_1_second")

        model.selectedNLEClipID = "missing_clip"
        model.videoState.currentFrame = 10_000
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        model.closeVideoOrDeleteFocusedNLEClip()
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.player != nil)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_delete_ignored"
                && fields["status"] == .string("no_selected_or_playhead_synced_clip")
                && fields["target_resolution"] == .string("none")
                && fields["clip_count"] == .int(2)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })

        model.selectedNLEClipID = "missing_clip"
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.closeVideoOrDeleteFocusedNLEClip()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first"])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.totalFrames == 90)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.videoState.sourceName == "First.mov")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["deleted_clip_id"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("playhead_synced_clip")
                && fields["clip_count_after"] == .int(1)
                && fields["focus_frame"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })
    }

    @Test func videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )

        model.selectedNLEClipID = "clip_0_first"
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.closeVideoOrDeleteFocusedNLEClip()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_close_button")
                && fields["deleted_clip_id"] == .string("clip_0_first")
                && fields["selected_clip_id_after"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("selected_clip")
                && fields["clip_count_after"] == .int(1)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })
    }

    @Test func videoCloseButtonDeletesPlayheadSyncedClipWhenNoClipIsSelected() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )

        model.selectedNLEClipID = nil
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        model.closeVideoOrDeleteFocusedNLEClip()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.player != nil)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_close_button")
                && fields["deleted_clip_id"] == .string("clip_1_second")
                && fields["playhead_synced_clip_id"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("playhead_synced_clip")
                && fields["clip_count_after"] == .int(1)
                && fields["focus_frame"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })
        #expect(!recorder.events.contains { event, _ in
            event == "video_closed"
        })
    }

    @Test func videoPlayerClipDeleteCleansSubtitlesSpeechRangesAndUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let firstSubtitleID = UUID()
        let shiftedSubtitleID = UUID()
        model.subtitles = [
            SubtitleSegment(id: firstSubtitleID, index: 1, start: 0.2, end: 0.8, text: "first one"),
            SubtitleSegment(index: 2, start: 2.4, end: 2.9, text: "first two"),
            SubtitleSegment(id: shiftedSubtitleID, index: 3, start: 3.2, end: 3.8, text: "second one"),
            SubtitleSegment(index: 4, start: 4.1, end: 4.8, text: "second two")
        ]
        model.selectedSubtitleID = firstSubtitleID
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.3, end: 1.0),
            WaveformSpeechRange(start: 2.9, end: 3.1),
            WaveformSpeechRange(start: 3.3, end: 3.7),
            WaveformSpeechRange(start: 4.0, end: 4.4)
        ]

        model.selectedNLEClipID = "clip_0_first"
        let confirmation = try #require(model.currentNLEClipDeletionConfirmation())
        #expect(confirmation.clipName == "First.mov")
        #expect(confirmation.subtitleCleanupCount == 2)
        #expect(confirmation.speechRangeCleanupCount == 2)

        #expect(model.deleteFocusedNLEClipFromVideoPlayer())

        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.selectedSubtitleID == nil)
        #expect(model.subtitles.map(\.text) == ["second one", "second two"])
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles.first?.id == shiftedSubtitleID)
        #expect(abs(model.subtitles[0].start - 0.2) < 0.0001)
        #expect(abs(model.subtitles[0].end - 0.8) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 1.8) < 0.0001)
        #expect(model.waveformSpeechRanges.count == 2)
        #expect(abs(model.waveformSpeechRanges[0].start - 0.3) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[0].end - 0.7) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[1].start - 1.0) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[1].end - 1.4) < 0.0001)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_clip_delete_button")
                && fields["deleted_clip_id"] == .string("clip_0_first")
                && fields["deleted_subtitle_count"] == .int(2)
                && fields["shifted_subtitle_count"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(2)
                && fields["shifted_speech_range_count"] == .int(2)
                && fields["removed_duration_ms"] == .int(3000)
                && hasNonnegativeOperationElapsed(fields)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.3, end: 1.0),
            WaveformSpeechRange(start: 2.9, end: 3.1),
            WaveformSpeechRange(start: 3.3, end: 3.7),
            WaveformSpeechRange(start: 4.0, end: 4.4)
        ])
        #expect(model.subtitles.map(\.text) == ["first one", "first two", "second one", "second two"])
    }

    @Test func repeatedTimelineRangeDeleteAndUndoKeepsShiftedSubtitlesOnFrameGridWithoutDrift() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let shiftedID = UUID()
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.2, end: 0.8, text: "removed"),
            SubtitleSegment(id: shiftedID, index: 2, start: 3.201, end: 3.799, text: "shifted")
        ]
        let original = model.subtitles
        var firstDeletedRange: ClosedRange<Int>?

        for _ in 0..<20 {
            model.selectedNLEClipID = "clip_0_first"
            #expect(model.deleteFocusedNLEClipFromVideoPlayer())
            let shifted = try #require(model.subtitles.first(where: { $0.id == shiftedID }))
            let shiftedRange = FrameClockSync.segmentFrameRange(for: shifted, fps: 30)
            #expect(shiftedRange == 6...24)
            if let firstDeletedRange {
                #expect(shiftedRange == firstDeletedRange)
            } else {
                firstDeletedRange = shiftedRange
            }

            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == original)
            #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
            #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        }
    }

    // Owner Phase 5 I3: deleting a clip must SPLIT a caption crossing the clip
    // boundary and keep only the portion outside the removed clip — the old
    // behaviour deleted the whole straddling caption.
    @Test func clipDeleteTrimsCaptionCrossingIntoDeletedClipInsteadOfRemovingIt() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(to: model, sourceName: "First.mov", duration: 3, fps: 30, resolution: CGSize(width: 1920, height: 1080))
        appendNLEMetadataClip(to: model, sourceName: "Second.mov", duration: 2, fps: 30, resolution: CGSize(width: 1280, height: 720))

        let anchorID = UUID()
        let straddlerID = UUID()
        model.subtitles = [
            SubtitleSegment(id: anchorID, index: 1, start: FrameClockSync.time(for: 6, fps: 30), end: FrameClockSync.time(for: 24, fps: 30), text: "anchor"),
            // Frames 84...102 straddle the first/second boundary at frame 90.
            SubtitleSegment(id: straddlerID, index: 2, start: FrameClockSync.time(for: 84, fps: 30), end: FrameClockSync.time(for: 102, fps: 30), text: "straddler")
        ]

        model.selectedNLEClipID = "clip_1_second"
        #expect(model.deleteFocusedNLEClipFromVideoPlayer())

        let realRows = model.subtitles.filter { !$0.isGap }
        #expect(realRows.map(\.text) == ["anchor", "straddler"])
        let straddler = try #require(realRows.first(where: { $0.id == straddlerID }))
        // The head that lived in the surviving first clip stays, trimmed to the
        // clip boundary (frame 90); the deleted-clip tail is dropped.
        #expect(FrameClockSync.segmentFrameRange(for: straddler, fps: 30) == 84...90)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["deleted_subtitle_count"] == .int(0)
                && fields["shifted_subtitle_count"] == .int(1)
        })
    }

    @Test func clipDeleteSplitsCaptionSpanningEntireDeletedMiddleClipIntoTwoRows() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(to: model, sourceName: "First.mov", duration: 2, fps: 30, resolution: CGSize(width: 1920, height: 1080))
        appendNLEMetadataClip(to: model, sourceName: "Middle.mov", duration: 1, fps: 30, resolution: CGSize(width: 1920, height: 1080))
        appendNLEMetadataClip(to: model, sourceName: "Third.mov", duration: 2, fps: 30, resolution: CGSize(width: 1920, height: 1080))

        let spanningID = UUID()
        model.subtitles = [
            // Frames 54...96 cover the first-clip tail, the whole middle clip
            // [60,90], and the third-clip head.
            SubtitleSegment(id: spanningID, index: 1, start: FrameClockSync.time(for: 54, fps: 30), end: FrameClockSync.time(for: 96, fps: 30), text: "spanning")
        ]

        model.selectedNLEClipID = "clip_1_middle"
        #expect(model.deleteFocusedNLEClipFromVideoPlayer())

        let realRows = model.subtitles.filter { !$0.isGap }.sorted {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30).lowerBound
                < FrameClockSync.segmentFrameRange(for: $1, fps: 30).lowerBound
        }
        // Split into two: the near half keeps the original id trimmed to the
        // deleted clip's leading boundary; the far half ripples left (removed 30
        // frames) and takes a fresh identity.
        #expect(realRows.count == 2)
        #expect(FrameClockSync.segmentFrameRange(for: realRows[0], fps: 30) == 54...60)
        #expect(realRows[0].id == spanningID)
        #expect(FrameClockSync.segmentFrameRange(for: realRows[1], fps: 30) == 60...66)
        #expect(realRows[1].id != spanningID)
    }

    @Test func videoPlayerClipDeleteExportSourceMatchesGapClosedTimeline() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        ))
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.8, text: "removed"),
            SubtitleSegment(index: 2, start: 1.2, end: 1.7, text: "export one"),
            SubtitleSegment(index: 3, start: 1.75, end: 1.95, text: "export two")
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.2, end: 0.6),
            WaveformSpeechRange(start: 1.2, end: 1.9)
        ]

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.deleteFocusedNLEClipFromVideoPlayer())
        // The append rebuild already logged this event name; wait for the
        // clip_delete rebuild specifically or the export source is still nil.
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"] == .string("clip_delete")
            }
        ))

        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("clip_delete")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(1))
        #expect(rebuildEvent?.1["timeline_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_segment_count"] == .int(1))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))

        guard case .runtimeAsset(let runtimeAsset)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected gap-closed runtime composition as export source after clip delete.")
            return
        }
        let exportVideoTracks = try await runtimeAsset.asset.loadTracks(withMediaType: .video)
        let exportVideoTrack = try #require(exportVideoTracks.first)
        let exportSegments = try await exportVideoTrack.load(.segments)
        #expect(exportSegments.count == 1)
        let exportDuration = try await runtimeAsset.asset.load(.duration).seconds
        #expect(abs(exportDuration - 1.0) < 0.05)
        #expect(runtimeAsset.displayName == "second.mov")
        #expect(!runtimeAsset.sourceID.contains("clip_0_first"))
        #expect(runtimeAsset.sourceID.contains("clip_1_second"))

        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        #expect(exportSubtitles.map(\.text) == ["export one", "export two"])
        #expect(abs((exportSubtitles.first?.start ?? -1) - 0.2) < 0.0001)
        #expect(abs((exportSubtitles.first?.end ?? -1) - 0.7) < 0.0001)
        let exportPlan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: exportSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: model.subtitleVideoExportLoadedVideoWidth,
            sourceDisplayName: runtimeAsset.displayName,
            fallbackBaseName: model.subtitleVideoExportBaseName,
            fps: model.videoState.normalizedFPS
        )
        #expect(exportPlan.totalFrames >= 28)
        // Export filenames are composed from the source stem (extension dropped).
        #expect(exportPlan.outputFilename == "second_자막.mov")
        // Tolerance compare: the gap-close shift leaves FP residue on the range.
        #expect(model.waveformSpeechRanges.count == 1)
        let shiftedRange = try #require(model.waveformSpeechRanges.first)
        #expect(abs(shiftedRange.start - 0.2) < 0.0001)
        #expect(abs(shiftedRange.end - 0.9) < 0.0001)
    }

    @Test func videoPlayerClipDeleteBurnedExportRendersGapClosedTimelineFile() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        ))
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.8, text: "removed"),
            SubtitleSegment(index: 2, start: 1.2, end: 1.7, text: "burned one"),
            SubtitleSegment(index: 3, start: 1.75, end: 1.95, text: "burned two")
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.2, end: 0.6),
            WaveformSpeechRange(start: 1.2, end: 1.9)
        ]

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.deleteFocusedNLEClipFromVideoPlayer())
        // Wait for the clip_delete rebuild specifically: the schedule call
        // nils the export override synchronously and only the async build
        // completion restores it.
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"] == .string("clip_delete")
            }
        ))

        let exportSource = try #require(model.burnedSubtitleVideoExportSource)
        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        #expect(exportSubtitles.map(\.text) == ["burned one", "burned two"])
        #expect(abs((exportSubtitles.first?.start ?? -1) - 0.2) < 0.0001)

        let progressRecorder = BurnedExportProgressRecorder()
        let (outputURL, plan) = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
            source: exportSource,
            subtitles: exportSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            fallbackBaseName: model.subtitleVideoExportBaseName,
            fps: model.videoState.normalizedFPS,
            reportProgress: { progress in
                await progressRecorder.append(progress)
            }
        )
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))
        let fileSize = try #require(
            FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
        )
        #expect(fileSize.int64Value > 0)
        let renderedAsset = AVURLAsset(url: outputURL)
        let renderedDuration = try await renderedAsset.load(.duration).seconds
        let renderedVideoTracks = try await renderedAsset.loadTracks(withMediaType: .video)
        #expect(renderedVideoTracks.count == 1)
        #expect(abs(renderedDuration - 1.0) < 0.25)
        #expect(abs(plan.duration - 1.0) < 0.05)
        // Export filenames are composed from the source stem (extension dropped).
        #expect(plan.outputFilename == "second_자막입힘.mov")
        #expect(await progressRecorder.hasSamples())
        // Tolerance compare: the gap-close shift leaves FP residue on the range.
        #expect(model.waveformSpeechRanges.count == 1)
        let shiftedRange = try #require(model.waveformSpeechRanges.first)
        #expect(abs(shiftedRange.start - 0.2) < 0.0001)
        #expect(abs(shiftedRange.end - 0.9) < 0.0001)
    }

    @Test func nleMultisourceWaveformReloadSkipsAutomaticVAD() async throws {
        let recorder = AutomationEventRecorder()
        var combinedLoaderCallCount = 0
        let model = ContentViewModel(
            previewMode: false,
            speechRegionAssetLoader: { request in
                return Task {
                    WaveformSpeechRegionLoadResult(
                        requestID: request.requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [],
                            duration: request.durationHint ?? 0,
                            detectorLabel: "unexpected",
                            detectorSource: "unexpected"
                        ),
                        elapsedMilliseconds: 0,
                        isCancelled: false
                    )
                }
            },
            waveformSpeechRegionCombinedAssetLoader: { request in
                combinedLoaderCallCount += 1
                return Task {
                    let waveform = WaveformAsyncLoader.makeResult(
                        requestID: request.waveformRequestID,
                        sourceID: request.sourceID,
                        durationHint: request.durationHint,
                        fps: request.fps,
                        waveform: WaveformPeakResult(waveform: [0.2, 0.8, 0.4], duration: 2),
                        elapsedMilliseconds: 6
                    )
                    let speechRegion = WaveformSpeechRegionLoadResult(
                        requestID: request.speechRegionRequestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [WaveformSpeechRange(start: 0.2, end: 0.9)],
                            duration: 2,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 6,
                        isCancelled: false
                    )
                    return WaveformSpeechRegionCombinedLoadResult(
                        waveform: waveform,
                        speechRegion: speechRegion,
                        usedCombinedReader: true,
                        cacheHit: false
                    )
                }
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: "nle|unit-test-cache"
        )

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "unit_test",
            cacheKey: "nle|unit-test-cache"
        )

        #expect(combinedLoaderCallCount == 0)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_reload_requested"
                && fields["load_mode"] == .string("waveform_only")
                && fields["cache_key"] == .string("nle|unit-test-cache")
                && fields["vad_enabled"] == .bool(false)
                && fields["speech_range_count"] == .int(0)
        })
    }

    @Test func nleMultisourceWaveformReloadCanPreserveExistingSpeechRangesWithoutVADReload() throws {
        let recorder = AutomationEventRecorder()
        var combinedLoaderCallCount = 0
        let model = ContentViewModel(
            previewMode: false,
            waveformSpeechRegionCombinedAssetLoader: { request in
                combinedLoaderCallCount += 1
                return Task {
                    WaveformSpeechRegionCombinedLoadResult(
                        waveform: WaveformAsyncLoader.makeResult(
                            requestID: request.waveformRequestID,
                            sourceID: request.sourceID,
                            durationHint: request.durationHint,
                            fps: request.fps,
                            waveform: WaveformPeakResult(waveform: [], duration: 0),
                            elapsedMilliseconds: 0
                        ),
                        speechRegion: WaveformSpeechRegionLoadResult(
                            requestID: request.speechRegionRequestID,
                            extraction: AudioSpeechRegionExtractionResult(
                                speechRanges: [],
                                duration: 0,
                                detectorLabel: "unexpected",
                                detectorSource: "unexpected"
                            ),
                            elapsedMilliseconds: 0,
                            isCancelled: false
                        ),
                        usedCombinedReader: true,
                        cacheHit: false
                    )
                }
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let preservedRanges = [WaveformSpeechRange(start: 0.3, end: 1.4)]
        model.waveformSpeechRanges = preservedRanges
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: "nle|preserve-vad"
        )

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "clip_split",
            cacheKey: "nle|preserve-vad",
            preservesExistingSpeechRanges: true
        )

        #expect(combinedLoaderCallCount == 0)
        #expect(model.waveformSpeechRanges == preservedRanges)
        #expect(model.waveformSpeechRegionLoadState.accessibilityValue == "loaded 1 ranges Reused VAD")
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_reload_requested"
                && fields["load_mode"] == .string("waveform_only_preserving_speech_region")
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count"] == .int(1)
                && fields["vad_enabled"] == .bool(false)
        })
    }

    @Test func selectedNLEClipMoveReordersAdjacentClipAndLogsLatency() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Third.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 960, height: 540)
        )
        #expect(model.focusNLEClip("clip_1_second"))
        let initialAvailability = try #require(model.selectedNLEClipMoveAvailability())
        #expect(initialAvailability.canMovePrevious == true)
        #expect(initialAvailability.canMoveNext == true)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.2, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.6)
        ]

        #expect(model.moveSelectedNLEClip(.previous))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_0_first", "clip_2_third"])
        #expect(model.nleTimelineClips.map(\.order) == [0, 1, 2])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60, 150])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150, 180])
        #expect(model.nleTimelineClips[0].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 48)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 90)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.totalFrames == 180)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.2, end: 0.6),
            WaveformSpeechRange(start: 2.5, end: 3.0),
            WaveformSpeechRange(start: 5.2, end: 5.6)
        ])
        let movedAvailability = try #require(model.selectedNLEClipMoveAvailability())
        #expect(movedAvailability.canMovePrevious == false)
        #expect(movedAvailability.canMoveNext == true)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_moved"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["moved_clip_id"] == .string("clip_1_second")
                && fields["displaced_clip_id"] == .string("clip_0_first")
                && fields["direction"] == .string("previous")
                && fields["from_index"] == .int(1)
                && fields["to_index"] == .int(0)
                && fields["timeline_start_frame"] == .int(0)
                && fields["timeline_end_frame"] == .int(60)
                && fields["timeline_total_frames"] == .int(180)
                && fields["clip_count_after"] == .int(3)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(3)
                && fields["speech_range_count_after"] == .int(3)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(2)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_move_elapsed_ms", in: fields)
        })

        #expect(model.moveSelectedNLEClip(.previous) == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_move_ignored"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["direction"] == .string("previous")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_move_elapsed_ms", in: fields)
        })
    }

    // Owner Phase 5 I4: drag-and-drop reorder to an arbitrary slot carries the
    // clip's captions with it and commits a single undo step.
    @Test func reorderSelectedNLEClipMovesToArbitrarySlotCarriesSubtitlesAndUndoRestores() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(to: model, sourceName: "First.mov", duration: 3, fps: 30, resolution: CGSize(width: 1920, height: 1080))
        appendNLEMetadataClip(to: model, sourceName: "Second.mov", duration: 2, fps: 30, resolution: CGSize(width: 1280, height: 720))
        appendNLEMetadataClip(to: model, sourceName: "Third.mov", duration: 1, fps: 30, resolution: CGSize(width: 960, height: 540))

        let firstCaptionID = UUID()
        let before = [
            SubtitleSegment(id: firstCaptionID, index: 1, start: FrameClockSync.time(for: 30, fps: 30), end: FrameClockSync.time(for: 60, fps: 30), text: "in first")
        ]
        model.subtitles = before

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.reorderSelectedNLEClip(toIndex: 2))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_2_third", "clip_0_first"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60, 90])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.statusMessage == AppUIStrings.nleClipMovedMessage)

        // The caption follows its clip's source content to the clip's new slot.
        let carried = try #require(model.subtitles.first(where: { $0.id == firstCaptionID }))
        #expect(FrameClockSync.segmentFrameRange(for: carried, fps: 30) == 120...150)

        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_reordered"
                && fields["moved_clip_id"] == .string("clip_0_first")
                && fields["from_index"] == .int(0)
                && fields["to_index"] == .int(2)
                && fields["clip_count_after"] == .int(3)
                && hasNonnegativeOperationElapsed(fields)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_2_third"])
        #expect(model.subtitles == before)

        // A no-op target index is rejected without logging a reorder.
        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.reorderSelectedNLEClip(toIndex: 0) == false)
        #expect(recorder.events.contains { event, _ in event == "nle_clip_reorder_ignored" })
    }

    @Test func selectedNLEClipGapSnapRipplesSubtitlesSpeechRangesAndUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let removedSubtitleID = UUID()
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.4, end: 0.9, text: "first"),
            SubtitleSegment(id: removedSubtitleID, index: 2, start: 2.2, end: 2.8, text: "gap"),
            SubtitleSegment(index: 3, start: 3.2, end: 3.8, text: "selected"),
            SubtitleSegment(index: 4, start: 5.1, end: 5.5, text: "after selected")
        ]
        model.selectedSubtitleID = removedSubtitleID
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.2, end: 2.6),
            WaveformSpeechRange(start: 3.1, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ]

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 30))
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150])
        // The trim itself deletes "gap" (source frames [66,84) cut from clip_0)
        // and speech range 2.2-2.6; the gap snap below has nothing left to delete.
        #expect(model.subtitles.map(\.text) == ["first", "selected", "after selected"])
        #expect(model.focusNLEClip("clip_1_second"))

        #expect(model.closeSelectedNLEClipPreviousGap(source: "test_gap_snap"))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 60)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.selectedSubtitleID == nil)
        #expect(model.subtitles.map(\.text) == ["first", "selected", "after selected"])
        #expect(model.subtitles.map(\.index) == [1, 2, 3])
        #expect(abs(model.subtitles[1].start - 2.2) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.8) < 0.0001)
        #expect(abs(model.subtitles[2].start - 5.1) < 0.0001)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.1, end: 2.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_gap_snapped"
                && fields["source"] == .string("test_gap_snap")
                && fields["clip_id"] == .string("clip_1_second")
                && fields["previous_clip_id"] == .string("clip_0_first")
                && fields["removed_gap_start_frame"] == .int(60)
                && fields["removed_gap_end_frame"] == .int(90)
                && fields["removed_gap_frame_count"] == .int(30)
                && fields["deleted_subtitle_count"] == .int(0)
                && fields["shifted_subtitle_count"] == .int(1)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(1)
                && fields["vad_reused"] == .bool(true)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_gap_snap_elapsed_ms", in: fields)
        })

        // Undo #1 → back to the post-trim state (gap snap undone; the trim's
        // deletions remain because they belong to the trim edit).
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150])
        #expect(model.subtitles.map(\.text) == ["first", "selected", "after selected"])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.1, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ])

        // Undo #2 → back to the original timeline (trim undone).
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.subtitles.map(\.text) == ["first", "gap", "selected", "after selected"])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.2, end: 2.6),
            WaveformSpeechRange(start: 3.1, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ])
    }

    @Test func selectedNLEClipGapSnapDeletesGapDwellingSubtitleAndSpeechRange() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 30))
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 120])

        // Rows/ranges are added AFTER the trim, so the one in the timeline gap
        // [1.0, 2.0) is owned by no clip: only the gap snap can delete it.
        let gapDwellerID = UUID()
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.2, end: 0.8, text: "before"),
            SubtitleSegment(id: gapDwellerID, index: 2, start: 1.1, end: 1.9, text: "gap dweller"),
            SubtitleSegment(index: 3, start: 2.2, end: 2.8, text: "after")
        ]
        model.selectedSubtitleID = gapDwellerID
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 1.25, end: 1.65),
            WaveformSpeechRange(start: 2.3, end: 2.7)
        ]

        #expect(model.focusNLEClip("clip_1_second"))
        #expect(model.closeSelectedNLEClipPreviousGap(source: "test_gap_dweller"))

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 30])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 90])
        #expect(model.subtitles.map(\.text) == ["before", "after"])
        #expect(abs(model.subtitles[1].start - 1.2) < 0.0001)
        #expect(abs(model.subtitles[1].end - 1.8) < 0.0001)
        #expect(model.selectedSubtitleID == nil)
        // Tolerance compare: the -1.0s shift leaves FP residue (2.3 - 1.0
        // == 1.2999999999999998), so exact range equality can never hold.
        #expect(model.waveformSpeechRanges.count == 1)
        let remainingRange = try #require(model.waveformSpeechRanges.first)
        #expect(abs(remainingRange.start - 1.3) < 0.0001)
        #expect(abs(remainingRange.end - 1.7) < 0.0001)
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_gap_snapped"
                && fields["source"] == .string("test_gap_dweller")
                && fields["deleted_subtitle_count"] == .int(1)
                && fields["shifted_subtitle_count"] == .int(1)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(1)
                && fields["removed_gap_frame_count"] == .int(30)
        })
    }

    @Test func selectedNLEClipGapSnapSaveReopenAndBurnedExportMatchClosedTimeline() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.2, end: 0.5, text: "first"),
            SubtitleSegment(index: 2, start: 0.75, end: 0.85, text: "gap"),
            SubtitleSegment(index: 3, start: 1.1, end: 1.4, text: "selected")
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.2, end: 0.5),
            WaveformSpeechRange(start: 0.75, end: 0.85),
            WaveformSpeechRange(start: 1.1, end: 1.4)
        ]

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 10))
        #expect(model.focusNLEClip("clip_1_second"))
        #expect(model.closeSelectedNLEClipPreviousGap(source: "test_gap_snap_export"))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("clip_gap_snap")
            }
        ))

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 20])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [20, 50])
        #expect(model.nleTimelineClips.map(\.sourceStartFrame) == [0, 0])
        #expect(model.nleTimelineClips.map(\.sourceEndFrame) == [20, 30])
        #expect(model.subtitles.map(\.text) == ["first", "selected"])
        #expect(abs(model.subtitles[1].start - (23.0 / 30.0)) < 0.001)
        #expect(abs(model.subtitles[1].end - (32.0 / 30.0)) < 0.001)
        #expect(model.waveformSpeechRanges.count == 2)
        #expect(abs(model.waveformSpeechRanges[1].start - (23.0 / 30.0)) < 0.001)
        #expect(abs(model.waveformSpeechRanges[1].end - (32.0 / 30.0)) < 0.001)

        guard case .runtimeAsset(let runtimeAsset)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected gap-snapped runtime composition as export source.")
            return
        }
        let exportDuration = try await runtimeAsset.asset.load(.duration).seconds
        #expect(abs(exportDuration - (50.0 / 30.0)) < 0.05)
        let exportVideoTracks = try await runtimeAsset.asset.loadTracks(withMediaType: .video)
        let exportVideoTrack = try #require(exportVideoTracks.first)
        let exportSegments = try await exportVideoTrack.load(.segments)
        #expect(exportSegments.count == 2)
        #expect(runtimeAsset.sourceID.contains("clip_0_first:0-20:0-20:30"))
        #expect(runtimeAsset.sourceID.contains("clip_1_second:20-50:0-30:30"))

        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        let progressRecorder = BurnedExportProgressRecorder()
        let (outputURL, plan) = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
            source: .runtimeAsset(runtimeAsset),
            subtitles: exportSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            fallbackBaseName: model.subtitleVideoExportBaseName,
            fps: model.videoState.normalizedFPS,
            reportProgress: { progress in
                await progressRecorder.append(progress)
            }
        )
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))
        let renderedAsset = AVURLAsset(url: outputURL)
        let renderedDuration = try await renderedAsset.load(.duration).seconds
        let renderedVideoTracks = try await renderedAsset.loadTracks(withMediaType: .video)
        #expect(renderedVideoTracks.count == 1)
        #expect(abs(renderedDuration - (50.0 / 30.0)) < 0.25)
        #expect(abs(plan.duration - (50.0 / 30.0)) < 0.05)
        #expect(await progressRecorder.hasSamples())

        let result = try #require(
            model.saveCurrentLocalProjectSnapshot(reason: "nle_gap_snap_roundtrip_test", updatesStatus: false)
        )
        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: result.projectURL)
        #expect(loaded.mappedFields.clips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(loaded.mappedFields.clips.map(\.timelineStartFrame) == [0, 20])
        #expect(loaded.mappedFields.clips.map(\.timelineEndFrame) == [20, 50])
        #expect(loaded.mappedFields.clips.map(\.sourceStartFrame) == [0, 0])
        #expect(loaded.mappedFields.clips.map(\.sourceEndFrame) == [20, 30])
        #expect(loaded.mappedFields.selectedNLEClipID == "clip_1_second")

        let reopenedRecorder = AutomationEventRecorder()
        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                reopenedRecorder.append(event, fields: fields)
            }
        )
        reopened.loadAISSProject(from: result.projectURL)
        #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == [0, 20])
        #expect(reopened.nleTimelineClips.map(\.timelineEndFrame) == [20, 50])
        #expect(reopened.nleTimelineClips.map(\.sourceEndFrame) == [20, 30])
        #expect(reopened.selectedNLEClipID == "clip_1_second")
        #expect(reopened.subtitles.map(\.text) == ["first", "selected"])
        #expect(await waitForAutomationEvent(
            reopenedRecorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("project_metadata")
            }
        ))
    }

    @Test func selectedNLEClipSplitCutsSingleManifestClipAtPlayhead() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )

        let originalClipID = try #require(model.nleTimelineClips.first?.id)
        let rightClipID = "\(originalClipID)_cut_60"

        #expect(model.splitNLEClip(originalClipID, atFrame: 60))

        #expect(model.nleTimelineClips.map(\.id) == [originalClipID, rightClipID])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(model.selectedNLEClipID == rightClipID)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split"
                && fields["clip_id"] == .string(originalClipID)
                && fields["right_clip_id"] == .string(rightClipID)
                && fields["split_frame"] == .int(60)
                && fields["clip_count_after"] == .int(2)
        })
    }

    @Test func selectedNLEClipSplitCutsManifestClipAtPlayhead() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_1_second_cut_120"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 150])
        #expect(model.nleTimelineClips.map(\.order) == [0, 1, 2])
        #expect(model.nleTimelineClips[1].sourceFrameCount == 24)
        #expect(model.nleTimelineClips[2].sourceFrameCount == 24)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 24)
        #expect(model.nleTimelineClips[2].sourceStartFrame == 24)
        #expect(model.nleTimelineClips[2].sourceEndFrame == 48)
        #expect(model.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(model.videoState.totalFrames == 150)
        #expect(model.videoState.currentFrame == 120)
        #expect(model.videoState.sourceName == "3 clips")
        #expect(model.timelineCutBoundaryCandidates.count > 0)
        let availability = try #require(model.selectedNLEClipAdjustmentAvailability(minimumFrameCount: 2))
        #expect(availability.clipID == "clip_1_second_cut_120")
        #expect(availability.canShortenLeading == true)
        #expect(availability.canShortenTrailing == true)
        #expect(availability.canLengthenLeading == true)
        #expect(availability.canLengthenTrailing == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["right_clip_id"] == .string("clip_1_second_cut_120")
                && fields["split_frame"] == .int(120)
                && fields["clip_count_after"] == .int(3)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_split_elapsed_ms", in: fields)
        })

        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 10,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 140])
        #expect(model.videoState.totalFrames == 140)
        #expect(model.videoState.currentFrame == 120)

        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .shorten,
                frameDelta: 10,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 130])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 140])
        #expect(model.videoState.currentFrame == 130)
        #expect(model.selectedNLEClipAdjustmentAvailability(minimumFrameCount: 2)?.canLengthenLeading == true)

        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .lengthen,
                frameDelta: 50,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 170])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[2].sourceEndFrame == 40)
        #expect(model.videoState.currentFrame == 130)
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 1,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 171])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second_cut_120")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("shorten")
                && fields["applied_frame_delta"] == .int(10)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_trim_adjust_elapsed_ms", in: fields)
        })
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second_cut_120")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("lengthen")
                && fields["applied_frame_delta"] == .int(1)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_trim_adjust_elapsed_ms", in: fields)
        })

        #expect(model.splitNLEClip("clip_1_second", atFrame: 90) == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split_ignored"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["split_frame"] == .int(90)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_split_elapsed_ms", in: fields)
        })
    }

    @Test func nleClipSplitSnapsNearbySubtitleEdgesToNewClipBoundaryAndUndoRestores() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let leftID = UUID()
        let rightID = UUID()
        model.subtitles = [
            SubtitleSegment(
                id: leftID,
                index: 1,
                start: FrameClockSync.time(for: 110, fps: 30),
                end: FrameClockSync.time(for: 118, fps: 30),
                text: "left edge"
            ),
            SubtitleSegment(
                id: rightID,
                index: 2,
                start: FrameClockSync.time(for: 122, fps: 30),
                end: FrameClockSync.time(for: 135, fps: 30),
                text: "right edge"
            )
        ]

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))

        let rangesAfterSplit = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: model.videoState.normalizedFPS)
        }
        #expect(rangesAfterSplit.map(\.lowerBound) == [110, 120])
        #expect(rangesAfterSplit.map(\.upperBound) == [120, 135])
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 120, maximumDistance: 0)?.kind == .exact)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split"
                && fields["split_frame"] == .int(120)
                && fields["snapped_subtitle_edge_count"] == .int(2)
        })

        #expect(model.undoSubtitleEdit())

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        let rangesAfterUndo = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: model.videoState.normalizedFPS)
        }
        #expect(rangesAfterUndo.map(\.lowerBound) == [110, 122])
        #expect(rangesAfterUndo.map(\.upperBound) == [118, 135])
        #expect(model.subtitles.map(\.id) == [leftID, rightID])
    }

    @Test func selectedNLEClipTrailingTrimSnapsClipBoundaryToNearbySubtitleEdge() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 30, fps: 30),
                end: FrameClockSync.time(for: 60, fps: 30),
                text: "subtitle edge"
            )
        ]
        model.selectedNLEClipID = "clip_0_single"

        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 55,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("shorten")
                && fields["requested_frame_delta"] == .int(55)
                && fields["applied_frame_delta"] == .int(60)
                && fields["clip_boundary_snapped"] == .bool(true)
                && fields["clip_boundary_snap_frame"] == .int(60)
                && fields["clip_boundary_snap_kind"] == .string("subtitle")
        })
    }

    @Test func selectedNLEClipTrailingTrimSnapsClipBoundaryToPlayhead() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        model.selectedNLEClipID = "clip_0_single"
        model.videoState.currentFrame = 70

        // Requested boundary 120 - 55 = 65; the playhead at 70 sits within
        // the default 6-frame magnet threshold and wins as a snap target.
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 55,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [70])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("shorten")
                && fields["requested_frame_delta"] == .int(55)
                && fields["applied_frame_delta"] == .int(50)
                && fields["clip_boundary_snapped"] == .bool(true)
                && fields["clip_boundary_snap_frame"] == .int(70)
                && fields["clip_boundary_snap_kind"] == .string("playhead")
        })
    }

    @Test func clipBoundaryUndoAndRedoPreserveCurrentPlayheadFrame() throws {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        model.selectedNLEClipID = "clip_0_single"
        model.videoState.currentFrame = 30

        #expect(model.adjustSelectedNLEClip(
            edge: .trailing,
            direction: .shorten,
            frameDelta: 30,
            minimumFrameCount: 2
        ))
        #expect(model.nleTimelineClips.first?.timelineEndFrame == 90)

        model.videoState.currentFrame = 45
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.first?.timelineEndFrame == 120)
        #expect(model.videoState.currentFrame == 45)

        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.first?.timelineEndFrame == 90)
        #expect(model.videoState.currentFrame == 45)
    }

    @Test func selectedNLEClipTrailingLengthenSnapsClipBoundaryToNextClipBoundary() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        #expect(model.splitNLEClip("clip_0_single", atFrame: 90))
        model.selectedNLEClipID = "clip_0_single"
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 30,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 25,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("lengthen")
                && fields["requested_frame_delta"] == .int(25)
                && fields["applied_frame_delta"] == .int(30)
                && fields["clip_boundary_snapped"] == .bool(true)
                && fields["clip_boundary_snap_frame"] == .int(90)
                && fields["clip_boundary_snap_kind"] == .string("cut_exact")
        })
    }

    @Test func progressiveCutApplicationPublishesEachCompletedClipImmediately() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Progressive.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )

        #expect(model.nleTimelineClips.count == 1)
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries([30]) == 1)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 120])

        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries([75]) == 1)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 75, 120])

        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries([30, 75]) == 0)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 75, 120])
    }

    @Test func progressiveCutBoundarySplitsAndPublishesSubtitleAlignmentImmediately() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Progressive subtitles.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 30, fps: 30),
                end: FrameClockSync.time(for: 58, fps: 30),
                text: "left"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: 62, fps: 30),
                end: FrameClockSync.time(for: 90, fps: 30),
                text: "right"
            )
        ]
        let revisionBefore = model.subtitleSourceRevision

        let result = model.applyProgressiveClipAnalysisBoundary(60)

        #expect(result.splitCount == 1)
        #expect(!result.reconciledExistingClipBoundary)
        #expect(result.fallbackSnappedSubtitleEdgeCount == 0)
        #expect(result.didPublishSubtitleAlignment)
        #expect(result.subtitleSourceRevisionAfter > revisionBefore)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])

        let documentRanges = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(documentRanges == [30...60, 60...90])
        let displayedRanges = model.timelineSubtitles
            .filter { !$0.isGap }
            .map { FrameClockSync.segmentFrameRange(for: $0, fps: 30) }
        #expect(displayedRanges == documentRanges)
    }

    @Test func existingCutAlignsSRTImmediatelyDuringImportEvenWhenProgressiveToggleIsOff() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Import alignment.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let clipID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(clipID, atFrame: 60))
        let priorAutoSnap = model.subtitleAutoSnapToCutEnabled
        defer { model.subtitleAutoSnapToCutEnabled = priorAutoSnap }
        model.subtitleAutoSnapToCutEnabled = false

        let url = FileManager.default.temporaryDirectory
            .appending(path: "subtitle-import-cut-alignment-\(UUID().uuidString).srt")
        defer { try? FileManager.default.removeItem(at: url) }
        try """
        1
        00:00:00,000 --> 00:00:01,800
        Left

        2
        00:00:02,200 --> 00:00:03,500
        Right
        """.write(to: url, atomically: true, encoding: .utf8)

        #expect(model.loadSrt(from: url))

        let ranges = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(ranges == [0...60, 60...120])
        #expect(model.subtitles.map(\.text) == ["Left", "Right"])
    }

    @Test func explicitAlignCutsAndGapsUsesVADAndRegistersOnlyOneUndo() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Manual timing alignment.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let priorAutoSnap = model.subtitleAutoSnapToCutEnabled
        defer { model.subtitleAutoSnapToCutEnabled = priorAutoSnap }
        model.subtitleAutoSnapToCutEnabled = false
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0, end: 1.3)]
        let before = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Left"),
            SubtitleSegment(index: 2, start: 1.8, end: 3, text: "Right")
        ]
        model.subtitles = before
        model.resetSubtitleEditHistory()

        #expect(model.alignCurrentSubtitlesToCutsAndGaps())
        let ranges = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(ranges == [0...39, 39...90])
        #expect(model.statusMessage.contains("closed 1 short gaps"))

        #expect(!model.alignCurrentSubtitlesToCutsAndGaps())
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(!model.undoSubtitleEdit())
    }

    @Test func progressiveCutClosesSubSecondGapAtConfirmedBoundaryBeyondNearbySnapRange() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Progressive gap alignment.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let priorAutoSnap = model.subtitleAutoSnapToCutEnabled
        defer { model.subtitleAutoSnapToCutEnabled = priorAutoSnap }
        model.subtitleAutoSnapToCutEnabled = true
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: FrameClockSync.time(for: 40, fps: 30),
                text: "left"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: 65, fps: 30),
                end: 3,
                text: "right"
            )
        ]
        let revisionBefore = model.subtitleSourceRevision

        let result = model.applyProgressiveClipAnalysisBoundary(60)

        #expect(result.splitCount == 1)
        #expect(result.didPublishSubtitleAlignment)
        #expect(result.subtitleSourceRevisionAfter > revisionBefore)
        let ranges = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(ranges == [0...60, 60...90])
        let displayedRanges = model.timelineSubtitles
            .filter { !$0.isGap }
            .map { FrameClockSync.segmentFrameRange(for: $0, fps: 30) }
        #expect(displayedRanges == ranges)
    }

    @Test func progressiveCutBoundaryRealignsLateSubtitleSnapshotAndPublishesDisplayImmediately() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Late subtitles.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let clipID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(clipID, atFrame: 60))

        let leftID = UUID()
        let rightID = UUID()
        model.subtitles = [
            SubtitleSegment(
                id: leftID,
                index: 1,
                start: FrameClockSync.time(for: 30, fps: 30),
                end: FrameClockSync.time(for: 58, fps: 30),
                text: "left"
            ),
            SubtitleSegment(
                id: rightID,
                index: 2,
                start: FrameClockSync.time(for: 62, fps: 30),
                end: FrameClockSync.time(for: 90, fps: 30),
                text: "right"
            )
        ]
        let revisionBefore = model.subtitleSourceRevision

        let result = model.applyProgressiveClipAnalysisBoundary(60)

        #expect(result.splitCount == 0)
        #expect(result.reconciledExistingClipBoundary)
        #expect(result.fallbackSnappedSubtitleEdgeCount == 2)
        #expect(result.didPublishSubtitleAlignment)
        #expect(result.subtitleSourceRevisionBefore == revisionBefore)
        #expect(result.subtitleSourceRevisionAfter > revisionBefore)

        let documentRanges = model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(documentRanges == [30...60, 60...90])

        let displayedRanges = model.timelineSubtitles
            .filter { !$0.isGap }
            .map { FrameClockSync.segmentFrameRange(for: $0, fps: 30) }
        #expect(displayedRanges == documentRanges)
        #expect(recorder.events.contains { event, fields in
            event == "clip_analysis_subtitle_alignment_published_progressively"
                && fields["boundary_frame"] == .int(60)
                && fields["reconciled_existing_clip_boundary"] == .bool(true)
                && fields["fallback_snapped_subtitle_edge_count"] == .int(2)
                && fields["subtitle_alignment_published"] == .bool(true)
                && fields["display_status"] == .string("published")
                && fields["status"] == .string("displayed")
        })
    }

    @Test func progressiveCutBatchDefersHeavyMediaRefreshAndRegistersOneUndo() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Progressive batch.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )

        model.beginProgressiveClipAnalysisEditBatch()
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
            [30],
            defersExpensiveMediaRefresh: true
        ) == 1)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 120])
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
            [75],
            defersExpensiveMediaRefresh: true
        ) == 1)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 75, 120])
        #expect(model.canUndoSubtitleEdit == false)

        model.completeProgressiveClipAnalysisEditBatch(focusFrame: 75)

        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.filter { $0.0 == "nle_multisource_composition_rebuild_started" }.count <= 1)
        #expect(recorder.events.contains { event, fields in
            event == "clip_analysis_edit_batch_completed"
                && fields["single_composition_rebuild_requested"] == .bool(true)
        })
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.count == 1)
    }

    @Test func cutSnapMergesShortCaptionsBeforeTheirIndependentEdgesCanOverlap() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Cut snap.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let first = SubtitleSegment(index: 1, start: 1.2, end: 1.3, text: "수 있습니다.")
        let second = SubtitleSegment(index: 2, start: 1.4, end: 1.8, text: "이 콧구멍")
        model.subtitles = [first, second]
        let revisionBefore = model.subtitleSourceRevision
        let clipID = try #require(model.nleTimelineClips.first?.id)

        #expect(model.splitNLEClip(clipID, atFrame: 30))

        let realSubtitles = model.subtitles.filter { !$0.isGap }
        #expect(realSubtitles.count == 1)
        #expect(realSubtitles[0].id == first.id)
        #expect(realSubtitles[0].text == "수 있습니다. 이 콧구멍")
        #expect(FrameClockSync.segmentFrameRange(for: realSubtitles[0], fps: 30) == 30...54)
        #expect(model.subtitleSourceRevision > revisionBefore)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_cut_boundary_alignment_completed"
                && fields["boundary_frame"] == .int(30)
                && fields["merged_subtitle_count"] == .int(1)
        })
    }

    @Test func cutSnapPreservesLongCaptionsAndRevertsOnlyTheConflictingEdge() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Long cut snap.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let first = SubtitleSegment(
            index: 1,
            start: 31.0 / 30.0,
            end: 41.0 / 30.0,
            text: "This is a sufficiently long first caption"
        )
        let second = SubtitleSegment(
            index: 2,
            start: 42.0 / 30.0,
            end: 55.0 / 30.0,
            text: "This is a sufficiently long second caption"
        )
        model.subtitles = [first, second]
        let clipID = try #require(model.nleTimelineClips.first?.id)

        #expect(model.splitNLEClip(clipID, atFrame: 30))

        let realSubtitles = model.subtitles.filter { !$0.isGap }
        #expect(realSubtitles.count == 2)
        #expect(FrameClockSync.segmentFrameRange(for: realSubtitles[0], fps: 30) == 30...41)
        #expect(FrameClockSync.segmentFrameRange(for: realSubtitles[1], fps: 30) == 42...55)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
    }

    @Test func selectedNLEClipSplitReusesVADRangesAndRecordsUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )
        let originalRanges = [
            WaveformSpeechRange(start: 0.2, end: 4.6),
            WaveformSpeechRange(start: 4.8, end: 5.0)
        ]
        model.waveformSpeechRanges = originalRanges

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))

        let splitRanges = [
            WaveformSpeechRange(start: 0.2, end: 4.0),
            WaveformSpeechRange(start: 4.0, end: 4.6),
            WaveformSpeechRange(start: 4.8, end: 5.0)
        ]
        #expect(model.waveformSpeechRanges == splitRanges)
        #expect(model.waveformSpeechRegionLoadState.accessibilityValue == "loaded 3 ranges Reused VAD")
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split"
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(3)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.waveformSpeechRanges == originalRanges)
        #expect(model.canRedoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_edit_undone"
                && fields["restored_nle_snapshot"] == .bool(true)
                && fields["nle_clip_count"] == .int(2)
        })

        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_1_second_cut_120"])
        #expect(model.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(model.waveformSpeechRanges == splitRanges)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_edit_redone"
                && fields["restored_nle_snapshot"] == .bool(true)
                && fields["nle_clip_count"] == .int(3)
        })
    }

    @Test func selectedNLEClipAdjustmentTrimsVADRangesAndRecordsUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let originalRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.4, end: 2.8),
            WaveformSpeechRange(start: 3.2, end: 3.8)
        ]
        model.waveformSpeechRanges = originalRanges
        model.selectedNLEClipID = "clip_0_first"

        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 30,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.2, end: 3.8)
        ])
        #expect(model.waveformSpeechRegionLoadState.accessibilityValue == "loaded 2 ranges Reused VAD")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_first")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("shorten")
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(3)
                && fields["speech_range_count_after"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(0)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.waveformSpeechRanges == originalRanges)
    }

    @Test func selectedNLEClipLeadingLengthenRemapsVADRangesAndRecordsUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))
        let originalRanges = [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.2, end: 4.6)
        ]
        model.waveformSpeechRanges = originalRanges

        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .lengthen,
                frameDelta: 15,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_1_second_cut_120"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 165])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 15)
        #expect(model.nleTimelineClips[2].sourceEndFrame == 60)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.7, end: 5.1)
        ])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second_cut_120")
                && fields["edge"] == .string("leading")
                && fields["direction"] == .string("lengthen")
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(1)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 150])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 30)
        #expect(model.waveformSpeechRanges == originalRanges)
    }

    @Test func selectedNLEClipOverwriteProposalAppliesAndLogsLatency() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_a",
                    order: 0,
                    sourcePath: "/tmp/A.mov",
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 180
                ),
                makeNLESaveClip(
                    id: "clip_b",
                    order: 1,
                    sourcePath: "/tmp/B.mov",
                    startFrame: 100,
                    endFrame: 150,
                    sourceStartFrame: 0,
                    sourceEndFrame: 50,
                    sourceMediaFrameCount: 50
                )
            ],
            selectedClipID: "clip_a",
            primaryFPS: 30
        )

        let proposal = try #require(
            model.selectedNLEClipMergeProposal(
                edge: .trailing,
                requestedFrameDelta: 11
            )
        )
        #expect(proposal.allowsOverwrite)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.5, end: 4.0)
        ]

        #expect(model.overwriteNLEClipProposal(proposal))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_a"])
        #expect(model.nleTimelineClips[0].timelineStartFrame == 0)
        #expect(model.nleTimelineClips[0].timelineEndFrame == 150)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 150)
        #expect(model.selectedNLEClipID == "clip_a")
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 0.5, end: 1.0)])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_overwrite_applied"
                && fields["clip_id"] == .string("clip_a")
                && fields["covered_clip_id"] == .string("clip_b")
                && fields["kept_clip_id"] == .string("clip_a")
                && fields["removed_clip_id"] == .string("clip_b")
                && fields["action"] == .string("overwrite")
                && fields["status"] == .string("ok")
                && fields["timeline_total_frames"] == .int(150)
                && fields["clip_count_after"] == .int(1)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(1)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_merge_proposal_elapsed_ms", in: fields)
        })
    }

    @Test func selectedNLEClipMergeProposalDeleteRemovesCoveredClipAndLogsLatency() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_a",
                    order: 0,
                    sourcePath: "/tmp/A.mov",
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 180
                ),
                makeNLESaveClip(
                    id: "clip_b",
                    order: 1,
                    sourcePath: "/tmp/B.mov",
                    startFrame: 100,
                    endFrame: 150,
                    sourceStartFrame: 0,
                    sourceEndFrame: 50,
                    sourceMediaFrameCount: 50
                )
            ],
            selectedClipID: "clip_a",
            primaryFPS: 30
        )

        let proposal = try #require(
            model.selectedNLEClipMergeProposal(
                edge: .trailing,
                requestedFrameDelta: 11
            )
        )
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.5, end: 4.0)
        ]

        #expect(model.deleteNLEClipMergeProposal(proposal))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_a"])
        #expect(model.nleTimelineClips[0].timelineStartFrame == 0)
        #expect(model.nleTimelineClips[0].timelineEndFrame == 90)
        #expect(model.selectedNLEClipID == "clip_a")
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 0.5, end: 1.0)])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_merge_proposal_deleted"
                && fields["clip_id"] == .string("clip_a")
                && fields["covered_clip_id"] == .string("clip_b")
                && fields["deleted_clip_id"] == .string("clip_b")
                && fields["selected_clip_id_after"] == .string("clip_a")
                && fields["action"] == .string("delete")
                && fields["status"] == .string("ok")
                && fields["timeline_total_frames"] == .int(90)
                && fields["clip_count_after"] == .int(1)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(1)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_merge_proposal_elapsed_ms", in: fields)
        })
    }

    @Test func transportBoundaryJumpTargetsSelectedClipEdges() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.selectedNLEClipTransportJumpFrameRange == 90...149)

        model.jumpToSelectedNLEClipEdge(.end)
        #expect(model.videoState.currentFrame == 149)
        model.jumpToSelectedNLEClipEdge(.start)
        #expect(model.videoState.currentFrame == 90)
        #expect(recorder.events.contains { event, fields in
            event == "video_jump_selected_clip_edge"
                && fields["edge"] == .string("end")
                && fields["target_frame"] == .int(149)
        })
        #expect(recorder.events.contains { event, fields in
            event == "video_jump_selected_clip_edge"
                && fields["edge"] == .string("start")
                && fields["target_frame"] == .int(90)
        })

        // Plain subtitle-boundary jumps must stay clip-agnostic even while a
        // clip is auto-selected after media open: no subtitles here, so the
        // previous-boundary jump falls back to frame 0.
        model.jumpToPreviousBoundary()
        #expect(model.videoState.currentFrame == 0)
        #expect(recorder.events.contains { event, fields in
            event == "video_jump_previous_boundary"
                && fields["target_frame"] == .int(0)
        })

        model.selectedNLEClipID = nil
        #expect(model.selectedNLEClipTransportJumpFrameRange == nil)
        model.jumpToSelectedNLEClipEdge(.end)
        #expect(model.videoState.currentFrame == 0)
    }

    @Test func mainBoundaryJumpUsesNearestSubtitleOrClipEdgeRegardlessOfClipSelection() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 2, end: 4, text: "Crosses clip cut")
        ]
        #expect(model.selectedNLEClipID == "clip_1_second")
        model.seek(toFrame: 80, exact: true, clearsSelection: false)

        model.jumpToNextBoundary()
        #expect(model.videoState.currentFrame == 90)
        #expect(model.selectedNLEClipID == "clip_1_second")

        model.jumpToNextBoundary()
        #expect(model.videoState.currentFrame == 120)

        model.jumpToPreviousBoundary()
        #expect(model.videoState.currentFrame == 90)
        #expect(recorder.events.contains { event, fields in
            event == "video_jump_next_boundary"
                && fields["target_frame"] == .int(90)
                && fields["selection_independent"] == .bool(true)
                && fields["boundary_kind"] == .string("subtitle_or_clip")
        })
    }

    @Test func transportJumpNavigatesBetweenClips() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.videoState.currentFrame == 0)

        // >> from clip 0 navigates to clip 1's start and moves selection.
        model.jumpToSelectedNLEClipEdge(.end)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.currentFrame == 90)
        #expect(recorder.events.contains { event, fields in
            event == "video_jump_selected_clip_edge"
                && fields["edge"] == .string("end")
                && fields["target_frame"] == .int(90)
                && fields["target_clip_id"] == .string("clip_1_second")
        })

        // << at clip 1's start navigates back to clip 0.
        model.jumpToSelectedNLEClipEdge(.start)
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.currentFrame == 0)

        // << mid-clip first returns to the clip's own start.
        #expect(model.focusNLEClip("clip_1_second"))
        model.seek(toFrame: 120, exact: true, clearsSelection: false)
        model.jumpToSelectedNLEClipEdge(.start)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.currentFrame == 90)

        // << at the FIRST clip's start clamps in place.
        #expect(model.focusNLEClip("clip_0_first"))
        model.jumpToSelectedNLEClipEdge(.start)
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.currentFrame == 0)
    }

    // Unified subtitle sync (owner mandate ①): a clip move re-derives subtitle
    // positions from the source content each subtitle covers via
    // `NLESubtitleTrimSync.recomputedSubtitles`, exactly like a trim, and the
    // edit registers an undo snapshot restoring subtitles + clips together.
    @Test func selectedNLEClipMoveCarriesSubtitlesWithClipsAndUndoRestores() throws {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Third.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 960, height: 540)
        )
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "in first"),
            SubtitleSegment(index: 2, start: 3.2, end: 3.6, text: "in second"),
            SubtitleSegment(index: 3, start: 5.2, end: 5.6, text: "in third")
        ]
        model.subtitles = subtitlesBefore

        #expect(model.focusNLEClip("clip_1_second"))
        #expect(model.moveSelectedNLEClip(.previous))

        // Clips: second [0,60), first [60,150), third [150,180).
        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_0_first", "clip_2_third"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60, 150])
        // Each subtitle follows the source content of its clip.
        #expect(model.subtitles.map(\.text) == ["in second", "in first", "in third"])
        #expect(model.subtitles.map(\.index) == [1, 2, 3])
        #expect(abs(model.subtitles[0].start - 0.2) < 0.0001)
        #expect(abs(model.subtitles[0].end - 0.6) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.9) < 0.0001)
        #expect(abs(model.subtitles[2].start - 5.2) < 0.0001)
        #expect(abs(model.subtitles[2].end - 5.6) < 0.0001)

        // One undo restores subtitles AND the clip order together.
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_2_third"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 150])
        #expect(model.subtitles == subtitlesBefore)
    }

    // Unified subtitle sync (owner mandate ①): deleting the covered clip of a
    // merge proposal ripples later clips left; subtitles now follow via the same
    // trim-sync recompute (covered clip's subtitles drop, later ones shift), and
    // the edit is undoable.
    @Test func nleClipMergeProposalDeleteRipplesSubtitlesAndUndoRestores() throws {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Third.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 960, height: 540)
        )
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "in first"),
            SubtitleSegment(index: 2, start: 3.2, end: 3.6, text: "in second"),
            SubtitleSegment(index: 3, start: 5.2, end: 5.6, text: "in third")
        ]
        model.subtitles = subtitlesBefore
        #expect(model.focusNLEClip("clip_0_first"))
        let proposal = NLEMulticlipTimelinePlanner.ClipMergeProposal(
            clipID: "clip_0_first",
            coveredClipID: "clip_1_second",
            keepClipID: "clip_0_first",
            leftClipID: "clip_0_first",
            rightClipID: "clip_1_second",
            target: .next,
            edge: .trailing,
            proposedStartFrame: 0,
            proposedEndFrame: 150,
            allowsMerge: true,
            allowsOverwrite: false
        )

        #expect(model.deleteNLEClipMergeProposal(proposal))

        // Clips: first [0,90), third rippled to [90,120).
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_2_third"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        // The deleted clip's subtitle drops; the third clip's subtitle follows
        // its source content left by the removed 2s.
        #expect(model.subtitles.map(\.text) == ["in first", "in third"])
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(abs(model.subtitles[1].start - 3.2) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.6) < 0.0001)

        // One undo restores subtitles AND clips together.
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_2_third"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 150])
        #expect(model.subtitles == subtitlesBefore)
    }

}
