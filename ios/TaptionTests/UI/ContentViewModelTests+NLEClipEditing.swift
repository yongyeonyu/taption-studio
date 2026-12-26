import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import FinalierProjectFormatKit
import TaptionCoreEngine
import UniformTypeIdentifiers
import Testing
@testable import Taption

@MainActor
private final class ClipReorderWaveformPresentationProbe:
    SubtitleTimelineCommittedPresentationConsumer {
    private(set) var livePackets: [SubtitleTimelineLivePresentationPacket] = []

    func applyCommittedSubtitlePresentation(
        _ packet: SubtitleTimelineCommittedPresentationPacket
    ) -> SubtitleTimelineCommittedPresentationReceipt {
        .init(
            applied: true,
            revision: packet.revision,
            elapsedMilliseconds: 0,
            visibleNodeCount: packet.snapshot.segments.count
        )
    }

    func applyLiveSubtitlePresentation(
        _ packet: SubtitleTimelineLivePresentationPacket
    ) -> SubtitleTimelineLivePresentationReceipt {
        livePackets.append(packet)
        return .init(
            applied: true,
            generation: packet.generation,
            elapsedMilliseconds: 0,
            visibleNodeCount: packet.effectiveFrameRangeCount
        )
    }
}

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
        model.closeVideoOrHideFocusedNLEClip()
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.isDeleted) == [false, false])
        #expect(model.player != nil)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_visibility_ignored"
                && fields["status"] == .string("no_selected_or_playhead_synced_clip")
                && fields["target_resolution"] == .string("none")
                && fields["clip_count"] == .int(2)
                && fields["drawn_clip_count"] == .int(2)
        })

        // Stale id AFTER the seek: the stopped-position publish would otherwise
        // repair the selection to the playhead's clip and resolve the hide as
        // `selected_clip` instead of the playhead fallback under test.
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.selectedNLEClipID = "missing_clip"
        model.closeVideoOrHideFocusedNLEClip()

        // FEAT-027: the clip is hidden rather than removed, so both clips stay
        // stored and only the drawn timeline loses one.
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.isDeleted) == [false, true])
        #expect(model.nleTimelineDrawnClips.map(\.id) == ["clip_0_first"])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.totalFrames == 90)
        // The playhead keeps its drawn frame and is clamped to the shorter
        // timeline; it is not moved to the clip's start the way a removal did.
        #expect(model.videoState.currentFrame == 90)
        #expect(model.videoState.sourceName == "First.mov")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["hidden_clip_id"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("playhead_synced_clip")
                && fields["clip_count_after"] == .int(2)
                && fields["visible_clip_count_after"] == .int(1)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_visibility_elapsed_ms", in: fields)
        })
    }

    /// FEAT-027: the close button hides the selected clip instead of removing it.
    ///
    /// The clip keeps its frames in the project; what changes is the drawn
    /// timeline, which closes the hole the hide made. Everything below that used to
    /// assert a removed clip now asserts a tombstone plus a shorter drawn timeline.
    @Test func videoCloseButtonHidesSelectedClipBeforePlayheadSyncedClip() throws {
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

        // Clip chrome follows the playhead on every stopped-position publish,
        // so the seek must land BEFORE the selection or it would re-point the
        // selection at the playhead's own clip and erase the divergence this
        // test exists to cover. The divergent state is what playback produces:
        // the playhead runs on while the selection stays frozen.
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.selectedNLEClipID = "clip_0_first"
        model.closeVideoOrHideFocusedNLEClip()

        // Both clips are still stored, in their original frames. The first one is
        // now a tombstone, which is what makes the hide reversible.
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.isDeleted) == [true, false])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        // The drawn timeline is the second clip alone, slid to zero.
        #expect(model.nleTimelineDrawnClips.map(\.id) == ["clip_1_second"])
        #expect(model.nleTimelineDrawnClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineDrawnClips.map(\.timelineEndFrame) == [60])
        #expect(model.nleTimelineDrawnTotalFrames == 60)
        #expect(model.videoState.totalFrames == 60)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_close_button")
                && fields["hidden_clip_id"] == .string("clip_0_first")
                && fields["is_deleted"] == .bool(true)
                && fields["selected_clip_id_after"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("selected_clip")
                && fields["clip_count_after"] == .int(2)
                && fields["visible_clip_count_after"] == .int(1)
                && fields["drawn_clip_count_after"] == .int(1)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_visibility_elapsed_ms", in: fields)
        })
    }

    @Test func videoCloseButtonHidesPlayheadSyncedClipWhenNoClipIsSelected() throws {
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

        // Clear the selection AFTER the seek: a stopped-position publish syncs
        // the selection to the playhead's clip, so seeking last would re-select
        // it and this test would stop covering the unselected fallback.
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.selectedNLEClipID = nil
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        model.closeVideoOrHideFocusedNLEClip()

        #expect(model.nleTimelineClips.map(\.isDeleted) == [false, true])
        #expect(model.nleTimelineDrawnClips.map(\.id) == ["clip_0_first"])
        #expect(model.nleTimelineDrawnClips.map(\.timelineEndFrame) == [90])
        #expect(model.nleTimelineDrawnTotalFrames == 90)
        #expect(model.videoState.totalFrames == 90)
        // The playhead keeps its drawn frame and is clamped to the shorter
        // timeline rather than being moved to the join.
        #expect(model.videoState.currentFrame <= 90)
        #expect(model.selectedNLEClipID == "clip_0_first")
        // A hide is not a close: the player the owner was watching stays up.
        #expect(model.player != nil)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_close_button")
                && fields["hidden_clip_id"] == .string("clip_1_second")
                && fields["playhead_synced_clip_id"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("playhead_synced_clip")
                && fields["visible_clip_count_after"] == .int(1)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_visibility_elapsed_ms", in: fields)
        })
        #expect(!recorder.events.contains { event, _ in
            event == "video_closed"
        })
    }

    /// A hide does not touch the subtitles or the speech ranges.
    ///
    /// Nothing moves, so there is nothing to ripple. Before FEAT-027 this path
    /// shifted both lists left by the removed duration, which wrote the shift into
    /// the document — and would have made the restore lossy.
    @Test func hidingAClipLeavesSubtitlesAndSpeechRangesUntouched() throws {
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
        let subtitlesBefore = model.subtitles
        let speechRangesBefore = model.waveformSpeechRanges

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.hideFocusedNLEClipFromVideoPlayer())

        #expect(model.nleTimelineDrawnClips.map(\.id) == ["clip_1_second"])
        // Not one row moved, and the selection is still on the row it was on.
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.waveformSpeechRanges == speechRangesBefore)
        #expect(model.selectedSubtitleID == firstSubtitleID)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_clip_delete_button")
                && fields["hidden_clip_id"] == .string("clip_0_first")
                && fields["subtitle_count_before"] == .int(4)
                && fields["subtitle_count_after"] == .int(4)
                && fields["speech_range_count_before"] == .int(4)
                && fields["speech_range_count_after"] == .int(4)
                && hasNonnegativeOperationElapsed(fields)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.isDeleted) == [false, false])
        #expect(model.nleTimelineDrawnClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.waveformSpeechRanges == speechRangesBefore)
    }

    /// A subtitle straddling the edge of the hidden clip keeps its stored timing.
    ///
    /// The shortening happens in the drawn projection, not in the document. Before
    /// FEAT-027 this test watched the stored value shrink to 0...6 frames, which
    /// meant the document itself had been rewritten and undo had to put it back.
    @Test func aSubtitleCrossingTheHiddenBoundaryKeepsItsStoredTiming() throws {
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
        let crossingSubtitleID = UUID()
        model.subtitles = [
            SubtitleSegment(
                id: crossingSubtitleID,
                index: 1,
                start: 2.8,
                end: 3.2,
                text: "crossing boundary"
            )
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 2.9, end: 3.3)
        ]
        let storedSubtitle = try #require(model.subtitles.first)

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.hideFocusedNLEClipFromVideoPlayer())

        // The document is untouched.
        #expect(model.subtitles.count == 1)
        let survivingSubtitle = try #require(model.subtitles.first)
        #expect(survivingSubtitle.id == crossingSubtitleID)
        #expect(abs(survivingSubtitle.start - 2.8) < 0.0001)
        #expect(abs(survivingSubtitle.end - 3.2) < 0.0001)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 2.9, end: 3.3)
        ])

        // The drawn projection keeps only the part that survived the hide: the
        // first 3.0s are gone, so 2.8...3.2 becomes 0...0.2.
        let drawn = try #require(model.nleTimelineDisplay.projectedSubtitles(model.subtitles).first)
        #expect(drawn.id == crossingSubtitleID)
        #expect(FrameClockSync.segmentFrameRange(for: drawn, fps: 30) == 0...6)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [storedSubtitle])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 2.9, end: 3.3)
        ])
    }

    /// Hiding and undoing the same clip twenty times must leave the document
    /// byte-identical. The old version of this test watched shifted subtitles stay
    /// on the frame grid; with nothing shifting, the property to hold is that
    /// nothing drifts at all.
    @Test func repeatedHideAndUndoKeepsStoredFramesAndSubtitlesStable() throws {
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
            SubtitleSegment(index: 1, start: 0.2, end: 0.8, text: "hidden"),
            SubtitleSegment(id: shiftedID, index: 2, start: 3.201, end: 3.799, text: "after")
        ]
        let originalSubtitles = model.subtitles

        for _ in 0..<20 {
            model.selectedNLEClipID = "clip_0_first"
            #expect(model.hideFocusedNLEClipFromVideoPlayer())
            #expect(model.nleTimelineDrawnClips.map(\.id) == ["clip_1_second"])
            #expect(model.subtitles == originalSubtitles)

            #expect(model.undoSubtitleEdit())
            #expect(model.subtitles == originalSubtitles)
            #expect(model.nleTimelineClips.map(\.isDeleted) == [false, false])
            #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
            #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
            #expect(model.nleTimelineDrawnClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        }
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
        #expect(model.hideFocusedNLEClipFromVideoPlayer())
        // The append rebuild already logged this event name; wait for the
        // clip_delete rebuild specifically or the export source is still nil.
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"] == .string("clip_hide")
            }
        ))

        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("clip_hide")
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

        // FEAT-027 4b-iii, closed 2026-10-27: the composition below is built from
        // the drawn clips and the lists the export reads are now drawn too. This
        // was a `withKnownIssue` until the subtitle domain was served drawn the
        // way the clips and the waveform already were; it is asserted now, which
        // is what makes a regression here fail instead of pass.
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
        // The drawn marks, closed 2026-10-27: the range inside the hidden clip
        // collapsed out and the other one moved left with the footage. The stored
        // list still holds both, because the cut engine, VAD and every clip remap
        // read it in stored time.
        let drawnSpeechRanges = model.waveformSpeechRangesOnDrawnTimeline
        #expect(drawnSpeechRanges.count == 1)
        let shiftedRange = try #require(drawnSpeechRanges.first)
        #expect(abs(shiftedRange.start - 0.2) < 0.0001)
        #expect(abs(shiftedRange.end - 0.9) < 0.0001)
        #expect(model.waveformSpeechRanges.count == 2)
        // What this commit did prove: the export list is projected while the
        // stored one is not, so the hide survives a save/reopen/undo cycle.
        #expect(model.subtitles.count == 3)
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
        #expect(model.hideFocusedNLEClipFromVideoPlayer())
        // Wait for the clip_delete rebuild specifically: the schedule call
        // nils the export override synchronously and only the async build
        // completion restores it.
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"] == .string("clip_hide")
            }
        ))

        let exportSource = try #require(model.burnedSubtitleVideoExportSource)
        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        // FEAT-027 4b-iii, closed 2026-10-27 (was a `withKnownIssue`): the burned
        // export renders the drawn times, so the file it produces and the
        // composition it reads agree.
        #expect(exportSubtitles.map(\.text) == ["burned one", "burned two"])
        #expect(abs((exportSubtitles.first?.start ?? -1) - 0.2) < 0.0001)

        let progressRecorder = BurnedExportProgressRecorder()
        let render = {
            try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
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
        }
        #if targetEnvironment(simulator)
        await expectSimulatorBurnedExportHardwareRejection(render)
        #else
        let (outputURL, plan) = try await render()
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
        #endif
        // The drawn marks, closed 2026-10-27: the range inside the hidden clip is
        // gone and the other one moved left with the footage. The stored list
        // still holds both, because the cut engine, VAD and every clip remap read
        // it in stored time.
        let drawnSpeechRanges = model.waveformSpeechRangesOnDrawnTimeline
        #expect(drawnSpeechRanges.count == 1)
        let shiftedRange = try #require(drawnSpeechRanges.first)
        #expect(abs(shiftedRange.start - 0.2) < 0.0001)
        #expect(abs(shiftedRange.end - 0.9) < 0.0001)
        #expect(model.waveformSpeechRanges.count == 2)
        // What this commit did prove: the export list is projected while the
        // stored one is not, so the hide survives a save/reopen/undo cycle.
        #expect(model.subtitles.count == 3)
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

    @Test func staleCombinedWaveformSpeechRegionResultDoesNotClearCurrentTask() {
        let model = ContentViewModel(previewMode: false)
        model.waveformRequestID = UUID()
        _ = model.waveformSpeechRegionSession.beginRequest()
        let staleWaveformID = UUID()
        let staleSpeechID = UUID()
        let staleResult = WaveformSpeechRegionCombinedLoadResult(
            waveform: WaveformAsyncLoader.makeResult(
                requestID: staleWaveformID,
                sourceID: "stale",
                durationHint: 1,
                fps: 30,
                waveform: WaveformPeakResult(waveform: [0.5], duration: 1),
                elapsedMilliseconds: 1
            ),
            speechRegion: WaveformSpeechRegionLoadResult(
                requestID: staleSpeechID,
                extraction: AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: 1,
                    detectorLabel: "stale",
                    detectorSource: "stale"
                ),
                elapsedMilliseconds: 1,
                isCancelled: false
            ),
            usedCombinedReader: true,
            cacheHit: false
        )
        let currentTask = Task<WaveformSpeechRegionCombinedLoadResult, Never> {
            staleResult
        }
        model.waveformSpeechRegionCombinedLoadTask = currentTask

        model.applyCombinedWaveformSpeechRegionLoadResult(staleResult, filename: "stale.mov")

        #expect(model.waveformSpeechRegionCombinedLoadTask != nil)
        model.waveformSpeechRegionCombinedLoadTask?.cancel()
        model.waveformSpeechRegionCombinedLoadTask = nil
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

    @Test func clipReorderModePreviewAndCancelRestoreClipsSubtitlesAndHistory() {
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
            resolution: CGSize(width: 1080, height: 1920)
        )
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "first"),
            SubtitleSegment(index: 2, start: 3.2, end: 3.6, text: "second")
        ]
        model.subtitles = subtitlesBefore
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_0_first"])
        // Pointer preview publishes only the clip permutation. Subtitle
        // projection is deferred until the lift/settle boundary.
        #expect(model.subtitles == subtitlesBefore)
        #expect(!model.canUndoSubtitleEdit)

        model.cancelNLEClipReorder(from: snapshot)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.subtitles == subtitlesBefore)
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func clipReorderPinsEntryWaveformForPreviewAndCancelsToCanonicalSurface() throws {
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
            resolution: CGSize(width: 1080, height: 1920)
        )
        let entryCache = WaveformLowResolutionCache.build(
            peaks: Array(repeating: Float(0.25), count: 150),
            duration: 5,
            fps: 30,
            sourceID: "entry-waveform"
        )
        let replacementCache = WaveformLowResolutionCache.build(
            peaks: Array(repeating: Float(0.75), count: 150),
            duration: 5,
            fps: 30,
            sourceID: "replacement-waveform"
        )
        model.waveformCache = entryCache
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0.25, end: 0.75)]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let expectedSpeechRanges = snapshot.timeline.waveformSpeechRanges
        let expectedRevision = WaveformPanelRenderIdentity.contentFingerprint(for: entryCache)
        let probe = ClipReorderWaveformPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        defer {
            model.endNLEClipReorderPreviewSession()
            model.committedSubtitlePresentationCoordinator.unregister(probe)
        }

        model.beginNLEClipReorderPreviewSession()
        let baseline = try #require(probe.livePackets.last)
        #expect(baseline.phase == .changed)
        #expect(baseline.clipEditFrameMap?.retainedWaveformCache?.descriptor.sourceID
            == "entry-waveform")
        #expect(baseline.clipEditFrameMap?.sourceTotalFrames == 150)
        #expect(baseline.clipEditFrameMap?.retainedTimelineFPS == 30)
        #expect(baseline.clipEditFrameMap?.retainedWaveformSpeechRanges
            == expectedSpeechRanges)
        model.waveformCache = replacementCache
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))

        let changed = try #require(probe.livePackets.last)
        #expect(changed.phase == .changed)
        #expect(changed.clipEditFrameMap?.sourceWaveformID == "entry-waveform")
        #expect(changed.clipEditFrameMap?.sourceWaveformRevision == expectedRevision)
        #expect(changed.clipEditFrameMap?.retainedWaveformCache?.descriptor.sourceID
            == "entry-waveform")
        #expect(changed.clipEditFrameMap?.retainedWaveformSpeechRanges
            == expectedSpeechRanges)
        #expect(model.waveformCache == replacementCache)

        model.cancelNLEClipReorder(from: snapshot)
        #expect(probe.livePackets.last?.phase == .cancelled)
    }

    @Test func clipReorderModeMultiplePreviewsConfirmAsOneUndoTransaction() {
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
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "first"),
            SubtitleSegment(index: 2, start: 3.2, end: 3.6, text: "second"),
            SubtitleSegment(index: 3, start: 5.2, end: 5.6, text: "third")
        ]
        model.subtitles = subtitlesBefore
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let probe = ClipReorderWaveformPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        defer {
            model.endNLEClipReorderPreviewSession()
            model.committedSubtitlePresentationCoordinator.unregister(probe)
        }
        model.beginNLEClipReorderPreviewSession(from: snapshot)

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_2_third", "clip_0_first", "clip_1_second"],
            activeClipID: "clip_2_third"
        ))
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_2_third", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.confirmNLEClipReorder(from: snapshot))
        #expect(probe.livePackets.last?.phase == .cancelled)
        #expect(model.nleTimelineClips.map(\.id) == [
            "clip_1_second", "clip_2_third", "clip_0_first"
        ])
        #expect(model.subtitles.map(\.text) == ["second", "third", "first"])
        #expect(model.canUndoSubtitleEdit)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == [
            "clip_0_first", "clip_1_second", "clip_2_third"
        ])
        #expect(model.subtitles == subtitlesBefore)
        #expect(!model.canUndoSubtitleEdit)
    }

    /// RVD928V250 #10: a cut-analysis timeline (one source, contiguous clips)
    /// with captions crossing boundaries that stay adjacent after the move must
    /// keep one caption per sentence, and the confirm must stay undoable.
    @Test func clipReorderConfirmKeepsCaptionsAcrossPreservedBoundariesAndUndoes() throws {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 8,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let firstClipID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(firstClipID, atFrame: 60))
        #expect(model.splitNLEClip("\(firstClipID)_cut_60", atFrame: 120))
        #expect(model.splitNLEClip("\(firstClipID)_cut_60_cut_120", atFrame: 180))
        let clipIDs = model.nleTimelineClips.map(\.id)
        #expect(clipIDs.count == 4)
        func t(_ frame: Int) -> TimeInterval { FrameClockSync.time(for: frame, fps: 30) }
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: t(10), end: t(40), text: "inside first"),
            SubtitleSegment(
                index: 2,
                start: t(40),
                end: t(70),
                text: "",
                isGap: true,
                source: SubtitleTimelineRows.silenceSource
            ),
            SubtitleSegment(index: 3, start: t(110), end: t(130), text: "crosses second and third"),
            SubtitleSegment(index: 4, start: t(140), end: t(170), text: "inside third")
        ]
        model.subtitles = subtitlesBefore
        let clipsBefore = model.nleTimelineClips
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer { model.endNLEClipReorderPreviewSession() }

        let movedOrder = [clipIDs[1], clipIDs[2], clipIDs[3], clipIDs[0]]
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: movedOrder,
            activeClipID: clipIDs[0]
        ))
        model.settleNLEClipReorderPreview(from: snapshot)
        #expect(model.confirmNLEClipReorder(from: snapshot))
        #expect(model.nleTimelineClips.map(\.id) == movedOrder)

        let real = model.subtitles.filter { !$0.isGap }
        #expect(real.map(\.text) == [
            "crosses second and third", "inside third", "inside first"
        ])
        #expect(real.first.map { FrameClockSync.frame(for: $0.start, fps: 30) } == 50)
        #expect(real.first.map { FrameClockSync.frame(for: $0.end, fps: 30) } == 70)

        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == movedOrder)
        #expect(model.subtitles.filter { !$0.isGap }.map(\.text) == real.map(\.text))
    }

    private func makeContiguousCutClipReorderModel() throws -> (
        model: ContentViewModel,
        clipIDs: [String]
    ) {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 6,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let firstClipID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(firstClipID, atFrame: 60))
        #expect(model.splitNLEClip("\(firstClipID)_cut_60", atFrame: 120))
        return (model, model.nleTimelineClips.map(\.id))
    }

    /// RVD928V250 #10 device chain: a move that strands a caption fails the
    /// settle (document restored), and the next action's conflict cancel then
    /// ran the raw slicer on the identity order, splitting every caption that
    /// crosses a cut (493 -> 609) outside Undo.
    @Test func failedClipReorderSettleThenConflictCancelKeepsEntryDocument() throws {
        let (model, clipIDs) = try makeContiguousCutClipReorderModel()
        func t(_ frame: Int) -> TimeInterval { FrameClockSync.time(for: frame, fps: 30) }
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: t(50), end: t(70), text: "crosses first and second"),
            SubtitleSegment(index: 2, start: t(110), end: t(130), text: "crosses second and third")
        ]
        model.subtitles = subtitlesBefore
        let clipsBefore = model.nleTimelineClips
        let undoCountBefore = model.subtitleEditHistory.undoCount
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer { model.endNLEClipReorderPreviewSession() }

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: [clipIDs[0], clipIDs[2], clipIDs[1]],
            activeClipID: clipIDs[1]
        ))
        #expect(model.settleNLEClipReorderPreview(from: snapshot) == false)
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.subtitles == subtitlesBefore)

        #expect(model.cancelNLEClipReorderPreservingConcurrentChanges(from: snapshot))
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.subtitleEditHistory.undoCount == undoCountBefore)
        // The newest entry (the last cut) must still revert the live document.
        #expect(model.undoSubtitleEdit())
    }

    @Test func clipReorderMovedAwayAndBackConfirmsAsNoEdit() throws {
        let (model, clipIDs) = try makeContiguousCutClipReorderModel()
        func t(_ frame: Int) -> TimeInterval { FrameClockSync.time(for: frame, fps: 30) }
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: t(10), end: t(40), text: "inside first"),
            SubtitleSegment(index: 2, start: t(110), end: t(130), text: "crosses second and third")
        ]
        model.subtitles = subtitlesBefore
        let clipsBefore = model.nleTimelineClips
        let undoCountBefore = model.subtitleEditHistory.undoCount
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer { model.endNLEClipReorderPreviewSession() }

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: [clipIDs[1], clipIDs[2], clipIDs[0]],
            activeClipID: clipIDs[0]
        ))
        #expect(model.settleNLEClipReorderPreview(from: snapshot))
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: clipIDs,
            activeClipID: clipIDs[0]
        ))
        #expect(model.settleNLEClipReorderPreview(from: snapshot))
        #expect(model.confirmNLEClipReorder(from: snapshot))

        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.subtitleEditHistory.undoCount == undoCountBefore)
        // The newest entry (the last cut) must still revert the live document.
        #expect(model.undoSubtitleEdit())
    }

    @Test func clipReorderPreviewExcludesInvalidTransitionsUntilConfirm() {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 1,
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
        let sourceTransitions = [
            NLEClipTransition(
                leftClipID: "clip_0_first",
                rightClipID: "clip_1_second",
                durationFrames: 6
            ),
            NLEClipTransition(
                leftClipID: "clip_1_second",
                rightClipID: "clip_2_third",
                durationFrames: 6
            )
        ]
        model.nleClipTransitions = sourceTransitions
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer { model.endNLEClipReorderPreviewSession() }

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first", "clip_2_third"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.nleClipTransitions == sourceTransitions)
        #expect(NLEClipTransitionEngineAdapter.projection(
            clips: model.nleTimelineClips,
            transitions: model.nleClipTransitions
        ).acceptedTransitions.isEmpty)

        model.cancelNLEClipReorder(from: snapshot)
        #expect(model.nleTimelineClips.map(\.id) == [
            "clip_0_first", "clip_1_second", "clip_2_third"
        ])
        #expect(model.nleClipTransitions == sourceTransitions)
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func clipReorderConfirmRemovesInvalidTransitionsInOneUndoTransaction() {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 1,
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
        let sourceTransitions = [
            NLEClipTransition(
                leftClipID: "clip_0_first",
                rightClipID: "clip_1_second",
                durationFrames: 6
            ),
            NLEClipTransition(
                leftClipID: "clip_1_second",
                rightClipID: "clip_2_third",
                durationFrames: 6
            )
        ]
        model.nleClipTransitions = sourceTransitions
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first", "clip_2_third"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.confirmNLEClipReorder(from: snapshot))
        #expect(model.nleClipTransitions.isEmpty)
        #expect(model.canUndoSubtitleEdit)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleClipTransitions == sourceTransitions)
        #expect(model.nleTimelineClips.map(\.id) == [
            "clip_0_first", "clip_1_second", "clip_2_third"
        ])
    }

    @Test func clipReorderSettlePreservesNavigationAfterSessionEntry() {
        let fixture = makeMarkerOnlyClipReorderFixture(sourcePrefix: "settle_navigation")
        let model = fixture.model
        model.editorInterfaceSettings.enableMagnetSnapping = false
        model.seek(toFrame: 12, exact: true, clearsSelection: false)
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        model.seek(toFrame: 105, exact: true, clearsSelection: false)
        model.settleNLEClipReorderPreview(from: snapshot)

        #expect(model.videoState.currentFrame == 105)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_0_first"])
        #expect(!model.canUndoSubtitleEdit)
        model.cancelNLEClipReorder(from: snapshot)
        model.endNLEClipReorderPreviewSession()
        #expect(model.videoState.currentFrame == snapshot.playheadFrame)
    }

    @Test func clipReorderConflictCancelPreservesNewerSubtitleInOriginalClipOrder() {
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
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "first"),
            SubtitleSegment(index: 2, start: 3.2, end: 3.6, text: "second")
        ]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession()
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        model.settleNLEClipReorderPreview(from: snapshot)
        model.subtitles = model.subtitles.map { segment in
            segment.text == "second"
                ? segment.updatingText("second edited", source: "conflict test")
                : segment
        }

        #expect(model.cancelNLEClipReorderPreservingConcurrentChanges(from: snapshot))
        model.endNLEClipReorderPreviewSession()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.subtitles.map(\.text) == ["first", "second edited"])
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func clipReorderConflictCancelExitsAfterSourceDomainsAreEvicted() throws {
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
        let sourceKeys = [
            "clip_0_first": "cancel_source_first",
            "clip_1_second": "cancel_source_second"
        ]
        model.sourceSubtitleKeyByClipIDOverride = sourceKeys
        model.projectSourceSubtitleStructureEnabled = true
        let firstDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 90,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 15,
                    endFrame: 27,
                    text: "first source",
                    origin: .importedFile
                )
            ]
        ))
        let secondDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 60,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 6,
                    endFrame: 18,
                    text: "second source",
                    origin: .importedFile
                )
            ]
        ))
        model.nleSourceSubtitleStore.promote(firstDomain, for: sourceKeys["clip_0_first"]!)
        model.nleSourceSubtitleStore.promote(secondDomain, for: sourceKeys["clip_1_second"]!)
        #expect(model.reprojectSourceSubtitles(reason: "clip_reorder_cancel_test_activation"))
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession()
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        model.settleNLEClipReorderPreview(from: snapshot)
        model.subtitles = model.subtitles.map { segment in
            segment.text == "second source"
                ? segment.updatingText("second edited", source: "conflict test")
                : segment
        }
        model.nleSourceSubtitleStore.removeAll()

        #expect(model.cancelNLEClipReorderPreservingConcurrentChanges(from: snapshot))
        model.endNLEClipReorderPreviewSession()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.subtitles.map(\.text) == ["first source", "second edited"])
        #expect(!model.isNLEClipReorderPreviewSessionActive)
    }

    @Test func clipReorderModePreviewUsesSourceSubtitleProjectionWithoutCommittingIt() throws {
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
            resolution: CGSize(width: 1080, height: 1920)
        )
        let sourceKeys = [
            "clip_0_first": "reorder_source_first",
            "clip_1_second": "reorder_source_second"
        ]
        model.sourceSubtitleKeyByClipIDOverride = sourceKeys
        model.projectSourceSubtitleStructureEnabled = true
        let firstDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 90,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 15,
                    endFrame: 27,
                    text: "first source",
                    origin: .importedFile
                )
            ]
        ))
        let secondDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 60,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 6,
                    endFrame: 18,
                    text: "second source",
                    origin: .importedFile
                )
            ]
        ))
        model.nleSourceSubtitleStore.promote(firstDomain, for: sourceKeys["clip_0_first"]!)
        model.nleSourceSubtitleStore.promote(secondDomain, for: sourceKeys["clip_1_second"]!)
        #expect(model.reprojectSourceSubtitles(reason: "clip_reorder_test_activation"))
        let projectionBeforePreview = model.latestSourceSubtitleProjection
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        model.beginNLEClipReorderPreviewSession(from: snapshot)
        defer { model.endNLEClipReorderPreviewSession() }
        #expect(model.nleClipReorderSubtitlePreviewPlan != nil)

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.subtitles.map(\.text) == ["first source", "second source"])
        #expect(model.nleClipReorderPendingSubtitles == nil)
        #expect(model.latestSourceSubtitleProjection == projectionBeforePreview)

        model.settleNLEClipReorderPreview(from: snapshot)
        #expect(model.subtitles.map(\.text) == ["second source", "first source"])
        #expect(model.nleClipReorderPendingSubtitles == nil)
        #expect(model.latestSourceSubtitleProjection == projectionBeforePreview)

        #expect(model.confirmNLEClipReorder(from: snapshot))
        #expect(model.subtitles.map(\.text) == ["second source", "first source"])
        #expect(model.latestSourceSubtitleProjection != projectionBeforePreview)
    }

    @Test func clipReorderModeUsesVisibleTimelineWhenMarkerHasNoSourceAssets() {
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
        model.projectSourceSubtitleStructureEnabled = true
        model.sourceSubtitleKeyByClipIDOverride = [
            "clip_0_first": "missing_first",
            "clip_1_second": "missing_second"
        ]
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "unhydrated")
        ]
        model.subtitles = subtitlesBefore
        let clipsBefore = model.nleTimelineClips
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_0_first"])
        #expect(model.subtitles == subtitlesBefore)
        model.settleNLEClipReorderPreview(from: snapshot)
        #expect(model.subtitles.map(\.text) == ["unhydrated"])
        #expect(model.subtitles.map(\.start) == [2.5])
        #expect(model.subtitles.map(\.end) == [2.9])

        #expect(model.confirmNLEClipReorder(from: snapshot))
        #expect(model.canUndoSubtitleEdit)
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_0_first"])
        #expect(model.subtitles.map(\.text) == ["unhydrated"])
    }

    @Test func clipReorderModeFailsClosedUntilEverySourceIdentityResolves() {
        let fixture = makeMarkerOnlyClipReorderFixture(sourcePrefix: "identity")
        let model = fixture.model
        model.sourceSubtitleKeyByClipIDOverride = [
            "clip_0_first": fixture.sourceKeys["clip_0_first"]!
        ]
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()

        #expect(snapshot.subtitleAuthority == .sourceStructure)
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.nleTimelineClips != fixture.clipsBefore)
        model.settleNLEClipReorderPreview(from: snapshot)
        #expect(model.nleTimelineClips == fixture.clipsBefore)
        #expect(model.subtitles == fixture.subtitlesBefore)
    }

    @Test func clipReorderModeCancelsVisibleFallbackIfSourceTruthAppearsBeforeConfirm() throws {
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
        let sourceKeys = [
            "clip_0_first": "late_first",
            "clip_1_second": "late_second"
        ]
        model.projectSourceSubtitleStructureEnabled = true
        model.sourceSubtitleKeyByClipIDOverride = sourceKeys
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "visible only")
        ]
        model.subtitles = subtitlesBefore
        let clipsBefore = model.nleTimelineClips
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        let lateDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 90,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 15,
                    endFrame: 27,
                    text: "late source",
                    origin: .importedFile
                )
            ]
        ))
        model.nleSourceSubtitleStore.promote(lateDomain, for: sourceKeys["clip_0_first"]!)
        #expect(model.reprojectSourceSubtitles(reason: "late_reorder_hydration"))
        #expect(model.latestSourceSubtitleProjection != nil)
        #expect(model.subtitles != subtitlesBefore)

        #expect(model.confirmNLEClipReorder(from: snapshot))
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.latestSourceSubtitleProjection == nil)
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func clipReorderConflictCancelRestoresVisibleRowsAfterPartialHydration() throws {
        let fixture = makeMarkerOnlyClipReorderFixture(sourcePrefix: "conflict")
        let model = fixture.model
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        let lateDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 90,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 15,
                    endFrame: 27,
                    text: "late source",
                    origin: .importedFile
                )
            ]
        ))
        model.nleSourceSubtitleStore.promote(
            lateDomain,
            for: fixture.sourceKeys["clip_0_first"]!
        )
        #expect(model.reprojectSourceSubtitles(reason: "late_conflict_hydration"))

        #expect(model.cancelNLEClipReorderPreservingConcurrentChanges(from: snapshot))
        #expect(model.nleTimelineClips == fixture.clipsBefore)
        #expect(model.subtitles == fixture.subtitlesBefore)
        #expect(model.latestSourceSubtitleProjection == nil)
    }

    @Test func clipReorderModeStopsVisibleFallbackWhenSourceAssetAppearsOnDisk() throws {
        let fixture = makeMarkerOnlyClipReorderFixture(sourcePrefix: "disk")
        let model = fixture.model
        let temporaryRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temporaryRoot) }
        let projectURL = temporaryRoot.appendingPathComponent("Fixture.finalier")
        model.loadedAISSProjectURL = projectURL
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()
        let domainURL = AISSProjectSourceSubtitleAssetStore.domainURL(
            projectURL: projectURL,
            sourceKey: fixture.sourceKeys["clip_0_first"]!
        )
        try FileManager.default.createDirectory(
            at: domainURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("pending source truth".utf8).write(to: domainURL)

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.nleTimelineClips != fixture.clipsBefore)
        model.settleNLEClipReorderPreview(from: snapshot)
        #expect(model.nleTimelineClips == fixture.clipsBefore)
        #expect(model.subtitles == fixture.subtitlesBefore)
    }

    @Test func clipReorderModeIgnoresStaleProjectionWhenSourceGateIsOff() throws {
        let fixture = makeMarkerOnlyClipReorderFixture(sourcePrefix: "stale")
        let model = fixture.model
        let firstDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 90,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 15,
                    endFrame: 27,
                    text: "first source",
                    origin: .importedFile
                )
            ]
        ))
        let secondDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 60,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 6,
                    endFrame: 18,
                    text: "second source",
                    origin: .importedFile
                )
            ]
        ))
        model.nleSourceSubtitleStore.promote(
            firstDomain,
            for: fixture.sourceKeys["clip_0_first"]!
        )
        model.nleSourceSubtitleStore.promote(
            secondDomain,
            for: fixture.sourceKeys["clip_1_second"]!
        )
        #expect(model.reprojectSourceSubtitles(reason: "stale_projection_fixture"))
        #expect(model.latestSourceSubtitleProjection != nil)
        model.projectSourceSubtitleStructureEnabled = false
        model.nleSourceSubtitleStore.removeAll()
        model.subtitles = fixture.subtitlesBefore
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        model.cancelNLEClipReorder(from: snapshot)
        #expect(model.nleTimelineClips == fixture.clipsBefore)
        #expect(model.subtitles == fixture.subtitlesBefore)
        #expect(model.latestSourceSubtitleProjection == nil)
    }

    @Test func clipReorderModeFailsClosedWhenAnySourceSubtitleDomainIsMissing() throws {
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
        let sourceKeys = [
            "clip_0_first": "hydrated_first",
            "clip_1_second": "missing_second"
        ]
        model.projectSourceSubtitleStructureEnabled = true
        model.sourceSubtitleKeyByClipIDOverride = sourceKeys
        let firstDomain = try #require(NLESourceSubtitleDomain(
            fps: 30,
            mediaFrameCount: 90,
            entries: [
                NLESourceSubtitleEntry(
                    startFrame: 15,
                    endFrame: 27,
                    text: "first source",
                    origin: .importedFile
                )
            ]
        ))
        model.nleSourceSubtitleStore.promote(firstDomain, for: sourceKeys["clip_0_first"]!)
        #expect(model.reprojectSourceSubtitles(reason: "partial_reorder_fixture"))
        #expect(model.latestSourceSubtitleProjection != nil)
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "first source"),
            SubtitleSegment(index: 2, start: 3.2, end: 3.6, text: "second pending")
        ]
        model.subtitles = subtitlesBefore
        let clipsBefore = model.nleTimelineClips
        let snapshot = model.makeNLEClipReorderDocumentSnapshot()

        #expect(model.previewNLEClipReorder(
            from: snapshot,
            orderedClipIDs: ["clip_1_second", "clip_0_first"],
            activeClipID: "clip_1_second"
        ))
        #expect(model.nleTimelineClips != clipsBefore)
        model.settleNLEClipReorderPreview(from: snapshot)
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.subtitles == subtitlesBefore)
    }

    @Test func clipReorderPreviewSessionBlocksPersistenceUntilItEnds() {
        let model = ContentViewModel(previewMode: false)

        model.beginNLEClipReorderPreviewSession()
        #expect(model.isNLEClipReorderPreviewSessionActive)
        model.requestProjectSave()
        #expect(model.statusMessage == AppUIStrings.clipReorderModeFinishBeforeSaveMessage)
        #expect(model.explicitProjectSaveTask == nil)
        #expect(!model.isSRTExportPresented)

        model.routeConfirmedSRTSave(.saveAs)
        #expect(!model.isSRTExportPresented)
        #expect(model.pendingSRTSaveAction == nil)
        model.handleSRTExportCompletion(
            .success(URL(fileURLWithPath: "/tmp/blocked-clip-reorder.srt"))
        )
        #expect(model.selectedSrtURL == nil)

        model.requestFCPXMLExport()
        model.requestLumaExport(action: .newProject)
        model.requestFinalCutBundleExport()
        #expect(!model.isSubtitleVideoExportInProgress)
        #expect(!model.isImportPickerPresented)
        #expect(model.statusMessage == AppUIStrings.clipReorderModeFinishBeforeSaveMessage)

        model.endNLEClipReorderPreviewSession()
        #expect(!model.isNLEClipReorderPreviewSessionActive)
    }

    private func makeProgressiveSilenceClipTrimFixture() throws -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        let fps = 30000.0 / 1001.0
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(to: model, sourceName: "Recording0075.LRF", duration: FrameClockSync.time(for: 1039, fps: fps), fps: fps, resolution: CGSize(width: 1280, height: 720))
        let firstID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(firstID, atFrame: 239))
        #expect(model.splitNLEClip("\(firstID)_cut_239", atFrame: 410))
        let sourceKey = "CLP003S298-recording-0075"
        model.sourceSubtitleKeyByClipIDOverride = Dictionary(uniqueKeysWithValues: model.nleTimelineClips.map { ($0.id, sourceKey) })
        model.projectSourceSubtitleStructureEnabled = true
        let frames = [525, 585, 660, 750, 877, 920, 1007]
        let entries = zip(frames, frames.dropFirst()).enumerated().map { index, bounds in
            NLESourceSubtitleEntry(startFrame: bounds.0, endFrame: bounds.1, text: "speech \(index)", origin: .importedFile)
        }
        let domain = try #require(NLESourceSubtitleDomain(fps: fps, mediaFrameCount: 1039, entries: entries))
        model.nleSourceSubtitleStore.promote(domain, for: sourceKey)
        #expect(model.reprojectSourceSubtitles(reason: "progressive_silence_clip_trim_fixture"))
        let leading = SubtitleSegment(index: 1, start: 0, end: FrameClockSync.time(for: 525, fps: fps), text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let trailing = SubtitleSegment(index: 8, start: FrameClockSync.time(for: 1007, fps: fps), end: FrameClockSync.time(for: 1039, fps: fps), text: "", isGap: true, source: "WhisperKit Progressive Silence")
        model.subtitles = SubtitleTimelineRows.renumber([leading] + model.subtitles + [trailing])
        model.subtitleEditHistory.reset()
        model.resetSubtitleSaveBaseline()
        return model
    }

    @Test func selectedNLEClipLeadingTrimReprojectsProgressiveSilenceAndUndo() throws {
        let model = try makeProgressiveSilenceClipTrimFixture()
        let fps = model.nleTimelinePrimaryFPS
        let before = model.subtitles
        let clipsBefore = model.nleTimelineClips
        let leading = try #require(before.first)
        model.selectedNLEClipID = clipsBefore[0].id
        #expect(model.adjustSelectedNLEClip(edge: .leading, direction: .shorten, frameDelta: 84))
        let after = model.subtitles
        let gaps = after.filter(\.isGap)
        #expect(gaps.count == 2)
        #expect(gaps.first?.id == leading.id)
        #expect(gaps.first.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == 0...441)
        #expect(gaps.last.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == 923...955)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: after, fps: fps).isEmpty)
        #expect(model.subtitleEditHistory.undoCount == 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(model.nleTimelineClips == clipsBefore)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles == after)
    }

    @Test func selectedNLEClipTrailingTrimDropsConsumedSilenceAndUndo() throws {
        let model = try makeProgressiveSilenceClipTrimFixture()
        let before = model.subtitles
        let clipsBefore = model.nleTimelineClips
        model.selectedNLEClipID = try #require(clipsBefore.last?.id)
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 32))
        #expect(model.subtitles.filter(\.isGap).count == 1)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: model.nleTimelinePrimaryFPS).isEmpty)
        #expect(model.subtitleEditHistory.undoCount == 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(model.nleTimelineClips == clipsBefore)
    }

    @Test func agentSelectionStaysLocalAndRejectsDifferentUnsavedMedia() {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.selectedPhotoLibraryVideoIdentifier = "synthetic-A"
        let first = model.agentClipPreview()
        model.selectedPhotoLibraryVideoIdentifier = "synthetic-B"
        let second = model.agentClipPreview()
        #expect(!first.sameDocument(as: second))
        #expect(first.publicState == second.publicState)
        model.decor.selectedItemID = "synthetic-item"
        #expect(model.agentClipPreview() != second)
        #expect(model.agentClipPreview().publicState == second.publicState)
    }

    @Test func agentClipPreviewRejectsStaleAndReplayedApprovalAndSupportsUndo() throws {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.editorInterfaceSettings.enableMagnetSnapping = false
        #expect(model.agentClipPreview().issue == "no_selection")
        appendNLEMetadataClip(to: model, sourceName: "First.mov", duration: 3, fps: 30,
                              resolution: CGSize(width: 1920, height: 1080))
        let first = try #require(model.nleTimelineClips.first)
        #expect(model.focusNLEClip(first.id))
        let preview = model.agentClipPreview()
        #expect(preview.delta == 60)
        #expect(model.nleTimelineClips.first?.timelineEndFrame == first.timelineEndFrame)
        #expect(model.applyAgentClipPreview(preview))
        #expect(model.nleTimelineClips.first?.timelineEndFrame == first.timelineEndFrame - 60)
        #expect(!model.applyAgentClipPreview(preview))
        #expect(model.agentClipPreview().issue == "too_short")
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.first?.timelineEndFrame == first.timelineEndFrame)
        #expect(!model.applyAgentClipPreview(preview))
    }

    @Test func selectedNLEClipShortenRipplesFollowingClipSubtitleAndVADRanges() throws {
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
        let unaffectedSubtitleID = UUID(uuidString: "00000000-0000-0000-0000-000000000801")!
        let removedSubtitleID = UUID(uuidString: "00000000-0000-0000-0000-000000000803")!
        model.subtitles = [
            SubtitleSegment(
                id: unaffectedSubtitleID,
                index: 1,
                start: 0.4,
                end: 0.9,
                text: "first"
            ),
            SubtitleSegment(index: 2, start: 1.8, end: 2.2, text: "left remainder"),
            SubtitleSegment(id: removedSubtitleID, index: 3, start: 2.2, end: 2.8, text: "removed"),
            SubtitleSegment(index: 4, start: 2.8, end: 3.2, text: "right remainder"),
            SubtitleSegment(index: 5, start: 3.2, end: 3.8, text: "after")
        ]
        let subtitlesBefore = model.subtitles
        let unaffectedFrameChecksumBefore = FrameClockSync.segmentFrameRange(
            for: try #require(model.subtitles.first(where: { $0.id == unaffectedSubtitleID })),
            fps: 30
        )
        model.selectedSubtitleID = removedSubtitleID
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 1.8, end: 2.2),
            WaveformSpeechRange(start: 2.2, end: 2.6),
            WaveformSpeechRange(start: 3.1, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ]

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 30))
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 60)
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.selectedSubtitleID == nil)
        #expect(model.subtitles.map(\.text) == ["first", "left remainder", "right remainder", "after"])
        #expect(model.subtitles.map(\.index) == [1, 2, 3, 4])
        #expect(abs(model.subtitles[1].start - 1.8) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[2].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[2].end - 2.2) < 0.0001)
        #expect(abs(model.subtitles[3].start - 2.2) < 0.0001)
        #expect(abs(model.subtitles[3].end - 2.8) < 0.0001)
        let unaffectedSubtitleAfter = try #require(
            model.subtitles.first(where: { $0.id == unaffectedSubtitleID })
        )
        #expect(unaffectedSubtitleAfter.id == unaffectedSubtitleID)
        #expect(unaffectedSubtitleAfter.text == "first")
        #expect(
            FrameClockSync.segmentFrameRange(for: unaffectedSubtitleAfter, fps: 30)
                == unaffectedFrameChecksumBefore
        )
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 1.8, end: 2.0),
            WaveformSpeechRange(start: 2.1, end: 2.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_first")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("shorten")
                && fields["applied_frame_delta"] == .int(30)
                && fields["subtitle_boundary_sync_outcome"] == .string("source_remap")
                && fields["deleted_subtitle_count"] == .int(1)
                && fields["shifted_subtitle_count"] == .int(3)
                && fields["following_clip_id"] == .string("clip_1_second")
                && fields["following_clip_start_frame"] == .int(60)
                && fields["following_clip_shifted_frame_delta"] == .int(30)
                && fields["selected_to_following_gap_frames"] == .int(0)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(2)
                && fields["vad_reused"] == .bool(true)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_trim_adjust_elapsed_ms", in: fields)
        })

        // The selected clip and downstream subtitle/VAD ripple are one edit.
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 1.8, end: 2.2),
            WaveformSpeechRange(start: 2.2, end: 2.6),
            WaveformSpeechRange(start: 3.1, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ])
    }

    @Test func selectedNLEClipLeadingShortenKeepsTheTimelineContiguous() throws {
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
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.5, end: 1.0, text: "first"),
            SubtitleSegment(index: 2, start: 2.8, end: 3.2, text: "left remainder"),
            SubtitleSegment(index: 3, start: 3.2, end: 3.8, text: "removed"),
            SubtitleSegment(index: 4, start: 3.8, end: 4.2, text: "right remainder"),
            SubtitleSegment(index: 5, start: 4.2, end: 4.8, text: "after")
        ]

        #expect(model.focusNLEClip("clip_1_second"))
        #expect(model.adjustSelectedNLEClip(edge: .leading, direction: .shorten, frameDelta: 30))

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(model.nleTimelineClips[1].sourceStartFrame == 30)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 60)
        #expect(model.subtitles.map(\.text) == ["first", "left remainder", "right remainder", "after"])
        #expect(model.subtitles.map(\.index) == [1, 2, 3, 4])
        #expect(abs(model.subtitles[1].start - 2.8) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)
        #expect(abs(model.subtitles[2].start - 3.0) < 0.0001)
        #expect(abs(model.subtitles[2].end - 3.2) < 0.0001)
        #expect(abs(model.subtitles[3].start - 3.2) < 0.0001)
        #expect(abs(model.subtitles[3].end - 3.8) < 0.0001)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["edge"] == .string("leading")
                && fields["direction"] == .string("shorten")
                && fields["applied_frame_delta"] == .int(30)
                && fields["subtitle_boundary_sync_outcome"] == .string("source_remap")
                && fields["deleted_subtitle_count"] == .int(1)
                && fields["shifted_subtitle_count"] == .int(3)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.subtitles.map(\.text) == [
            "first",
            "left remainder",
            "removed",
            "right remainder",
            "after"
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
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 30])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 90])

        // Simulate an imported timeline that already contains a 30-frame gap.
        // Shortening no longer creates this state, but explicit gap cleanup must
        // remain available for persisted/external projects.
        let secondClip = model.nleTimelineClips[1]
        model.nleTimelineClips[1] = makeNLESaveClip(
            id: secondClip.id,
            order: secondClip.order,
            sourcePath: "/tmp/Second.mov",
            startFrame: 60,
            endFrame: 120,
            sourceStartFrame: secondClip.sourceStartFrame,
            sourceEndFrame: secondClip.sourceEndFrame,
            sourceMediaFrameCount: secondClip.sourceMediaFrameCount,
            fps: secondClip.fps,
            sourceInstanceID: secondClip.sourceInstanceID
        )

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

    @Test func selectedNLEClipRippleTrimSaveReopenAndExportStayContiguous() async throws {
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
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("clip_adjust")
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
            Issue.record("Expected ripple-trim runtime composition as export source.")
            return
        }
        let exportDuration = try await runtimeAsset.asset.load(.duration).seconds
        #expect(abs(exportDuration - (50.0 / 30.0)) < 0.05)
        let exportVideoTracks = try await runtimeAsset.asset.loadTracks(withMediaType: .video)
        let exportVideoTrack = try #require(exportVideoTracks.first)
        let exportSegments = try await exportVideoTrack.load(.segments)
        #expect(exportSegments.count == 2)
        #expect(exportSegments.allSatisfy { !$0.isEmpty })
        #expect(runtimeAsset.sourceID.contains("clip_0_first:0-20:0-20:30"))
        #expect(runtimeAsset.sourceID.contains("clip_1_second:20-50:0-30:30"))

        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        let progressRecorder = BurnedExportProgressRecorder()
        let render = {
            try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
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
        }
        #if targetEnvironment(simulator)
        await expectSimulatorBurnedExportHardwareRejection(render)
        #else
        let (outputURL, plan) = try await render()
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))
        let renderedAsset = AVURLAsset(url: outputURL)
        let renderedDuration = try await renderedAsset.load(.duration).seconds
        let renderedVideoTracks = try await renderedAsset.loadTracks(withMediaType: .video)
        #expect(renderedVideoTracks.count == 1)
        #expect(abs(renderedDuration - (50.0 / 30.0)) < 0.25)
        #expect(abs(plan.duration - (50.0 / 30.0)) < 0.05)
        #expect(await progressRecorder.hasSamples())
        #endif

        let savedProjectURL = localProject.directory.appendingPathComponent(
            "RippleTrim.finalier", isDirectory: true
        )
        #expect(await model.saveProjectAsFCPXML(
            to: savedProjectURL, reason: "nle_ripple_trim_roundtrip_test", silent: true
        ))
        let loaded = try FinalierProjectStore.open(url: savedProjectURL).decoded
        #expect(loaded.timeline.clips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(loaded.timeline.clips.map(\.timelineStartFrame) == [0, 20])
        #expect(loaded.timeline.clips.map(\.timelineEndFrame) == [20, 50])
        #expect(loaded.timeline.clips.map(\.sourceStartFrame) == [0, 0])
        #expect(loaded.timeline.clips.map(\.sourceEndFrame) == [20, 30])
        #expect(loaded.settings.editEnvironment.editor?.selectedNLEClipID == "clip_0_first")

        let reopenedRecorder = AutomationEventRecorder()
        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                reopenedRecorder.append(event, fields: fields)
            }
        )
        reopened.loadFinalierProject(from: savedProjectURL)
        #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == [0, 20])
        #expect(reopened.nleTimelineClips.map(\.timelineEndFrame) == [20, 50])
        #expect(reopened.nleTimelineClips.map(\.sourceEndFrame) == [20, 30])
        #expect(reopened.selectedNLEClipID == "clip_0_first")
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
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 130])
        #expect(model.videoState.currentFrame == 120)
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
        #expect(model.videoState.currentFrame == 120)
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

    @Test func selectedNLEClipLeadingLengthenSnapStopsAtSourceHeadroom() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "previous",
                    order: 0,
                    sourcePath: "/tmp/Previous.mov",
                    startFrame: 0,
                    endFrame: 80,
                    sourceStartFrame: 0,
                    sourceEndFrame: 80,
                    sourceMediaFrameCount: 80
                ),
                makeNLESaveClip(
                    id: "selected",
                    order: 1,
                    sourcePath: "/tmp/Selected.mov",
                    startFrame: 100,
                    endFrame: 130,
                    sourceStartFrame: 5,
                    sourceEndFrame: 35,
                    sourceMediaFrameCount: 35
                )
            ],
            selectedClipID: "selected",
            primaryFPS: 30
        )
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 85, fps: 30),
                end: FrameClockSync.time(for: 90, fps: 30),
                text: "outside source room"
            )
        ]

        #expect(model.adjustSelectedNLEClip(
            edge: .leading,
            direction: .lengthen,
            frameDelta: 15,
            minimumFrameCount: 2
        ))

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 95])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [80, 130])
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("selected")
                && fields["requested_frame_delta"] == .int(15)
                && fields["applied_frame_delta"] == .int(5)
                && fields["clip_boundary_snapped"] == .bool(false)
                && fields["clip_boundary_snap_frame"] == .int(-1)
        })
    }

    @Test func clipBoundaryUndoAndRedoReturnToTheRecordedEditLocation() throws {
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
        #expect(model.videoState.currentFrame == 30)
        #expect(model.subtitleEditHistoryFocusTarget?.frame == 30)

        model.videoState.currentFrame = 70
        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.first?.timelineEndFrame == 90)
        #expect(model.videoState.currentFrame == 30)
        #expect(model.subtitleEditHistoryFocusTarget?.frame == 30)
    }

    @Test func selectedNLEClipTrailingLengthenConsumesOnlyImportedGap() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.editorInterfaceSettings.enableMagnetSnapping = false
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
        let importedFollowing = model.nleTimelineClips[1]
        model.nleTimelineClips[1] = makeNLESaveClip(
            id: importedFollowing.id,
            order: importedFollowing.order,
            sourcePath: importedFollowing.sourceURL?.path ?? "/tmp/Single.mov",
            startFrame: 90,
            endFrame: 120,
            sourceStartFrame: importedFollowing.sourceStartFrame,
            sourceEndFrame: importedFollowing.sourceEndFrame,
            sourceMediaFrameCount: importedFollowing.sourceMediaFrameCount,
            fps: importedFollowing.fps,
            sourceInstanceID: importedFollowing.sourceInstanceID
        )

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 25,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [85, 120])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("lengthen")
                && fields["requested_frame_delta"] == .int(25)
                && fields["applied_frame_delta"] == .int(25)
                && fields["clip_boundary_snapped"] == .bool(false)
                && fields["clip_boundary_snap_frame"] == .int(-1)
                && fields["clip_boundary_snap_kind"] == .string("")
                && fields["following_clip_start_frame"] == .int(90)
                && fields["following_clip_shifted_frame_delta"] == .int(0)
                && fields["selected_to_following_gap_frames"] == .int(5)
        })
    }

    /// A cut-created clip may reveal source only inside an existing timeline
    /// gap. A gapless neighbour remains stationary and blocks the request.
    @Test func cutClipTrailingLengthenRequiresGapAndStopsAtNeighbor() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        #expect(model.splitNLEClip("clip_0_single", atFrame: 90))
        model.selectedNLEClipID = "clip_0_single"

        // Source tail exists, but the adjacent cut clip owns the next frame.
        #expect(
            !model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 20,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(model.nleTimelineClips[0].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 90)
        #expect(model.videoState.totalFrames == 120)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjustment_ignored"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("lengthen")
                && fields["status"] == .string("unavailable")
        })

        // Shortening ripples. Recreate an imported 20-frame gap to verify the
        // separate lengthen policy still consumes only existing room.
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 20,
                minimumFrameCount: 2
            )
        )
        let importedFollowing = model.nleTimelineClips[1]
        model.nleTimelineClips[1] = makeNLESaveClip(
            id: importedFollowing.id,
            order: importedFollowing.order,
            sourcePath: importedFollowing.sourceURL?.path ?? "/tmp/Single.mov",
            startFrame: 90,
            endFrame: 120,
            sourceStartFrame: importedFollowing.sourceStartFrame,
            sourceEndFrame: importedFollowing.sourceEndFrame,
            sourceMediaFrameCount: importedFollowing.sourceMediaFrameCount,
            fps: importedFollowing.fps,
            sourceInstanceID: importedFollowing.sourceInstanceID
        )
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [70, 120])
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 9_000,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(model.nleTimelineClips[0].sourceEndFrame == 90)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["direction"] == .string("lengthen")
                && fields["applied_frame_delta"] == .int(20)
                && fields["following_clip_start_frame"] == .int(90)
                && fields["following_clip_shifted_frame_delta"] == .int(0)
                && fields["selected_to_following_gap_frames"] == .int(0)
        })

        // The neighbour blocks another reveal even though source tail remains.
        #expect(
            !model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 10,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjustment_ignored"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("lengthen")
                && fields["status"] == .string("unavailable")
        })
    }

    /// Revealing source inside a gap grows only the caption touching the moved
    /// edge; subtitles and VAD owned by the stationary neighbour do not move.
    @Test func trailingLengthenKeepsNeighborSubtitlesAndSpeechRangesFixed() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.editorInterfaceSettings.enableMagnetSnapping = false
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
                frameDelta: 20,
                minimumFrameCount: 2
            )
        )
        let importedFollowing = model.nleTimelineClips[1]
        model.nleTimelineClips[1] = makeNLESaveClip(
            id: importedFollowing.id,
            order: importedFollowing.order,
            sourcePath: importedFollowing.sourceURL?.path ?? "/tmp/Single.mov",
            startFrame: 90,
            endFrame: 120,
            sourceStartFrame: importedFollowing.sourceStartFrame,
            sourceEndFrame: importedFollowing.sourceEndFrame,
            sourceMediaFrameCount: importedFollowing.sourceMediaFrameCount,
            fps: importedFollowing.fps,
            sourceInstanceID: importedFollowing.sourceInstanceID
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "before"),
            SubtitleSegment(index: 2, start: 1.8, end: 70.0 / 30.0, text: "touching"),
            SubtitleSegment(index: 3, start: 3, end: 3.5, text: "after"),
            SubtitleSegment(index: 4, start: 3.5, end: 4, text: "last")
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.2, end: 0.8),
            WaveformSpeechRange(start: 3.1, end: 3.4)
        ]

        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 20,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(model.subtitles.map(\.text) == ["before", "touching", "after", "last"])
        #expect(abs(model.subtitles[0].start - 0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1) < 0.0001)
        // The caption touching the moved edge grows with the clip.
        #expect(abs(model.subtitles[1].start - 1.8) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)
        #expect(abs(model.subtitles[2].start - 3.0) < 0.0001)
        #expect(abs(model.subtitles[2].end - 3.5) < 0.0001)
        #expect(abs(model.subtitles[3].start - 3.5) < 0.0001)
        #expect(abs(model.subtitles[3].end - 4.0) < 0.0001)
        #expect(model.waveformSpeechRanges.count == 2)
        #expect(abs(model.waveformSpeechRanges[0].start - 0.2) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[0].end - 0.8) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[1].start - 3.1) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[1].end - 3.4) < 0.0001)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_single")
                && fields["direction"] == .string("lengthen")
                && fields["subtitle_boundary_sync_outcome"] == .string("adjusted")
                && fields["shifted_subtitle_count"] == .int(1)
                && fields["deleted_subtitle_count"] == .int(0)
        })

        // The local reveal stays one undoable edit.
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [70, 120])
        #expect(abs(model.subtitles[1].end - (70.0 / 30.0)) < 0.0001)
        #expect(abs(model.subtitles[2].start - 3) < 0.0001)
        #expect(abs(model.subtitles[3].end - 4) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[1].start - 3.1) < 0.0001)
    }

    /// Leading reveal consumes only the previous gap and leaves earlier source
    /// ranges fixed while growing the caption that touched the hidden edge.
    @Test func leadingLengthenConsumesGapWithoutMovingEarlierSubtitles() throws {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        #expect(model.splitNLEClip("clip_0_single", atFrame: 90))
        model.selectedNLEClipID = "clip_0_single_cut_90"
        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .shorten,
                frameDelta: 20,
                minimumFrameCount: 2
            )
        )
        let importedSelected = model.nleTimelineClips[1]
        model.nleTimelineClips[1] = makeNLESaveClip(
            id: importedSelected.id,
            order: importedSelected.order,
            sourcePath: importedSelected.sourceURL?.path ?? "/tmp/Single.mov",
            startFrame: 110,
            endFrame: 120,
            sourceStartFrame: importedSelected.sourceStartFrame,
            sourceEndFrame: importedSelected.sourceEndFrame,
            sourceMediaFrameCount: importedSelected.sourceMediaFrameCount,
            fps: importedSelected.fps,
            sourceInstanceID: importedSelected.sourceInstanceID
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 2.5, end: 3, text: "left"),
            SubtitleSegment(index: 2, start: 110.0 / 30.0, end: 115.0 / 30.0, text: "touching")
        ]

        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .lengthen,
                frameDelta: 20,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(model.nleTimelineClips[1].sourceStartFrame == 90)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 120)
        #expect(abs(model.subtitles[0].start - 2.5) < 0.0001)
        #expect(abs(model.subtitles[0].end - 3) < 0.0001)
        #expect(abs(model.subtitles[1].start - 3.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - (115.0 / 30.0)) < 0.0001)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 110])
        #expect(model.nleTimelineClips[1].sourceStartFrame == 110)
        #expect(abs(model.subtitles[1].start - (110.0 / 30.0)) < 0.0001)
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

    @Test func concurrentAutoCaptionCutPublishesBoundaryAndDefersSubtitleAlignment() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Concurrent Auto Caption.mov",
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
        let cutRequestID = UUID()
        model.autoCaptionRunAlignsCutsAndGaps = true
        model.autoCaptionDefersCutAlignmentUntilBothComplete = true
        model.autoCaptionDeferredCutAnalysisRequestID = cutRequestID
        model.beginProgressiveClipAnalysisEditBatch()
        model.timelineCutBoundaryCandidates = model.timelineCutBoundaryCandidates.merging(
            [TimelineCutBoundaryCandidate(frame: 60, kind: .exact)],
            totalFrames: 120
        )
        let revisionBefore = model.subtitleSourceRevision

        let result = model.applyProgressiveClipAnalysisBoundary(60)

        #expect(result.splitCount == 1)
        #expect(!result.didPublishSubtitleAlignment)
        #expect(model.subtitleSourceRevision == revisionBefore)
        #expect(model.timelineCutBoundaryCandidates.exactFrames == [60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        } == [30...58, 62...90])

        model.completeProgressiveClipAnalysisEditBatch(focusFrame: 60)

        #expect(model.autoCaptionDefersCutAlignmentUntilBothComplete)
        #expect(model.subtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        } == [30...58, 62...90])
    }

    @Test func autoCaptionCutReadinessRequiresMatchingSuccessfulRequests() async {
        let model = ContentViewModel(previewMode: false)
        let recognitionRequestID = model.beginWhisperRecognitionRequest()
        let cutRequestID = UUID()
        model.autoCaptionRunAlignsCutsAndGaps = true
        model.autoCaptionDefersCutAlignmentUntilBothComplete = true
        model.autoCaptionDeferredCutAnalysisRequestID = cutRequestID
        model.cutBoundaryDetectionLastTerminalRequestID = cutRequestID
        model.cutBoundaryDetectionLastStatus = "clip_analysis_ok"

        await model.awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
            task: Task {},
            cutRequestID: cutRequestID,
            recognitionRequestID: recognitionRequestID,
            sourceRevision: model.metadataRequestID
        )

        #expect(!model.autoCaptionDefersCutAlignmentUntilBothComplete)
        #expect(model.appliesAutoCaptionCutBoundaryMagnetNow)

        let staleCutRequestID = UUID()
        model.autoCaptionRunAlignsCutsAndGaps = true
        model.autoCaptionDefersCutAlignmentUntilBothComplete = true
        model.autoCaptionDeferredCutAnalysisRequestID = staleCutRequestID
        model.cutBoundaryDetectionLastTerminalRequestID = UUID()
        model.cutBoundaryDetectionLastStatus = "clip_analysis_ok"

        await model.awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
            task: Task {},
            cutRequestID: staleCutRequestID,
            recognitionRequestID: recognitionRequestID,
            sourceRevision: model.metadataRequestID
        )

        #expect(!model.autoCaptionDefersCutAlignmentUntilBothComplete)
        #expect(!model.appliesAutoCaptionCutBoundaryMagnetNow)
    }

    @Test func deferredCutCompletionKeepsForegroundEditAlignmentDisarmed() async {
        let model = ContentViewModel(previewMode: false)
        let recognitionRequestID = model.beginWhisperRecognitionRequest()
        let cutRequestID = UUID()
        model.autoCaptionRunAlignsCutsAndGaps = true
        model.autoCaptionDefersCutAlignmentUntilBothComplete = true
        model.autoCaptionDeferredCutAnalysisRequestID = cutRequestID
        model.subtitles = [SubtitleSegment(index: 1, start: 1, end: 2, text: "original")]
        model.beginProgressiveClipAnalysisEditBatch()
        model.subtitles = [SubtitleSegment(
            id: model.subtitles[0].id, index: 1, start: 1, end: 2, text: "user edit"
        )]
        model.completeProgressiveClipAnalysisEditBatch(focusFrame: nil)
        #expect(!model.autoCaptionRunAlignsCutsAndGaps)
        model.cutBoundaryDetectionLastTerminalRequestID = cutRequestID
        model.cutBoundaryDetectionLastStatus = "clip_analysis_ok"
        await model.awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
            task: Task {}, cutRequestID: cutRequestID,
            recognitionRequestID: recognitionRequestID,
            sourceRevision: model.metadataRequestID
        )
        #expect(!model.appliesAutoCaptionCutBoundaryMagnetNow)
        #expect(model.subtitles.first?.text == "user edit")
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
        // Both subtitle edges are six frames from the existing cut. A cut owns
        // the shared seam rather than the nearer of its two captions, so the
        // preceding end and the following start are both pulled onto the cut.
        // The project end is not a cut (3740f20fc: cuts are interior
        // provenance candidates), so the last caption keeps its 3.5 s end.
        #expect(ranges == [0...60, 60...105])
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
        // The VAD edge closes the seam; the project end is not a cut, so the
        // last caption keeps its authored 3.0 s end.
        #expect(ranges == [0...39, 39...90])
        #expect(model.statusMessage.contains("closed 1 short gaps"))

        #expect(!model.alignCurrentSubtitlesToCutsAndGaps())
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
        #expect(!model.undoSubtitleEdit())
    }

    // The name states the current contract: a cut owns the shared seam, so both
    // neighbouring edges move onto it rather than only the nearer one.
    @Test func explicitAlignCutsAndGapsClosesBothSeamsAtTheExactCut() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Closest cut edge.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let clipID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(clipID, atFrame: 45))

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
        // Both seams close at the exact cut; the project end is not a cut, so
        // the last caption keeps its authored 3.0 s end.
        #expect(ranges == [0...45, 45...90])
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

    @Test func progressiveAnalysisAtSilenceBoundarySkipsSnapAndCancellationRestoresCuts() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Silence boundary.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let clipID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(clipID, atFrame: 60, cutOrigin: .silence))
        #expect(!model.timelineCutBoundaryCandidates.subtitleAutoSnapFrames.contains(60))
        model.subtitleAutoSnapToCutEnabled = true
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1, end: 58.0 / 30, text: "left"),
            SubtitleSegment(index: 2, start: 62.0 / 30, end: 3, text: "right")
        ]
        let originalClips = model.nleTimelineClips
        let originalCandidates = model.timelineCutBoundaryCandidates
        let originalSubtitles = model.subtitles
        let revisionBefore = model.subtitleSourceRevision

        model.beginProgressiveClipAnalysisEditBatch()
        let existing = model.applyProgressiveClipAnalysisBoundary(60)
        #expect(existing.splitCount == 0)
        #expect(existing.reconciledExistingClipBoundary)
        #expect(existing.fallbackSnappedSubtitleEdgeCount == 0)
        #expect(!existing.didPublishSubtitleAlignment)
        #expect(model.subtitleSourceRevision == revisionBefore)
        #expect(model.subtitles == originalSubtitles)

        let progressive = model.applyProgressiveClipAnalysisBoundary(90)
        #expect(progressive.splitCount == 1)
        model.cancelProgressiveClipAnalysisEditBatch(
            reason: "precise_recovery_preserved_existing_cut_state",
            restoresPlayback: false
        )
        #expect(model.nleTimelineClips == originalClips)
        #expect(model.timelineCutBoundaryCandidates == originalCandidates)
        #expect(model.subtitles == originalSubtitles)
        #expect(!model.timelineCutBoundaryCandidates.subtitleAutoSnapFrames.contains(60))
    }

    @Test func preciseRecoveryRestoresManualAndSilenceCutsBeforeApplyingExactFrames() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model, sourceName: "Precise recovery.mov", duration: 4, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let firstID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(firstID, atFrame: 30, cutOrigin: .manual))
        let lastID = try #require(model.nleTimelineClips.last?.id)
        #expect(model.splitNLEClip(lastID, atFrame: 60, cutOrigin: .silence))
        let baselineClips = model.nleTimelineClips
        let baselineCandidates = model.timelineCutBoundaryCandidates

        model.beginProgressiveClipAnalysisEditBatch()
        #expect(model.applyProgressiveClipAnalysisBoundary(89).splitCount == 1)
        #expect(model.applyProgressiveClipAnalysisBoundary(91).splitCount == 1)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 60, 89, 91, 120])

        try #require(model.restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
            intent: .combinedAfterSilence
        ))
        #expect(model.nleTimelineClips == baselineClips)
        #expect(model.timelineCutBoundaryCandidates == baselineCandidates)
        model.timelineCutBoundaryCandidates = model.timelineCutBoundaryCandidates.merging(
            [30, 60, 90].map { .init(frame: $0, kind: .exact, origin: .analysis) },
            totalFrames: 120
        )
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
            [30, 60, 90], defersExpensiveMediaRefresh: true
        ) == 1)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 60, 90, 120])
        #expect(model.nleTimelineClips.map(\.sourceStartFrame) == [0, 30, 60, 90])
        #expect(model.nleTimelineClips.map(\.sourceFrameCount) == [30, 30, 30, 30])
        #expect(model.timelineCutBoundaryCandidates.candidates.map(\.frame) == [30, 60, 90])
        #expect(model.timelineCutBoundaryCandidates.candidates.map(\.origin) == [
            .manual, .silence, .analysis
        ])
        #expect(!model.timelineCutBoundaryCandidates.subtitleAutoSnapFrames.contains(60))
        model.cancelProgressiveClipAnalysisEditBatch(
            reason: "unit_test", restoresPlayback: false
        )
        #expect(model.nleTimelineClips == baselineClips)
        #expect(model.timelineCutBoundaryCandidates == baselineCandidates)
    }

    @Test func preciseRecoveryKeepsPreexistingNearbyCutsForEditedAndConcurrentAnalysis() throws {
        for intent in [VideoClipAnalysisRunIntent.editedQueueReanalysis, .automaticConcurrent] {
            let model = ContentViewModel(previewMode: false)
            appendNLEMetadataClip(
                to: model, sourceName: "Nearby manual cut.mov", duration: 4, fps: 30,
                resolution: CGSize(width: 1920, height: 1080)
            )
            let firstID = try #require(model.nleTimelineClips.first?.id)
            #expect(model.splitNLEClip(firstID, atFrame: 89, cutOrigin: .manual))
            let baseline = model.nleTimelineClips
            model.beginProgressiveClipAnalysisEditBatch()
            #expect(model.applyProgressiveClipAnalysisBoundary(91).splitCount == 1)
            try #require(model.restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
                intent: intent
            ))
            #expect(model.nleTimelineClips == baseline)
            model.timelineCutBoundaryCandidates = model.timelineCutBoundaryCandidates.merging(
                [.init(frame: 89, kind: .exact, origin: .analysis),
                 .init(frame: 90, kind: .exact, origin: .analysis)],
                totalFrames: 120
            )
            #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
                [90], defersExpensiveMediaRefresh: true
            ) == 1)
            #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [89, 90, 120])
            #expect(model.timelineCutBoundaryCandidates.candidates.map(\.origin) == [
                .manual, .analysis
            ])
            model.cancelProgressiveClipAnalysisEditBatch(
                reason: "unit_test", restoresPlayback: false
            )
            #expect(model.nleTimelineClips == baseline)
        }
    }

    @Test func preciseRecoveryKeepsAManualSplitMadeWhileTheAnalysisWasRunning() throws {
        for sourceCount in [1, 2] {
            for intent in [VideoClipAnalysisRunIntent.standaloneManual, .automaticConcurrent] {
                let model = ContentViewModel(previewMode: false)
                appendNLEMetadataClip(
                    to: model, sourceName: "First source.mov", duration: 4, fps: 30,
                    resolution: CGSize(width: 1920, height: 1080)
                )
                if sourceCount == 2 {
                    appendNLEMetadataClip(
                        to: model, sourceName: "Second source.mov", duration: 2, fps: 30,
                        resolution: CGSize(width: 1920, height: 1080)
                    )
                }
                let baseline = model.nleTimelineClips
                let sourceEnds = baseline.map(\.timelineEndFrame)
                model.beginProgressiveClipAnalysisEditBatch()
                #expect(model.applyProgressiveClipAnalysisBoundary(89).splitCount == 1)
                let firstID = try #require(model.nleTimelineClips.first?.id)
                #expect(model.splitNLEClip(firstID, atFrame: 30, cutOrigin: .manual))

                try #require(model.reconcileProgressiveClipAnalysisCutsForPreciseRecovery(
                    intent: intent, supersededAnalysisFrames: [89]
                ))
                #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30] + sourceEnds)
                #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
                    [90], defersExpensiveMediaRefresh: true
                ) == 1)
                #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 90] + sourceEnds)
                #expect(model.timelineCutBoundaryCandidates.candidates.first {
                    $0.frame == 30
                }?.origin == .manual)
                // Cancelling takes out every cut the analysis made and keeps
                // the user's own split.
                model.cancelProgressiveClipAnalysisEditBatch(
                    reason: "unit_test", restoresPlayback: false
                )
                #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30] + sourceEnds)
                #expect(baseline.count == sourceCount)
            }
        }
    }

    @Test func cancellingAnAnalysisKeepsTheEditTheUserMadeWhileItRan() throws {
        for edit in ["trim", "reorder", "delete"] {
            let model = ContentViewModel(previewMode: false)
            appendNLEMetadataClip(
                to: model, sourceName: "First source.mov", duration: 4, fps: 30,
                resolution: CGSize(width: 1920, height: 1080)
            )
            appendNLEMetadataClip(
                to: model, sourceName: "Second source.mov", duration: 2, fps: 30,
                resolution: CGSize(width: 1920, height: 1080)
            )
            let firstInstance = try #require(model.nleTimelineClips.first?.sourceInstanceID)
            let secondID = try #require(model.nleTimelineClips.last?.id)
            model.beginProgressiveClipAnalysisEditBatch()
            #expect(model.applyProgressiveClipAnalysisBoundary(60).splitCount == 1)
            _ = model.focusNLEClip(secondID)
            switch edit {
            case "trim":
                #expect(model.adjustSelectedNLEClip(
                    edge: .trailing, direction: .shorten, frameDelta: 10
                ))
            case "reorder":
                #expect(model.moveNLEClip(secondID, toSameTrackIndex: 0))
            default:
                #expect(model.hideFocusedNLEClipFromVideoPlayer())
            }
            let placed = try #require(
                model.progressiveClipAnalysisTimelineFrame(forAnalysisFrame: 90)
            )
            #expect(model.applyProgressiveClipAnalysisBoundary(placed).splitCount == 1)

            model.cancelProgressiveClipAnalysisEditBatch(
                reason: "unit_test", restoresPlayback: false
            )
            let first = model.nleTimelineClips.filter { $0.sourceInstanceID == firstInstance }
            #expect(first.map(\.sourceStartFrame) == [0])
            #expect(first.first?.sourceEndFrame == 120)
            let second = try #require(model.nleTimelineClips.first {
                $0.sourceInstanceID != firstInstance
            })
            switch edit {
            case "trim":
                #expect(second.sourceEndFrame - second.sourceStartFrame == 50)
            case "reorder":
                #expect(second.timelineStartFrame == 0)
            default:
                #expect(second.isDeleted)
            }
        }
    }

    @Test func undoWalksBackThroughAnalysisCutsAndTheEditMadeBetweenThem() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model, sourceName: "First source.mov", duration: 4, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model, sourceName: "Second source.mov", duration: 2, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let baseline = model.nleTimelineClips
        let firstInstance = try #require(baseline.first?.sourceInstanceID)
        let secondID = try #require(baseline.last?.id)
        func firstSourceCuts() -> [Int] {
            model.nleTimelineClips.filter { $0.sourceInstanceID == firstInstance }
                .map(\.sourceStartFrame).sorted()
        }
        func secondLength() -> Int {
            model.nleTimelineClips.first { $0.sourceInstanceID != firstInstance }
                .map { $0.sourceEndFrame - $0.sourceStartFrame } ?? -1
        }
        model.beginProgressiveClipAnalysisEditBatch()
        #expect(model.applyProgressiveClipAnalysisBoundary(60).splitCount == 1)
        _ = model.focusNLEClip(secondID)
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 10))
        #expect(model.applyProgressiveClipAnalysisBoundary(90).splitCount == 1)
        model.completeProgressiveClipAnalysisEditBatch(focusFrame: nil)
        #expect(firstSourceCuts() == [0, 60, 90])
        #expect(secondLength() == 50)

        // The cut found after the edit goes first, then the edit, then the
        // cut found before it.
        _ = model.undoSubtitleEdit()
        #expect(firstSourceCuts() == [0, 60])
        #expect(secondLength() == 50)
        _ = model.undoSubtitleEdit()
        #expect(firstSourceCuts() == [0, 60])
        #expect(secondLength() == 60)
        _ = model.undoSubtitleEdit()
        #expect(model.nleTimelineClips == baseline)
    }

    @Test func aCutFoundAfterTheUserEditedTheTimelineLandsOnTheFootageItWasFoundIn() throws {
        for edit in ["trim", "reorder", "delete"] {
            let model = ContentViewModel(previewMode: false)
            appendNLEMetadataClip(
                to: model, sourceName: "First source.mov", duration: 4, fps: 30,
                resolution: CGSize(width: 1920, height: 1080)
            )
            appendNLEMetadataClip(
                to: model, sourceName: "Second source.mov", duration: 2, fps: 30,
                resolution: CGSize(width: 1920, height: 1080)
            )
            let firstInstance = try #require(model.nleTimelineClips.first?.sourceInstanceID)
            model.beginProgressiveClipAnalysisEditBatch()
            #expect(model.applyProgressiveClipAnalysisBoundary(89).splitCount == 1)
            let firstID = try #require(model.nleTimelineClips.first?.id)
            _ = model.focusNLEClip(firstID)
            switch edit {
            case "trim":
                #expect(model.adjustSelectedNLEClip(
                    edge: .trailing, direction: .shorten, frameDelta: 10
                ))
            case "reorder":
                #expect(model.moveNLEClip(firstID, toSameTrackIndex: 1))
            default:
                #expect(model.hideFocusedNLEClipFromVideoPlayer())
            }

            // The run keeps going on the edited timeline, and a cut it reports
            // at analysis frame 100 still opens on source frame 100.
            #expect(model.progressiveClipAnalysisAcceptsResults(requestedTotalFrames: 180))
            let placed = try #require(
                model.progressiveClipAnalysisTimelineFrame(forAnalysisFrame: 100)
            )
            #expect(placed == ["trim": 90, "reorder": 11, "delete": 100][edit])
            #expect(model.applyProgressiveClipAnalysisBoundary(placed).splitCount == 1)
            let opened = try #require(model.nleTimelineClips.first {
                $0.timelineStartFrame == placed
            })
            #expect(opened.sourceInstanceID == firstInstance)
            #expect(opened.sourceStartFrame == 100)
            // Footage the user trimmed away takes no cut.
            if edit == "trim" {
                #expect(model.progressiveClipAnalysisTimelineFrame(forAnalysisFrame: 85) == nil)
            }
            if edit == "delete" {
                #expect(model.nleTimelineHiddenMarkers.count == 1)
                // The hidden clip (0..<89) takes no drawn width, so the cut's
                // marker sits 89 frames earlier than its stored frame, and a
                // cut inside the hidden clip gets no marker.
                #expect(model.drawnCutCandidateFrame(forTimelineFrame: 100) == 11)
                #expect(model.drawnCutCandidateFrame(forTimelineFrame: 40) == nil)
            } else {
                #expect(model.drawnCutCandidateFrame(forTimelineFrame: placed)
                    == placed)
            }
        }
    }

    @Test func preciseRecoveryKeepsATrimReorderOrDeleteMadeWhileTheAnalysisWasRunning() throws {
        for edit in ["trim", "reorder", "delete"] {
            for intent in [VideoClipAnalysisRunIntent.standaloneManual, .automaticConcurrent] {
                let model = ContentViewModel(previewMode: false)
                appendNLEMetadataClip(
                    to: model, sourceName: "First source.mov", duration: 4, fps: 30,
                    resolution: CGSize(width: 1920, height: 1080)
                )
                appendNLEMetadataClip(
                    to: model, sourceName: "Second source.mov", duration: 2, fps: 30,
                    resolution: CGSize(width: 1920, height: 1080)
                )
                let firstInstance = try #require(model.nleTimelineClips.first?.sourceInstanceID)
                let secondID = try #require(model.nleTimelineClips.last?.id)
                model.beginProgressiveClipAnalysisEditBatch()
                #expect(model.applyProgressiveClipAnalysisBoundary(60).splitCount == 1)
                #expect(model.applyProgressiveClipAnalysisBoundary(89).splitCount == 1)
                _ = model.focusNLEClip(secondID)
                switch edit {
                case "trim":
                    #expect(model.adjustSelectedNLEClip(
                        edge: .trailing, direction: .shorten, frameDelta: 10
                    ))
                case "reorder":
                    #expect(model.moveNLEClip(secondID, toSameTrackIndex: 0))
                default:
                    #expect(model.hideFocusedNLEClipFromVideoPlayer())
                }

                // Recovery moves the cut at 89 to 90. The other cut and the
                // user's edit stay exactly as they were.
                try #require(model.reconcileProgressiveClipAnalysisCutsForPreciseRecovery(
                    intent: intent, supersededAnalysisFrames: [89]
                ))
                let placed = [60, 90].compactMap {
                    model.progressiveClipAnalysisTimelineFrame(forAnalysisFrame: $0)
                }
                _ = model.autoSplitNLETimelineAtConfirmedCutBoundaries(
                    placed, defersExpensiveMediaRefresh: true
                )
                let first = model.nleTimelineClips.filter { $0.sourceInstanceID == firstInstance }
                #expect(first.map(\.sourceStartFrame).sorted() == [0, 60, 90])
                let second = try #require(model.nleTimelineClips.first {
                    $0.sourceInstanceID != firstInstance
                })
                switch edit {
                case "trim":
                    #expect(second.sourceEndFrame - second.sourceStartFrame == 50)
                case "reorder":
                    #expect(second.timelineStartFrame == 0)
                default:
                    #expect(second.isDeleted)
                    #expect(model.nleTimelineHiddenMarkers.count == 1)
                }
            }
        }
    }

    @Test func preciseRecoveryReplaysOverATwoSourceTimelineThatCannotMerge() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model, sourceName: "First source.mov", duration: 4, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model, sourceName: "Second source.mov", duration: 2, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let baseline = model.nleTimelineClips
        try #require(baseline.map(\.timelineEndFrame) == [120, 180])
        let baselineCandidates = model.timelineCutBoundaryCandidates

        model.beginProgressiveClipAnalysisEditBatch()
        #expect(!model.resetNLETimelineToSingleClipForFreshVAD(defersEditCommit: true))
        #expect(model.applyProgressiveClipAnalysisBoundary(89).splitCount == 1)
        #expect(model.applyProgressiveClipAnalysisBoundary(91).splitCount == 1)

        try #require(model.restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
            intent: .standaloneManual
        ))
        #expect(model.nleTimelineClips == baseline)
        #expect(model.timelineCutBoundaryCandidates == baselineCandidates)
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
            [90], defersExpensiveMediaRefresh: true
        ) == 1)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 180])
        model.cancelProgressiveClipAnalysisEditBatch(
            reason: "unit_test", restoresPlayback: false
        )
        #expect(model.nleTimelineClips == baseline)
    }

    @Test func preciseRecoveryRetainsReorderedSourceSpansThroughSaveAndReopen() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(previewMode: false, localProjectStore: localProject.store)
        appendNLEMetadataClip(
            to: model, sourceName: "Reordered recovery.mov", duration: 3, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        // Source frames 30..<60 were deleted, and the tail was moved to the front.
        model.nleTimelineClips = [
            makeNLESaveClip(id: "tail", order: 0, sourcePath: "/tmp/Reordered recovery.mov",
                startFrame: 0, endFrame: 30, sourceStartFrame: 90, sourceEndFrame: 120,
                sourceMediaFrameCount: 120, sourceInstanceID: "original"),
            makeNLESaveClip(id: "head", order: 1, sourcePath: "/tmp/Reordered recovery.mov",
                startFrame: 30, endFrame: 60, sourceStartFrame: 0, sourceEndFrame: 30,
                sourceMediaFrameCount: 120, sourceInstanceID: "original"),
            makeNLESaveClip(id: "middle", order: 2, sourcePath: "/tmp/Reordered recovery.mov",
                startFrame: 60, endFrame: 90, sourceStartFrame: 60, sourceEndFrame: 90,
                sourceMediaFrameCount: 120, sourceInstanceID: "original")
        ]
        model.timelineCutBoundaryCandidates = .init(candidates: [
            .init(frame: 30, kind: .exact, origin: .manual),
            .init(frame: 60, kind: .exact, origin: .silence)
        ], totalFrames: 90)
        model.subtitles = [SubtitleSegment(index: 1, start: 0.1, end: 0.8, text: "tail")]
        let baseline = model.nleTimelineClips
        model.beginProgressiveClipAnalysisEditBatch()
        #expect(model.applyProgressiveClipAnalysisBoundary(44).splitCount == 1)
        #expect(model.applyProgressiveClipAnalysisBoundary(46).splitCount == 1)
        try #require(model.restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
            intent: .editedQueueReanalysis
        ))
        #expect(model.nleTimelineClips == baseline)
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
            [45], defersExpensiveMediaRefresh: true
        ) == 1)
        model.completeProgressiveClipAnalysisEditBatch(focusFrame: 45)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 45, 60, 90])
        #expect(model.nleTimelineClips.map(\.sourceStartFrame) == [90, 0, 15, 60])
        #expect(model.nleTimelineClips.map(\.sourceEndFrame) == [120, 15, 30, 90])
        #expect(model.nleTimelineClips.allSatisfy { $0.sourceInstanceID == "original" })

        let savedProjectURL = localProject.directory.appendingPathComponent(
            "PreciseRecovery.finalier", isDirectory: true
        )
        #expect(await model.saveProjectAsFCPXML(
            to: savedProjectURL, reason: "precise_recovery_roundtrip_test", silent: true
        ))
        let loaded = try FinalierProjectStore.open(url: savedProjectURL).decoded
        #expect(loaded.timeline.clips.map(\.timelineEndFrame) == [30, 45, 60, 90])
        #expect(loaded.timeline.clips.map(\.sourceStartFrame) == [90, 0, 15, 60])
        #expect(loaded.timeline.clips.map(\.sourceEndFrame) == [120, 15, 30, 90])
        #expect(loaded.timeline.cutEvidence.map(\.frame) == [30, 45, 60])
        let reopened = ContentViewModel(previewMode: false, localProjectStore: localProject.store)
        reopened.loadFinalierProject(from: savedProjectURL)
        #expect(reopened.nleTimelineClips == model.nleTimelineClips)
        #expect(reopened.timelineCutBoundaryCandidates == model.timelineCutBoundaryCandidates)
        #expect(reopened.subtitles.map(\.text) == ["tail"])
    }

    @Test func preciseRecoveryKeepsForegroundSubtitleEditAndOneAnalysisUndo() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model, sourceName: "Edited recovery.mov", duration: 4, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let firstID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(firstID, atFrame: 60, cutOrigin: .silence))
        let baselineClips = model.nleTimelineClips
        let baselineCandidates = model.timelineCutBoundaryCandidates
        let subtitle = SubtitleSegment(index: 1, start: 1.8, end: 2.2, text: "Draft")
        model.subtitles = [subtitle]
        model.subtitleAutoSnapToCutEnabled = true
        model.beginProgressiveClipAnalysisEditBatch()
        #expect(model.applyProgressiveClipAnalysisBoundary(89).splitCount == 1)
        #expect(model.applyProgressiveClipAnalysisBoundary(91).splitCount == 1)
        model.updateSubtitleText(for: subtitle.id, to: "Owner edit")
        let ownerSubtitles = model.subtitles
        try #require(model.restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
            intent: .automaticConcurrent
        ))
        #expect(model.subtitles == ownerSubtitles)
        #expect(model.detectProgressiveClipAnalysisConcurrentSubtitleEdit())
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
            [90], defersExpensiveMediaRefresh: true, allowsSubtitleAutoSnap: false
        ) == 1)
        model.completeProgressiveClipAnalysisEditBatch(focusFrame: 90)
        await model.nleClipEditProjectionCacheHydrationTask?.value
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 90, 120])
        #expect(model.nleClipEditProjectionCache?.clipCount == 3)
        #expect(model.subtitles == ownerSubtitles)
        #expect(recorder.events.filter { $0.0 == "clip_analysis_edit_batch_completed" }.count == 1)
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips == baselineClips)
        #expect(model.timelineCutBoundaryCandidates == baselineCandidates)
        #expect(model.subtitles == ownerSubtitles)
    }

    @Test func preciseRecoveryKeepsExplicitFreshResetSemantics() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model, sourceName: "Fresh recovery.mov", duration: 4, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let firstID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(firstID, atFrame: 60, cutOrigin: .silence))
        let baseline = model.nleTimelineClips
        model.beginProgressiveClipAnalysisEditBatch()
        #expect(model.resetNLETimelineToSingleClipForFreshVAD(defersEditCommit: true))
        #expect(model.applyProgressiveClipAnalysisBoundary(89).splitCount == 1)
        #expect(model.applyProgressiveClipAnalysisBoundary(91).splitCount == 1)
        try #require(model.restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
            intent: .standaloneManual
        ))
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [120])
        #expect(model.timelineCutBoundaryCandidates.candidates.isEmpty)
        #expect(model.autoSplitNLETimelineAtConfirmedCutBoundaries(
            [90], defersExpensiveMediaRefresh: true
        ) == 1)
        model.completeProgressiveClipAnalysisEditBatch(focusFrame: 90)
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips == baseline)
    }

    @Test func preciseRecoveryWithoutAnalysisSnapshotDoesNotMutateTimeline() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model, sourceName: "No recovery batch.mov", duration: 4, fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let firstID = try #require(model.nleTimelineClips.first?.id)
        #expect(model.splitNLEClip(firstID, atFrame: 60, cutOrigin: .manual))
        let baseline = model.currentNLETimelineEditSnapshot()
        #expect(!model.restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
            intent: .combinedAfterSilence
        ))
        #expect(model.currentNLETimelineEditSnapshot() == baseline)
    }

    @Test func progressiveCutBatchDefersHeavyMediaRefreshAndRegistersOneUndo() async {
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
        await model.nleClipEditProjectionCacheHydrationTask?.value

        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.nleClipEditProjectionCache?.clipCount == 3)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_edit_projection_cache_prepared"
                && fields["reason"] == .string("cut_analysis_final_commit")
                && fields["status"] == .string("ok")
        })
        // rev430: a batch of pure same-source splits keeps the single direct-loaded
        // source, so it takes the zero-rebuild route — no composition rebuild is
        // started, and the batch reports the media output as unchanged.
        #expect(recorder.events.filter { $0.0 == "nle_multisource_composition_rebuild_started" }.isEmpty)
        #expect(recorder.events.contains { event, fields in
            event == "clip_analysis_edit_batch_completed"
                && fields["single_composition_rebuild_requested"] == .bool(false)
                && fields["composition_rebuild_requested"] == .bool(false)
                && fields["media_output_unchanged"] == .bool(true)
                && fields["single_loaded_source_identity"] == .bool(true)
        })
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split_media_preserved"
                && fields["composition_rebuild_requested"] == .bool(false)
                && fields["status"] == .string("zero_rebuild_zero_recompute")
        })
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.count == 1)
        #expect(model.isVideoLoaded)
        #expect(model.fallbackFinalCutProjectExportVideo != nil)
    }

    @Test func progressiveCutBatchKeepsForegroundSubtitleEditAndUndoSeparatesCuts() async {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Concurrent edit.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let source = SubtitleSegment(
            index: 1,
            start: 1.8,
            end: 2.2,
            text: "Draft"
        )
        model.subtitles = [source]
        model.subtitleAutoSnapToCutEnabled = true

        model.beginProgressiveClipAnalysisEditBatch()
        model.updateSubtitleText(for: source.id, to: "Owner edit")
        let result = model.applyProgressiveClipAnalysisBoundary(60)

        #expect(result.splitCount == 1)
        #expect(!result.didPublishSubtitleAlignment)
        #expect(model.nleTimelineClips.count == 2)
        #expect(model.subtitles.first?.text == "Owner edit")
        #expect(model.subtitles.first?.start == 1.8)
        #expect(model.subtitles.first?.end == 2.2)

        model.completeProgressiveClipAnalysisEditBatch(focusFrame: 60)
        await model.nleClipEditProjectionCacheHydrationTask?.value
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.count == 1)
        #expect(model.subtitles.first?.text == "Owner edit")
        #expect(model.subtitles.first?.start == 1.8)
        #expect(model.subtitles.first?.end == 2.2)
    }

    @Test func progressiveCutCancellationDoesNotRestoreOverForegroundSubtitleEdit() {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "Concurrent cancellation.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let source = SubtitleSegment(
            index: 1,
            start: 1.8,
            end: 2.2,
            text: "Draft"
        )
        model.subtitles = [source]
        model.subtitleAutoSnapToCutEnabled = true
        model.autoCaptionRunAlignsCutsAndGaps = true
        model.autoCaptionDefersCutAlignmentUntilBothComplete = true
        model.autoCaptionDeferredCutAnalysisRequestID = UUID()

        model.beginProgressiveClipAnalysisEditBatch()
        model.updateSubtitleText(for: source.id, to: "Owner edit")
        _ = model.applyProgressiveClipAnalysisBoundary(60)
        model.cancelProgressiveClipAnalysisEditBatch(
            reason: "unit_test",
            restoresPlayback: false
        )

        #expect(model.nleTimelineClips.count == 1)
        #expect(model.subtitles.first?.text == "Owner edit")
        #expect(model.subtitles.first?.start == 1.8)
        #expect(model.subtitles.first?.end == 2.2)
        #expect(!model.autoCaptionRunAlignsCutsAndGaps)
        #expect(!model.autoCaptionDefersCutAlignmentUntilBothComplete)
        #expect(model.autoCaptionDeferredCutAnalysisRequestID == nil)
    }

    @Test func cutSnapPreservesShortCaptionsAndRevertsOnlyTheConflictingEdge() throws {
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
        #expect(realSubtitles.count == 2)
        #expect(realSubtitles[0].id == first.id)
        #expect(realSubtitles[0].text == first.text)
        #expect(realSubtitles[1].id == second.id)
        #expect(realSubtitles[1].text == second.text)
        #expect(FrameClockSync.segmentFrameRange(for: realSubtitles[0], fps: 30) == 30...40)
        #expect(FrameClockSync.segmentFrameRange(for: realSubtitles[1], fps: 30) == 40...54)
        #expect(model.subtitleSourceRevision > revisionBefore)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_cut_boundary_alignment_completed"
                && fields["boundary_frame"] == .int(30)
                && fields["merged_subtitle_count"] == .int(0)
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
        #expect(FrameClockSync.segmentFrameRange(for: realSubtitles[1], fps: 30) == 41...55)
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

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.2, end: 2.8)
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
                && fields["shifted_speech_range_count"] == .int(1)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.waveformSpeechRanges == originalRanges)
    }

    @Test func selectedNLEClipLeadingLengthenKeepsAbsoluteVADRangesAndRecordsUndo() throws {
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
        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .shorten,
                frameDelta: 15,
                minimumFrameCount: 2
            )
        )
        let importedSelected = model.nleTimelineClips[2]
        model.nleTimelineClips[2] = makeNLESaveClip(
            id: importedSelected.id,
            order: importedSelected.order,
            sourcePath: importedSelected.sourceURL?.path ?? "/tmp/Second.mov",
            startFrame: 135,
            endFrame: 150,
            sourceStartFrame: importedSelected.sourceStartFrame,
            sourceEndFrame: importedSelected.sourceEndFrame,
            sourceMediaFrameCount: importedSelected.sourceMediaFrameCount,
            fps: importedSelected.fps,
            sourceInstanceID: importedSelected.sourceInstanceID
        )
        let originalRanges = [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.7, end: 4.9)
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
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 150])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 30)
        #expect(model.nleTimelineClips[2].sourceEndFrame == 60)
        #expect(model.waveformSpeechRanges == originalRanges)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second_cut_120")
                && fields["edge"] == .string("leading")
                && fields["direction"] == .string("lengthen")
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(0)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 135])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 150])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 45)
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
        let keptSubtitleID = UUID()
        let coveredSubtitleID = UUID()
        model.subtitles = [
            SubtitleSegment(
                id: keptSubtitleID,
                index: 1,
                start: 0.5,
                end: 1.0,
                text: "kept source"
            ),
            SubtitleSegment(
                id: coveredSubtitleID,
                index: 2,
                start: 3.5,
                end: 4.0,
                text: "covered source"
            )
        ]

        #expect(model.overwriteNLEClipProposal(proposal))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_a"])
        #expect(model.nleTimelineClips[0].timelineStartFrame == 0)
        #expect(model.nleTimelineClips[0].timelineEndFrame == 150)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 150)
        #expect(model.selectedNLEClipID == "clip_a")
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 0.5, end: 1.0)])
        #expect(model.subtitles.map(\.id) == [keptSubtitleID])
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

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_a", "clip_b"])
        #expect(model.subtitles.map(\.id) == [keptSubtitleID, coveredSubtitleID])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.5, end: 4.0)
        ])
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
                // A merge-proposal delete is a join, not a hide: it really removes
                // the covered clip, so it still logs the removed id under the old
                // name. FEAT-027 changed the video panel's button, not this path.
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

    @Test func directClipDropSplitsCrossBoundarySubtitleAndUndoRestoresOneCaption() throws {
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
        let firstClipID = try #require(
            model.nleTimelineClips.first(where: { $0.displayName == "First.mov" })?.id
        )
        let subtitleBefore = SubtitleSegment(
            index: 1,
            start: FrameClockSync.time(for: 80, fps: 30),
            end: FrameClockSync.time(for: 100, fps: 30),
            text: "crosses clip boundary"
        )
        model.subtitles = [subtitleBefore]

        #expect(model.moveNLEClip(firstClipID, toSameTrackIndex: 1))

        #expect(model.nleTimelineClips.map(\.displayName) == ["Second.mov", "First.mov"])
        #expect(model.selectedNLEClipID == firstClipID)
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.text) == ["crosses clip boundary", "crosses clip boundary"])
        #expect(abs(model.subtitles[0].start - FrameClockSync.time(for: 0, fps: 30)) < 0.0001)
        #expect(abs(model.subtitles[0].end - FrameClockSync.time(for: 10, fps: 30)) < 0.0001)
        #expect(abs(model.subtitles[1].start - FrameClockSync.time(for: 140, fps: 30)) < 0.0001)
        #expect(abs(model.subtitles[1].end - FrameClockSync.time(for: 150, fps: 30)) < 0.0001)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.displayName) == ["First.mov", "Second.mov"])
        #expect(model.subtitles == [subtitleBefore])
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

    @Test func nilURLRuntimeAssetsNeverAliasDistinctSourceInstances() {
        let model = ContentViewModel(previewMode: false)
        func clip(id: String, sourceInstanceID: String) -> AISSProjectMappedClip {
            AISSProjectMappedClip(
                id: id,
                order: id == "first" ? 0 : 1,
                kind: .video,
                sourceURL: nil,
                displayName: "Imported.mov",
                timelineStartFrame: id == "first" ? 0 : 30,
                timelineEndFrame: id == "first" ? 30 : 60,
                timelineStart: id == "first" ? 0 : 1,
                timelineEnd: id == "first" ? 1 : 2,
                sourceFrameCount: 30,
                sourceDuration: 1,
                sourceMediaFrameCount: 30,
                fps: 30,
                sourceSize: CGSize(width: 1920, height: 1080),
                sourceInstanceID: sourceInstanceID
            )
        }

        let first = clip(id: "first", sourceInstanceID: "source-a")
        let sameSourceDescendant = clip(
            id: "second",
            sourceInstanceID: "source-a"
        )
        let distinctSource = clip(id: "second", sourceInstanceID: "source-b")

        #expect(model.isSameRuntimeMedia(first, sameSourceDescendant))
        #expect(!model.isSameRuntimeMedia(first, distinctSource))
    }

    @Test func rippleLengthenLeadingAndTrailingPushesFollowingClipsSubtitlesAndSpeechRanges() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        func mapped(
            id: String,
            order: Int,
            start: Int,
            end: Int,
            sourceStart: Int,
            sourceEnd: Int,
            mediaFrames: Int
        ) -> AISSProjectMappedClip {
            let sourceCount = max(1, sourceEnd - sourceStart)
            return AISSProjectMappedClip(
                id: id,
                timelineTrackID: "video_track_0",
                timelineTrackType: "video",
                timelineTrackOrder: 0,
                order: order,
                kind: .video,
                sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
                displayName: "\(id).mov",
                timelineStartFrame: start,
                timelineEndFrame: end,
                timelineStart: FrameClockSync.time(for: start, fps: 30),
                timelineEnd: FrameClockSync.time(for: end, fps: 30),
                sourceFrameCount: sourceCount,
                sourceDuration: FrameClockSync.time(for: sourceCount, fps: 30),
                sourceStartFrame: sourceStart,
                sourceEndFrame: sourceEnd,
                sourceMediaFrameCount: mediaFrames,
                fps: 30,
                sourceSize: CGSize(width: 1920, height: 1080),
                sourceInstanceID: "instance_\(id)"
            )
        }
        let initialClips = [
            mapped(id: "clip_a", order: 0, start: 0, end: 60, sourceStart: 0, sourceEnd: 60, mediaFrames: 180),
            mapped(id: "clip_b", order: 1, start: 60, end: 120, sourceStart: 30, sourceEnd: 90, mediaFrames: 180),
            mapped(id: "clip_c", order: 2, start: 120, end: 180, sourceStart: 0, sourceEnd: 60, mediaFrames: 180)
        ]
        model.nleTimelineClips = initialClips
        model.videoState.totalFrames = 180
        model.videoState.fps = 30
        let subA = SubtitleSegment(index: 1, start: 0.2, end: 1.0, text: "a")
        let subB = SubtitleSegment(index: 2, start: 2.5, end: 3.5, text: "b")
        let subC = SubtitleSegment(index: 3, start: 4.5, end: 5.5, text: "c")
        model.subtitles = [subA, subB, subC]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 2.5, end: 3.5),
            WaveformSpeechRange(start: 4.5, end: 5.5)
        ]
        let initialSubtitles = model.subtitles

        model.selectedNLEClipID = "clip_b"
        #expect(model.adjustSelectedNLEClip(edge: .leading, direction: .lengthen, frameDelta: 30, minimumFrameCount: 1))
        #expect(model.nleTimelineClips[0].timelineStartFrame == 0)
        #expect(model.nleTimelineClips[0].timelineEndFrame == 60)
        #expect(model.nleTimelineClips[1].timelineStartFrame == 60)
        #expect(model.nleTimelineClips[1].timelineEndFrame == 150)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 90)
        #expect(model.nleTimelineClips[2].timelineStartFrame == 150)
        #expect(model.nleTimelineClips[2].timelineEndFrame == 210)
        let afterLeadingSubB = try #require(model.subtitles.first { $0.id == subB.id })
        let afterLeadingSubC = try #require(model.subtitles.first { $0.id == subC.id })
        #expect(abs(afterLeadingSubB.start - 3.5) < 0.04)
        #expect(abs(afterLeadingSubB.end - 4.5) < 0.04)
        #expect(abs(afterLeadingSubC.start - 5.5) < 0.04)
        #expect(abs(afterLeadingSubC.end - 6.5) < 0.04)
        #expect(model.waveformSpeechRanges.count == 2)
        #expect(abs(model.waveformSpeechRanges[0].start - 3.5) < 0.04)
        #expect(abs(model.waveformSpeechRanges[1].start - 5.5) < 0.04)

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120, 180])
        #expect(model.subtitles == initialSubtitles)

        model.selectedNLEClipID = "clip_b"
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .lengthen, frameDelta: 30, minimumFrameCount: 1))
        #expect(model.nleTimelineClips[1].timelineStartFrame == 60)
        #expect(model.nleTimelineClips[1].timelineEndFrame == 150)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 30)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 120)
        #expect(model.nleTimelineClips[2].timelineStartFrame == 150)
        #expect(model.nleTimelineClips[2].timelineEndFrame == 210)
        let afterTrailingSubB = try #require(model.subtitles.first { $0.id == subB.id })
        let afterTrailingSubC = try #require(model.subtitles.first { $0.id == subC.id })
        #expect(abs(afterTrailingSubB.start - 2.5) < 0.04)
        #expect(abs(afterTrailingSubC.start - 5.5) < 0.04)
        #expect(model.waveformSpeechRanges.count == 2)
        #expect(abs(model.waveformSpeechRanges[1].start - 5.5) < 0.04)
    }

    @Test func hidingAndRestoringClipAdvancesDrawnSubtitlePresentationRevisionAndInvalidatesDisplayRowsCache() throws {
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
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.2, end: 0.8, text: "first"),
            SubtitleSegment(index: 2, start: 3.5, end: 4.8, text: "second")
        ]
        let baseRevisionBefore = model.subtitleSourceRevision
        let presentationRevisionBefore = model.drawnTimelineSubtitlePresentationRevision(
            baseRevision: baseRevisionBefore,
            hasTimingPreview: false
        )
        #expect(presentationRevisionBefore == baseRevisionBefore)

        let cache = SubtitleTimelineDisplayRowsCache()
        let rowsBefore = cache.rows(
            subtitlesRevision: presentationRevisionBefore,
            subtitles: model.timelineSubtitlesOnDrawnTimeline,
            splitPreview: nil,
            fps: 30
        )
        // timelineSubtitles pads the trailing silence gap to the 150-frame video end.
        #expect(FrameClockSync.maxUpperFrame(for: rowsBefore, fps: 30) == 150)

        // Hide clip_0_first (90 frames): canonical subtitles array is untouched,
        // so subtitleSourceRevision stays unchanged while drawn rows compress.
        model.selectedNLEClipID = "clip_0_first"
        #expect(model.hideFocusedNLEClipFromVideoPlayer())
        #expect(model.subtitleSourceRevision == baseRevisionBefore)
        #expect(model.nleTimelineDrawnTotalFrames == 60)

        let presentationRevisionAfterHide = model.drawnTimelineSubtitlePresentationRevision(
            baseRevision: model.subtitleSourceRevision,
            hasTimingPreview: false
        )
        #expect(presentationRevisionAfterHide != presentationRevisionBefore)

        // A cache keyed on the drawn presentation revision MUST refresh instead
        // of returning the stale pre-delete rows (maxUpperFrame 144 > 60).
        let rowsAfterHide = cache.rows(
            subtitlesRevision: presentationRevisionAfterHide,
            subtitles: model.timelineSubtitlesOnDrawnTimeline,
            splitPreview: nil,
            fps: 30
        )
        let hiddenUpper = FrameClockSync.maxUpperFrame(for: rowsAfterHide, fps: 30)
        #expect(hiddenUpper <= model.timelineTotalFrames)
        #expect(hiddenUpper <= 60)

        // Timing preview must keep its own base revision untouched.
        #expect(
            model.drawnTimelineSubtitlePresentationRevision(
                baseRevision: 12345,
                hasTimingPreview: true
            ) == 12345
        )

        // Restore brings back the uncompressed revision and full rows.
        #expect(model.restoreHiddenNLEClip(id: "clip_0_first"))
        let presentationRevisionAfterRestore = model.drawnTimelineSubtitlePresentationRevision(
            baseRevision: model.subtitleSourceRevision,
            hasTimingPreview: false
        )
        #expect(presentationRevisionAfterRestore == baseRevisionBefore)
        let rowsAfterRestore = cache.rows(
            subtitlesRevision: presentationRevisionAfterRestore,
            subtitles: model.timelineSubtitlesOnDrawnTimeline,
            splitPreview: nil,
            fps: 30
        )
        #expect(FrameClockSync.maxUpperFrame(for: rowsAfterRestore, fps: 30) == 150)
    }

    @Test func compressedTimelineActiveSubtitlePreviewResolvesDrawnFrameSubtitle() throws {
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
        let hiddenSubtitle = SubtitleSegment(index: 1, start: 0.2, end: 2.0, text: "hidden")
        let visibleSubtitle = SubtitleSegment(index: 2, start: 3.0, end: 5.0, text: "visible")
        model.subtitles = [hiddenSubtitle, visibleSubtitle]

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.hideFocusedNLEClipFromVideoPlayer())
        #expect(model.nleTimelineDrawnTotalFrames == 60)

        // Drawn frame 15 maps to stored frame 105 (inside visibleSubtitle).
        model.seek(toFrame: 15, exact: true, clearsSelection: true)
        let cache = model.timelineDerivedState()
        let activeID = model.activeSubtitleID(using: cache)
        #expect(activeID == visibleSubtitle.id)
        #expect(model.activeSubtitleText(using: cache, activeSubtitleID: activeID) == "visible")
        let activeSegment = try #require(
            model.activeSubtitleSegment(using: cache, activeSubtitleID: activeID)
        )
        #expect(activeSegment.id == visibleSubtitle.id)
        #expect(abs(activeSegment.start - 0.0) < 0.001)
        #expect(abs(activeSegment.end - 2.0) < 0.001)

        // Playback sync on drawn frame 15 must also resolve to visibleSubtitle.
        model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15)
        #expect(model.lastPlaybackActiveSubtitleID == visibleSubtitle.id)
    }

    @Test func compressedTimelineCommittedPresentationPublishesDrawnSnapshotWithoutMutatingStoredSnapshot() throws {
        @MainActor
        final class RecordingConsumer: SubtitleTimelineCommittedPresentationConsumer {
            var lastPacket: SubtitleTimelineCommittedPresentationPacket?
            func applyCommittedSubtitlePresentation(
                _ packet: SubtitleTimelineCommittedPresentationPacket
            ) -> SubtitleTimelineCommittedPresentationReceipt {
                lastPacket = packet
                return SubtitleTimelineCommittedPresentationReceipt(
                    applied: true,
                    revision: packet.revision,
                    elapsedMilliseconds: 0,
                    visibleNodeCount: 0
                )
            }
            func applyLiveSubtitlePresentation(
                _ packet: SubtitleTimelineLivePresentationPacket
            ) -> SubtitleTimelineLivePresentationReceipt {
                SubtitleTimelineLivePresentationReceipt(
                    applied: true,
                    generation: packet.generation,
                    elapsedMilliseconds: 0,
                    visibleNodeCount: 0
                )
            }
        }

        let model = ContentViewModel(previewMode: false)
        let consumer = RecordingConsumer()
        model.committedSubtitlePresentationCoordinator.register(consumer)
        defer { model.committedSubtitlePresentationCoordinator.unregister(consumer) }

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
        let visibleSubtitle = SubtitleSegment(index: 1, start: 3.0, end: 5.0, text: "visible")
        model.subtitles = [
            SubtitleSegment(index: 0, start: 0.0, end: 2.0, text: "hidden"),
            visibleSubtitle
        ]
        let baseRevision = model.subtitleSourceRevision

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.hideFocusedNLEClipFromVideoPlayer())

        let hidePacket = try #require(consumer.lastPacket)
        // Stored snapshot and canonical revision remain untouched for the editor list.
        #expect(hidePacket.revision == baseRevision)
        #expect(hidePacket.snapshot.segments.contains(where: { $0.text == "hidden" }))
        let storedVisible = try #require(
            hidePacket.snapshot.segments.first(where: { $0.id == visibleSubtitle.id })
        )
        #expect(storedVisible.startFrame == 90)
        #expect(storedVisible.endFrame == 150)

        // Drawn snapshot carries compressed coordinates and drawn revision for the timeline lane.
        let drawnSnapshot = try #require(hidePacket.drawnSnapshot)
        #expect(hidePacket.drawnPresentationRevision != baseRevision)
        #expect(hidePacket.effectiveTimelineLaneSnapshot == drawnSnapshot)
        #expect(hidePacket.effectiveTimelineLaneRevision == hidePacket.drawnPresentationRevision)
        #expect(!drawnSnapshot.segments.contains(where: { $0.text == "hidden" }))
        let drawnVisible = try #require(
            drawnSnapshot.segments.first(where: { $0.id == visibleSubtitle.id })
        )
        #expect(drawnVisible.startFrame == 0)
        #expect(drawnVisible.endFrame == 60)

        // Restoring clears drawnSnapshot while keeping revision monotonic.
        #expect(model.restoreHiddenNLEClip(id: "clip_0_first"))
        let restorePacket = try #require(consumer.lastPacket)
        #expect(restorePacket.revision == baseRevision)
        #expect(restorePacket.drawnSnapshot == nil)
        #expect(restorePacket.drawnPresentationRevision == nil)
    }

    @Test func restoreHiddenNLEClipFromMultiClipMarkerRestoresEntireContiguousRunInOneUndoStep() throws {
        let model = ContentViewModel(previewMode: false)
        appendNLEMetadataClip(
            to: model,
            sourceName: "ClipA.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "ClipB.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "ClipC.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "ClipD.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        let ids = model.nleTimelineClips.map(\.id)
        try #require(ids.count == 4)

        for clipID in ids.prefix(3) {
            model.selectedNLEClipID = clipID
            #expect(model.hideFocusedNLEClipFromVideoPlayer())
        }
        #expect(model.nleTimelineHiddenMarkers.count == 1)
        #expect(model.nleTimelineHiddenMarkers[0].clipCount == 3)
        #expect(model.nleTimelineDrawnClips.count == 1)
        #expect(model.nleTimelineDrawnTotalFrames == 60)

        let firstHiddenID = try #require(model.nleTimelineHiddenMarkers[0].clipIDs.first)
        #expect(model.restoreHiddenNLEClip(id: firstHiddenID))
        #expect(model.nleTimelineHiddenMarkers.isEmpty)
        #expect(model.nleTimelineDrawnClips.count == 4)
        #expect(model.nleTimelineDrawnTotalFrames == 150)

        // Single undo restores the entire hidden run back to the 3-clip marker.
        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineHiddenMarkers.count == 1)
        #expect(model.nleTimelineHiddenMarkers[0].clipCount == 3)
        #expect(model.nleTimelineDrawnClips.count == 1)
        #expect(model.nleTimelineDrawnTotalFrames == 60)
    }

    @Test func compressedTimelineLiveTrimPreviewUsesDrawnClipFrames() throws {
        let model = ContentViewModel(previewMode: false)
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("devbug1226-live-trim-\(UUID().uuidString).mov")
        try Data("stub".utf8).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let clipA = AISSProjectMappedClip(
            id: "clip_a",
            order: 0,
            kind: .video,
            sourceURL: tempURL,
            displayName: "Source.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 90,
            timelineStart: 0,
            timelineEnd: 3,
            sourceFrameCount: 90,
            sourceDuration: 3,
            sourceStartFrame: 0,
            sourceEndFrame: 90,
            sourceMediaFrameCount: 150,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080),
            sourceInstanceID: "src_1",
            isDeleted: true
        )
        let clipB = AISSProjectMappedClip(
            id: "clip_b",
            order: 1,
            kind: .video,
            sourceURL: tempURL,
            displayName: "Source.mov",
            timelineStartFrame: 90,
            timelineEndFrame: 150,
            timelineStart: 3,
            timelineEnd: 5,
            sourceFrameCount: 60,
            sourceDuration: 2,
            sourceStartFrame: 90,
            sourceEndFrame: 150,
            sourceMediaFrameCount: 150,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080),
            sourceInstanceID: "src_1"
        )
        model.nleTimelineClips = [clipA, clipB]
        model.nleSeekOptimizedPreviewAssetByClipID["clip_b"] = AVURLAsset(url: tempURL)
        let sequence = UUID()

        model.handleNLEClipTrimLivePreviewEvent(.began(clipID: "clip_b", sequence: sequence))
        model.handleNLEClipTrimLivePreviewEvent(
            .changed(
                NLEClipTrimLivePreviewRequest(
                    sequence: sequence,
                    clipID: "clip_b",
                    edge: .leading,
                    boundaryFrame: -30
                )
            )
        )

        let presentation = try #require(model.nleClipTrimLivePreviewStore.presentation)
        #expect(presentation.changedTimelineRange == -30..<0)
        #expect(presentation.sourcePreviewFrame == 60)
        model.cancelNLEClipTrimLivePreview(reason: "test_done")
    }

    @Test func compressedTimelineLeadingLengthenDoesNotFlagTrailingSubtitlesAsOutOfBoundsError() throws {
        let model = ContentViewModel(previewMode: false)
        let url = URL(fileURLWithPath: "/tmp/extsub1226-source.mov")
        let clip0 = AISSProjectMappedClip(
            id: "clip_0",
            order: 0,
            kind: .video,
            sourceURL: url,
            displayName: "Source.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 90,
            timelineStart: 0,
            timelineEnd: 3,
            sourceFrameCount: 90,
            sourceDuration: 3,
            sourceStartFrame: 0,
            sourceEndFrame: 90,
            sourceMediaFrameCount: 150,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080),
            sourceInstanceID: "src_extsub"
        )
        let clip1 = AISSProjectMappedClip(
            id: "clip_1",
            order: 1,
            kind: .video,
            sourceURL: url,
            displayName: "Source.mov",
            timelineStartFrame: 90,
            timelineEndFrame: 150,
            timelineStart: 3,
            timelineEnd: 5,
            sourceFrameCount: 60,
            sourceDuration: 2,
            sourceStartFrame: 90,
            sourceEndFrame: 150,
            sourceMediaFrameCount: 150,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080),
            sourceInstanceID: "src_extsub"
        )
        model.nleTimelineClips = [clip0, clip1]
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        let tailSubtitle = SubtitleSegment(
            index: 1,
            start: 110.0 / 30.0,
            end: 148.0 / 30.0,
            text: "tail"
        )
        model.subtitles = [tailSubtitle]

        // Hide clip_0 (0..<90): drawn timeline shrinks to 60 frames while stored tail stays 148/150.
        model.selectedNLEClipID = "clip_0"
        #expect(model.hideFocusedNLEClipFromVideoPlayer())
        #expect(model.nleTimelineDrawnTotalFrames == 60)
        #expect(model.nleTimelineTotalFrames == 150)
        #expect(model.overlappingSubtitleIDs.isEmpty)

        // Extend clip_1 forward to source frame 0: stored timeline becomes 240, drawn becomes 150.
        // Tail subtitle shifts to stored 200..<238 (drawn 110..<148) and must NOT be flagged.
        model.selectedNLEClipID = "clip_1"
        #expect(model.adjustSelectedNLEClip(edge: .leading, direction: .lengthen, frameDelta: 90))
        #expect(model.nleTimelineTotalFrames == 240)
        #expect(model.nleTimelineDrawnTotalFrames == 150)
        #expect(model.overlappingSubtitleIDs.isEmpty)

        // Timing-splice edit on the compressed timeline must also keep tailSubtitle error-free.
        let shiftedTail = try #require(model.subtitles.first(where: { $0.id == tailSubtitle.id }))
        model.updateSubtitleTimingFrames(
            for: shiftedTail.id,
            startFrame: 202,
            endFrame: 239,
            movesPreviousSubtitles: false,
            movesFollowingSubtitles: false
        )
        #expect(model.overlappingSubtitleIDs.isEmpty)

        // Discriminating negative control: a subtitle genuinely past stored video end (240) MUST be flagged.
        let pastEndSubtitle = SubtitleSegment(
            index: 2,
            start: 245.0 / 30.0,
            end: 260.0 / 30.0,
            text: "past end"
        )
        model.subtitles = model.subtitles + [pastEndSubtitle]
        #expect(model.overlappingSubtitleIDs.contains(pastEndSubtitle.id))
        #expect(!model.overlappingSubtitleIDs.contains(tailSubtitle.id))
    }

    private func makeMarkerOnlyClipReorderFixture(
        sourcePrefix: String
    ) -> (
        model: ContentViewModel,
        sourceKeys: [String: String],
        subtitlesBefore: [SubtitleSegment],
        clipsBefore: [AISSProjectMappedClip]
    ) {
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
        let sourceKeys = [
            "clip_0_first": "\(sourcePrefix)_first",
            "clip_1_second": "\(sourcePrefix)_second"
        ]
        let subtitlesBefore = [
            SubtitleSegment(index: 1, start: 0.5, end: 0.9, text: "visible only")
        ]
        model.projectSourceSubtitleStructureEnabled = true
        model.sourceSubtitleKeyByClipIDOverride = sourceKeys
        model.subtitles = subtitlesBefore
        return (model, sourceKeys, subtitlesBefore, model.nleTimelineClips)
    }

    private func expectSimulatorBurnedExportHardwareRejection<Value>(
        _ operation: () async throws -> Value
    ) async {
        do {
            _ = try await operation()
            Issue.record("Simulator must not create burned video through software encoding.")
        } catch let error as BurnedSubtitleVideoExportRenderError {
            guard case .hardwareEncoderUnavailable(let reason) = error,
                  !reason.isEmpty else {
                Issue.record("Unexpected burned-video error: \(error)")
                return
            }
        } catch {
            Issue.record("Unexpected burned-video error: \(error)")
        }
    }

}
