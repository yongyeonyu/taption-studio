import AVFoundation
import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

extension ContentViewModelTests {
    // MARK: - Edit Part 1 (originally lines 1123-2271)
    @Test func updateSubtitleTextReplacesMatchingSegment() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[1].id

        model.updateSubtitleText(for: segmentID, to: "Updated subtitle text")

        #expect(model.subtitles[1].text == "Updated subtitle text")
        #expect(model.selectedSubtitleID == segmentID)
        #expect(model.subtitles[0].text == SubtitleSegment.examples[0].text)
        #expect(model.statusMessage == AppUIStrings.subtitleTextEditedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
        #expect(!model.unsavedSubtitleChanges.hasTimingChange(for: segmentID))
    }

    @Test func successfulSRTExportClearsUnsavedSubtitleMarkers() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Saved clean")
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))

        model.handleSRTExportCompletion(.success(URL(fileURLWithPath: "/tmp/Saved clean.srt")))

        #expect(model.unsavedSubtitleChanges.isEmpty)
    }

    @Test func selectingSubtitleOverridesActiveSubtitleWhilePaused() {
        let model = ContentViewModel(previewMode: true)
        let selectedID = model.subtitles[0].id

        model.selectSubtitle(selectedID)

        #expect(model.selectedSubtitleID == selectedID)
        #expect(model.activeSubtitleID == selectedID)
        #expect(model.activeSubtitleText == model.subtitles[0].text)
    }

    @Test func clearingSubtitleSelectionRemovesSegmentFocus() {
        let model = ContentViewModel(previewMode: true)
        let selectedID = model.subtitles[0].id

        model.selectSubtitle(selectedID)
        model.clearSubtitleSelection()

        #expect(model.selectedSubtitleID == nil)
    }

    @Test func selectingSubtitleWithPlayheadSyncMovesToSegmentStartAndKeepsSelection() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [first, second]

        model.selectSubtitleAndSyncPlayback(second.id)

        #expect(model.selectedSubtitleID == second.id)
        #expect(model.activeSubtitleID == second.id)
        #expect(model.activeSubtitleText == "Second")
        #expect(model.videoState.currentFrame == 120)
        #expect(abs(model.videoState.currentTime - 4.0) < 0.0001)
    }

    @Test func selectingSubtitleWithPreferredFrameUsesTappedTimelineFrame() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 2.0, end: 4.0, text: "Tapped")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [segment]

        model.selectSubtitleAndSyncPlayback(segment.id, preferredFrame: 75)

        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.activeSubtitleID == segment.id)
        #expect(model.videoState.currentFrame == 75)
        #expect(abs(model.videoState.currentTime - 2.5) < 0.0001)
    }

    @Test func selectingSubtitleWithPlayheadSyncIgnoresStalePlaybackCallbackUntilTargetFrameArrives() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 30,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "select-sync.mp4"
        )
        model.subtitles = [first, second]

        model.selectSubtitleAndSyncPlayback(second.id)
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 30)

        #expect(model.selectedSubtitleID == second.id)

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 135)
        #expect(model.selectedSubtitleID == second.id)

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 30)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func selectingSubtitleWithPlayheadSyncAtBoundaryDefersGapSelectionUntilOverrideDisarms() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 2.0,
            duration: 6,
            currentFrame: 60,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary-sync.mp4"
        )
        model.subtitles = [first, second]
        let expectedTrailingGapID = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 4.0) < 0.0001
        }?.id

        model.selectSubtitleAndSyncPlayback(second.id)
        #expect(model.pendingPlaybackSelectionOverride != nil)

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 120)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.pendingPlaybackSelectionOverride != nil)

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 90)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.pendingPlaybackSelectionOverride == nil)

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 120)
        #expect(model.selectedSubtitleID == expectedTrailingGapID)
    }

    @Test func timelineScrubSelectsSilentGapRow() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-scrub.mp4"
        )
        model.subtitles = [first, second]

        let expectedGapID = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 2.0) < 0.0001
        }?.id

        model.scrubTimelineNavigation(toFrame: 45, finished: false)

        #expect(model.selectedSubtitleID == expectedGapID)
    }

    @Test func playbackSyncSelectsSilentGapRow() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-play.mp4"
        )
        model.subtitles = [first, second]

        let expectedGapID = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 2.0) < 0.0001
        }?.id

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 45)

        #expect(model.selectedSubtitleID == expectedGapID)
    }

    @Test func assignNextSpeakerCyclesSpeakerAndRegistersUndo() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Speaker test", speaker: "00")
        model.subtitles = [segment]

        model.assignNextSpeaker(to: segment.id)

        #expect(model.subtitles[0].speaker == "01")
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSpeakerAssignedMessage)
        #expect(model.canUndoSubtitleEdit == true)

        model.undoSubtitleEdit()
        #expect(model.subtitles[0].speaker == "00")
    }

    @Test func assignNextSpeakerCyclesSpecificLineAndAllowsNone() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "02"]
        )
        model.subtitles = [segment]

        model.assignNextSpeaker(to: segment.id, lineIndex: 1, lineCount: 2)

        #expect(model.subtitles[0].speaker == "00")
        #expect(model.subtitles[0].speakerLineAssignments == ["00"])
        #expect(model.subtitles[0].resolvedSpeakerLineAssignments(lineCount: 2) == ["00", nil])
        #expect(model.selectedSubtitleID == segment.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSpeakerAssignedMessage)
    }

    @Test func seekingClearsManualSubtitleSelection() {
        let model = ContentViewModel(previewMode: true)
        let selectedID = model.subtitles[2].id

        model.selectSubtitle(selectedID)
        model.stepFrame(1)

        let expectedGapID = model.timelineSubtitles.last { $0.isGap }?.id
        #expect(model.selectedSubtitleID == expectedGapID)
    }

    @Test func videoFrameJumpSeeksToClampedFrameAndUpdatesStatus() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "jump.mp4"
        )

        model.jumpToFrame(90)

        #expect(model.videoState.currentFrame == 90)
        #expect(abs(model.videoState.currentTime - 3.0) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.videoFrameJumpedMessage(90))

        model.jumpToFrame(999)

        #expect(model.videoState.currentFrame == 300)
        #expect(model.statusMessage == AppUIStrings.videoFrameJumpedMessage(300))
    }

    @Test func videoFrameJumpPreviewSeeksLiveAndCancelRestoresOriginalFrame() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 2,
            duration: 10,
            currentFrame: 60,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "jump.mp4"
        )

        model.previewFrameJump(to: 75)

        #expect(model.videoState.currentFrame == 75)
        #expect(abs(model.videoState.currentTime - 2.5) < 0.0001)
        #expect(recorder.events.last?.0 == "video_frame_jump_previewed")
        #expect(recorder.events.last?.1["target_frame"] == .int(75))

        model.rollbackPreviewedFrameJump(to: 60)

        #expect(model.videoState.currentFrame == 60)
        #expect(abs(model.videoState.currentTime - 2.0) < 0.0001)
        #expect(recorder.events.last?.0 == "video_frame_jump_cancelled")
        #expect(recorder.events.last?.1["restored_frame"] == .int(60))
    }

    @Test func openingVideoInfoLogsCurrentMetadata() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 1,
            duration: 3,
            currentFrame: 30,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720),
            sourceName: "info.mp4",
            details: VideoFileExtendedMetadata(
                container: "MP4",
                codec: "H.264 / AVC",
                bitrate: 9_200_000,
                audioSummary: "1 track | AAC | 2 ch | 48.0 kHz",
                recordedDate: "2026-05-29 00:14:22 +0900",
                cameraSummary: "Apple | iPhone 17 Pro",
                locationSummary: "37.33490, -122.00902 | 12.5m",
                colorPrimaries: "BT.709",
                transferFunction: "BT.709",
                yCbCrMatrix: "BT.709 | Video range",
                chromaSubsampling: "4:2:0",
                pixelFormat: "420V",
                hdrSummary: "SDR"
            )
        )

        model.openVideoInfo()

        #expect(recorder.events.last?.0 == "video_info_opened")
        #expect(recorder.events.last?.1["filename"] == .string("info.mp4"))
        #expect(recorder.events.last?.1["duration"] == .double(3.0))
        #expect(recorder.events.last?.1["fps"] == .double(30.0))
        #expect(recorder.events.last?.1["total_frames"] == .int(90))
        #expect(recorder.events.last?.1["resolution"] == .string("1280x720 | 30fps"))
        #expect(recorder.events.last?.1["recorded"] == .string("2026-05-29 00:14:22 +0900"))
        #expect(recorder.events.last?.1["camera"] == .string("Apple | iPhone 17 Pro"))
        #expect(recorder.events.last?.1["location"] == .string("37.33490, -122.00902 | 12.5m"))
        #expect(recorder.events.last?.1["container"] == .string("MP4"))
        #expect(recorder.events.last?.1["codec"] == .string("H.264 / AVC"))
        #expect(recorder.events.last?.1["bitrate_bps"] == .int(9_200_000))
        #expect(recorder.events.last?.1["audio"] == .string("1 track | AAC | 2 ch | 48.0 kHz"))
        #expect(recorder.events.last?.1["pixel_format"] == .string("420V"))
        #expect(recorder.events.last?.1["chroma"] == .string("4:2:0"))
        #expect(recorder.events.last?.1["color_primaries"] == .string("BT.709"))
        #expect(recorder.events.last?.1["transfer"] == .string("BT.709"))
        #expect(recorder.events.last?.1["ycbcr_matrix"] == .string("BT.709 | Video range"))
        #expect(recorder.events.last?.1["hdr"] == .string("SDR"))
        #expect(recorder.events.last?.1["status"] == .string("ok"))
    }

    @Test func playbackFrameDrivesActiveSubtitleAndSkipsSilenceGaps() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.scrubWaveform(toFrame: 15, finished: false)
        #expect(model.activeSubtitleID == first.id)
        #expect(model.activeSubtitleText == "First")

        model.scrubWaveform(toFrame: 45, finished: false)
        #expect(model.activeSubtitleID == nil)
        #expect(model.activeSubtitleText == "")

        model.scrubWaveform(toFrame: 75, finished: false)
        #expect(model.activeSubtitleID == second.id)
        #expect(model.activeSubtitleText == "Second")
    }

    @Test func globalCanvasTimelineNavigationKeepsSubtitleEditorFocusSynced() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.scrubTimelineNavigation(toFrame: 135, finished: false)

        #expect(model.videoState.currentFrame == 135)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.activeSubtitleID == second.id)

        let expectedGapID = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 4.0) < 0.0001
        }?.id

        model.scrubTimelineNavigation(toFrame: 45, finished: true)

        #expect(model.videoState.currentFrame == 45)
        #expect(model.selectedSubtitleID == expectedGapID)
    }

    @Test func trackpadViewportFocusMovesEditorSelectionAndSyncsPlayheadToSegmentStart() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.focusTimelineNavigation(atFrame: 135)

        #expect(model.videoState.currentFrame == 120)
        #expect(model.selectedSubtitleID == second.id)
    }

    @Test func trackpadViewportFocusOnlyUpdatesSelectionAndKeepsPlayhead() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        model.focusTimelineNavigationWithSelectionOnly(atFrame: 135)

        #expect(model.videoState.currentFrame == 0)
        #expect(model.selectedSubtitleID == second.id)
    }

    @Test func trackpadViewportFocusDoesNotReseekWhenPlayheadAlreadyMatchesFocusedSegmentStart() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 4,
            duration: 8,
            currentFrame: 120,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = second.id

        model.focusTimelineNavigation(atFrame: 145)

        #expect(model.videoState.currentFrame == 120)
        #expect(model.selectedSubtitleID == second.id)
    }

    @Test func scrubTimelineNavigationCanSkipSubtitleSelectionAtFileEdges() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 4, end: 5, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]

        let leadingGapID = model.timelineSubtitles.first { $0.isGap }?.id
        let trailingGapID = model.timelineSubtitles.last { $0.isGap }?.id

        model.scrubTimelineNavigation(toFrame: 0, finished: true, avoidEdgeSubtitleSelection: true)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.selectedSubtitleID == leadingGapID)

        model.scrubTimelineNavigation(toFrame: 45, finished: true, avoidEdgeSubtitleSelection: true)
        #expect(model.videoState.currentFrame == 45)
        #expect(model.selectedSubtitleID == first.id)

        model.scrubTimelineNavigation(toFrame: 239, finished: true, avoidEdgeSubtitleSelection: true)
        #expect(model.videoState.currentFrame == 239)
        #expect(model.selectedSubtitleID == trailingGapID)
    }

    @Test func playbackSyncMovesSelectionWithActiveSubtitleWhilePlaying() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]
        model.selectSubtitle(first.id)

        #expect(model.activeSubtitleID == first.id)

        model.isPlaying = true
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75)

        #expect(model.activeSubtitleID == second.id)
        #expect(model.selectedSubtitleID == second.id)
    }

    @Test func togglePlaybackIgnoresRequestedSelectionPreservation() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/edit-playback-focus.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "edit-playback-focus",
            displayName: "Edit Playback Focus.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "Edit Playback Focus.mov"
        )
        model.subtitles = [first]
        model.selectedSubtitleID = first.id
        model.preservesSelectedSubtitleDuringPlaybackSync = true
        model.preservesSelectedSubtitleAfterPlaybackStopsUntil = .greatestFiniteMagnitude

        model.togglePlayback(preservingSubtitleSelection: true)

        #expect(model.player != nil)
        #expect(model.isPlaying == true)
        #expect(!model.preservesSelectedSubtitleDuringPlaybackSync)
        #expect(model.preservesSelectedSubtitleAfterPlaybackStopsUntil == 0)
        #expect(model.selectedSubtitleID == nil)
    }

    @Test func playbackSyncUsesSharedSelectionWhenPreservationIsCleared() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        model.isPlaying = true
        model.preservesSelectedSubtitleDuringPlaybackSync = true

        model.clearPlaybackSelectionPreservation()
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75)

        #expect(!model.preservesSelectedSubtitleDuringPlaybackSync)
        #expect(model.preservesSelectedSubtitleAfterPlaybackStopsUntil == 0)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.activeSubtitleID == second.id)
    }

    @Test func timelineScrubSelectionFollowsPlayheadWhenPreservationIsDisabled() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "scrub.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id

        model.scrubTimelineNavigation(
            toFrame: 75,
            finished: false
        )

        #expect(model.videoState.currentFrame == 75)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.lastPlaybackActiveSubtitleID == second.id)
    }

    @Test func timelineScrubPreservesSubtitleSelectionWhenRequested() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "scrub.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id

        model.scrubTimelineNavigation(
            toFrame: 75,
            finished: false,
            preservesSubtitleSelection: true
        )

        #expect(model.videoState.currentFrame == 75)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.lastPlaybackActiveSubtitleID == second.id)
    }

    @Test func waveformScrubPreservesSubtitleSelectionWhenRequested() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "scrub.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id

        model.scrubWaveform(
            toFrame: 75,
            finished: false,
            preservesSubtitleSelection: true
        )

        #expect(model.videoState.currentFrame == 75)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.lastPlaybackActiveSubtitleID == second.id)
    }

    @Test func repeatedTimelineScrubSelectionFollowsPlayheadAcrossSegments() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "scrub.mp4"
        )
        model.subtitles = [first, second, third]
        model.selectedSubtitleID = first.id

        model.scrubTimelineNavigation(
            toFrame: 75,
            finished: false
        )
        model.scrubTimelineNavigation(
            toFrame: 135,
            finished: false
        )
        model.scrubTimelineNavigation(
            toFrame: 145,
            finished: true
        )

        #expect(model.videoState.currentFrame == 145)
        #expect(model.selectedSubtitleID == third.id)
        #expect(model.lastPlaybackActiveSubtitleID == third.id)
    }

    @Test func endingEditSessionClearsPlaybackSelectionPreservationWithoutDroppingSelection() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        model.subtitles = [first]
        model.selectedSubtitleID = first.id
        model.preservesSelectedSubtitleDuringPlaybackSync = true
        model.preservesSelectedSubtitleAfterPlaybackStopsUntil = .greatestFiniteMagnitude

        model.clearPlaybackSelectionPreservation()

        #expect(model.selectedSubtitleID == first.id)
        #expect(!model.preservesSelectedSubtitleDuringPlaybackSync)
        #expect(model.preservesSelectedSubtitleAfterPlaybackStopsUntil == 0)
    }

    @Test func keyboardFreeEditingLoopCoversTouchFirstActions() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 12,
            currentFrame: 0,
            totalFrames: 360,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let first = SubtitleSegment(index: 1, start: 0, end: 2, text: "First", speaker: "00")
        let second = SubtitleSegment(index: 2, start: 3, end: 5, text: "Second", speaker: "01")
        let third = SubtitleSegment(index: 3, start: 7, end: 9, text: "Third", speaker: "02")
        model.subtitles = [first, second, third]

        model.selectSubtitle(first.id)
        #expect(model.activeSubtitleID == first.id)

        model.assignNextSpeaker(to: first.id)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.speaker == "01")

        model.scrubWaveform(toFrame: 45, finished: true)
        #expect(model.videoState.currentFrame == 45)
        #expect(model.selectedSubtitleID == first.id)

        model.beginSubtitleSegmentMove(segmentID: second.id)
        model.updateSubtitleSegmentMove(segmentID: second.id, targetStartFrame: 120)
        model.finishSubtitleSegmentMove(segmentID: second.id, targetStartFrame: 120)
        let movedSecond = model.subtitles.first(where: { $0.id == second.id })
        #expect(movedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).lowerBound } == 120)
        #expect(movedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 180)

        model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 75)
        let adjustedFirst = model.subtitles.first(where: { $0.id == first.id })
        #expect(adjustedFirst.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 75)

        let subtitleCountBeforeGapAdd = model.subtitles.count
        let gap = model.timelineSubtitles.first { gapCandidate in
            guard gapCandidate.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: gapCandidate, fps: 30)
            return range.lowerBound == 75 && range.upperBound == 120
        }
        #expect(gap != nil)
        if let gap {
            model.addSubtitleFromSilenceSegment(gap)
        }

        #expect(model.subtitles.count == subtitleCountBeforeGapAdd + 1)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func updateSubtitleTimingReplacesMatchingSegmentAndClampsEnd() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleTiming(for: segmentID, startText: "01:02", endText: "01:01")

        #expect(model.subtitles[0].start == 62)
        #expect(model.subtitles[0].end == 62.1)
        #expect(model.selectedSubtitleID == segmentID)
        #expect(model.statusMessage == AppUIStrings.subtitleTimingEditedMessage)
        #expect(model.unsavedSubtitleChanges.hasTimingChange(for: segmentID))
        #expect(!model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
    }

    @Test func updateSubtitleTextOnGapConvertsItIntoManualSubtitleOnlyWhenTextIsNonBlank() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]

        guard let gap = model.timelineSubtitles.first(where: { $0.isGap }) else {
            Issue.record("Expected a generated silence gap between subtitles.")
            return
        }

        model.updateSubtitleText(for: gap.id, to: "   ")
        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.contains(where: { $0.id == gap.id }) == false)

        model.updateSubtitleText(for: gap.id, to: "Inserted from gap")

        let inserted = model.subtitles.first(where: { $0.id == gap.id })
        #expect(inserted?.isGap == false)
        #expect(inserted?.text == "Inserted from gap")
        #expect(inserted?.source == SubtitleSegment.manualAddRowSource)
        #expect(model.selectedSubtitleID == gap.id)
    }

    @Test func updateSubtitleTimingRejectsInvalidInput() {
        let model = ContentViewModel(previewMode: true)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleTiming(for: segmentID, startText: "bad", endText: "01:01")

        #expect(model.subtitles[0].start == SubtitleSegment.examples[0].start)
        #expect(model.statusMessage == AppUIStrings.subtitleTimingUpdateFailedMessage)
    }

    @Test func addSubtitleRowAppendsNewEditableSegment() {
        let model = ContentViewModel(previewMode: true)
        let previousLast = model.subtitles.last

        model.addSubtitleRow()

        #expect(model.subtitles.count == SubtitleSegment.examples.count + 1)
        #expect(model.subtitles.last?.index == SubtitleSegment.examples.count + 1)
        #expect(model.subtitles.last?.start == (previousLast?.end ?? 0) + 0.1)
        #expect(model.subtitles.last?.end == (previousLast?.end ?? 0) + 1.1)
        #expect(model.subtitles.last?.text == AppUIStrings.newSubtitleText)
        #expect(model.subtitles.last?.source == SubtitleSegment.manualAddRowSource)
        #expect(model.selectedSubtitleID == model.subtitles.last?.id)
        #expect(model.statusMessage == AppUIStrings.subtitleRowAddedMessage)
        #expect(model.subtitles.dropLast() == SubtitleSegment.examples)
    }

    @Test func splitSilenceSegmentUsesRequestedSliceFrameImmediately() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-split.mp4"
        )
        model.subtitles = [first, second]

        let gap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        #expect(gap != nil)

        if let gap {
            model.splitSilenceSegment(gap, splitFrame: 45)
        }

        let splitGaps = model.timelineSubtitles.filter(\.isGap).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(splitGaps.contains(30...45))
        #expect(splitGaps.contains(45...90))
        #expect(model.statusMessage == AppUIStrings.silenceSegmentSplitMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func addSubtitleFromSyntheticSilencePieceInsertsRequestedRange() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-add-popup.mp4"
        )
        model.subtitles = [first, second]

        guard let gap = model.timelineSubtitles.first(where: {
            $0.isGap && abs($0.start - 1.0) < 0.0001 && abs($0.end - 3.0) < 0.0001
        }) else {
            Issue.record("Expected a generated silence gap between the two subtitles.")
            return
        }

        let draft = SilencePlayheadAddDraftState(
            silenceSegment: gap,
            playheadFrame: 45,
            fps: 30
        )
        guard let previousPiece = draft.subtitleSegment(direction: .previous) else {
            Issue.record("Expected previous silence piece to resolve from the draft.")
            return
        }

        model.addSubtitleFromSilenceSegment(previousPiece)

        let inserted = model.subtitles.first {
            !$0.isGap && FrameClockSync.segmentFrameRange(for: $0, fps: 30) == 30...45
        }
        #expect(inserted?.isGap == false)
        #expect(model.selectedSubtitleID == inserted?.id)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentAddedMessage)
        #expect(model.subtitles.count == 3)
        #expect(model.timelineSubtitles.contains {
            $0.isGap && FrameClockSync.segmentFrameRange(for: $0, fps: 30) == 45...90
        })
    }

    @Test func deleteSubtitleRowOnGeneratedSilenceSegmentAbsorbsGapIntoNeighborSubtitles() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-delete.mp4"
        )
        model.subtitles = [first, second]

        let gap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        #expect(gap != nil)

        if let gap {
            model.selectSubtitle(gap.id)
            model.deleteSubtitleRow(for: gap.id)
        }

        let updatedFirst = model.subtitles.first(where: { $0.id == first.id })
        let updatedSecond = model.subtitles.first(where: { $0.id == second.id })
        #expect(updatedFirst.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 60)
        #expect(updatedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).lowerBound } == 60)
        #expect(model.timelineSubtitles.filter(\.isGap).isEmpty)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteSilenceSegmentKeepsAdjacentGapMergeBehaviorAfterSplit() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "gap-delete-merged.mp4"
        )
        model.subtitles = [first, second]

        let initialGap = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001 && abs(segment.end - 3.0) < 0.0001
        }
        #expect(initialGap != nil)

        if let initialGap {
            model.splitSilenceSegment(initialGap, splitFrame: 45)
        }

        let leftSplitGap = model.subtitles.first { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: 30)
            return range.lowerBound == 30 && range.upperBound == 45
        }
        #expect(leftSplitGap != nil)

        if let leftSplitGap {
            model.deleteSilenceSegment(leftSplitGap)
        }

        let gapRanges = model.timelineSubtitles.filter(\.isGap).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: 30)
        }
        #expect(gapRanges == [30...90])
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteLeadingSilenceSegmentExtendsFollowingSubtitleToTimelineStart() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "leading-gap-delete.mp4"
        )
        model.subtitles = [segment]

        let leadingGap = model.timelineSubtitles.first { candidate in
            candidate.isGap && abs(candidate.start - 0.0) < 0.0001 && abs(candidate.end - 1.0) < 0.0001
        }
        #expect(leadingGap != nil)

        if let leadingGap {
            model.deleteSilenceSegment(leadingGap)
        }

        let updated = model.subtitles.first(where: { $0.id == segment.id })
        #expect(updated?.start == 0.0)
        #expect(updated?.end == 2.0)
        #expect(model.timelineSubtitles.first?.isGap == false)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteTrailingSilenceSegmentExtendsPreviousSubtitleToTimelineEnd() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "trailing-gap-delete.mp4"
        )
        model.subtitles = [segment]

        let trailingGap = model.timelineSubtitles.first { candidate in
            candidate.isGap && abs(candidate.start - 2.0) < 0.0001 && abs(candidate.end - 4.0) < 0.0001
        }
        #expect(trailingGap != nil)

        if let trailingGap {
            model.deleteSilenceSegment(trailingGap)
        }

        let updated = model.subtitles.first(where: { $0.id == segment.id })
        #expect(updated?.start == 1.0)
        #expect(updated?.end == 4.0)
        #expect(model.timelineSubtitles.last?.isGap == false)
        #expect(model.statusMessage == AppUIStrings.silenceSegmentDeletedMessage)
        #expect(model.canUndoSubtitleEdit)
    }

    @Test func deleteSubtitleRowRemovesMatchingSegmentAndRenumbersRemainingRows() {
        let model = ContentViewModel(previewMode: true)
        let deletedSegment = model.subtitles[1]
        let trailingSegmentID = model.subtitles[2].id

        model.deleteSubtitleRow(for: deletedSegment.id)

        #expect(model.subtitles.count == SubtitleSegment.examples.count - 1)
        #expect(model.subtitles.map(\.index) == Array(1...model.subtitles.count))
        #expect(model.subtitles.first?.id == SubtitleSegment.examples[0].id)
        #expect(model.subtitles[1].id == trailingSegmentID)
        #expect(model.statusMessage == AppUIStrings.subtitleRowDeletedMessage)
    }

    @Test func deleteSubtitleRowClearsSelectionWhenSelectedRowIsDeleted() {
        let model = ContentViewModel(previewMode: true)
        let deletedSegment = model.subtitles[1]

        model.selectSubtitle(deletedSegment.id)
        model.deleteSubtitleRow(for: deletedSegment.id)

        #expect(model.selectedSubtitleID == nil)
    }

    @Test func mergeSubtitleSegmentsCombinesTextTimingAndUndoState() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Hello")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "there\nworld")
        model.subtitles = [left, right]

        model.mergeSubtitleSegments(leftSegmentID: left.id, rightSegmentID: right.id)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == left.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Hello there world")
        #expect(model.selectedSubtitleID == left.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func mergeSubtitleProposalKeepsDraggedCurrentWhileCombiningPreviousAndCurrentInTimelineOrder() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous", speaker: "S1")
        let current = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Current", speaker: "S2")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Previous Current")
        #expect(model.subtitles[0].speaker == "S2")
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.last?.0 == "subtitle_segments_merged")
        #expect(recorder.events.last?.1["merged_segment_id"] == .string(current.id.uuidString))
        #expect(recorder.events.last?.1["target"] == .string("previous"))
        #expect(recorder.events.last?.1["dragged_segment_id"] == .string(current.id.uuidString))
        #expect(recorder.events.last?.1["covered_segment_id"] == .string(previous.id.uuidString))
        #expect(recorder.events.last?.1["proposed_start_frame"] == .int(0))
        #expect(recorder.events.last?.1["proposed_end_frame"] == .int(60))
        #expect(recorder.events.last?.1["presentation"] == .string("boundary"))
    }

    @Test func mergeSubtitleProposalKeepsDraggedCurrentWhileCombiningCurrentAndNextInTimelineOrder() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current", speaker: "S1")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next", speaker: "S2")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Current Next")
        #expect(model.subtitles[0].speaker == "S1")
        #expect(model.selectedSubtitleID == current.id)
    }

    @Test func deleteCoveredSubtitleSegmentKeepsDraggedSegmentAndExpandsTiming() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Current")
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentOverwriteAppliedMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func deleteCoveredSubtitleSegmentLogsLongPressPresentation() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 60,
            presentation: .segmentLongPress
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(recorder.events.last?.0 == "subtitle_segment_overwrite_applied")
        #expect(recorder.events.last?.1["target"] == .string("next"))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPress"))
    }

    @Test func mergeSubtitleProposalUsesPreviewRowsForMultiCoveredGrowthAndKeepsOuterTrim() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Current", speaker: "S3")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current]
        let previewRows = [
            SubtitleSegment(
                id: current.id,
                index: 1,
                start: 0.0,
                end: 4.0,
                text: current.text,
                speaker: current.speaker
            )
        ]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: previewRows
        )

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 4.0)
        #expect(model.subtitles[0].text == "First Second Current")
        #expect(model.subtitles[0].speaker == "S3")
    }

    @Test func mergeSubtitleProposalMultiLineKeepsOneLinePerMergedSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Subtitle 1")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Subtitle\n2")
        let current = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Subtitle 3")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: [
                SubtitleSegment(id: current.id, index: 1, start: 0.0, end: 4.0, text: current.text)
            ]
        )

        model.mergeSubtitleSegments(proposal, mergeStyle: .multiLine)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(model.subtitles[0].text == "Subtitle 1\nSubtitle 2\nSubtitle 3")
    }

    @Test func mergeSubtitleProposalForBlankManualAddRowStillMergesButOverwriteDoesNothing() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let blankAddRow = SubtitleSegment(
            index: 2,
            start: 1.5,
            end: 2.0,
            text: "",
            source: SubtitleSegment.manualAddRowSource
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, blankAddRow]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: previous.id,
            rightSegmentID: blankAddRow.id,
            keepSegmentID: blankAddRow.id,
            coveredSegmentIDs: [previous.id],
            draggedSegmentID: blankAddRow.id,
            isMergeOnly: true,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 60
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles[0].id == previous.id)
        #expect(model.subtitles[1].id == blankAddRow.id)

        model.mergeSubtitleSegments(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == blankAddRow.id)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 2.0)
        #expect(model.subtitles[0].text == "Previous")
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
    }

    @Test func overwriteSubtitleProposalUsesPreviewRowsForCoveredGrowth() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let outer = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Outer")
        let current = SubtitleSegment(index: 4, start: 4.0, end: 5.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, outer, current]
        let previewRows = [
            SubtitleSegment(id: first.id, index: 1, start: 0.0, end: 1.5, text: "First"),
            SubtitleSegment(id: current.id, index: 2, start: 1.5, end: 5.0, text: "Current")
        ]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: second.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [second.id, outer.id],
            selectedSegmentIDs: [second.id, outer.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 45,
            proposedEndFrame: 150,
            previewSubtitles: previewRows
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.map(\.text) == ["First", "Current"])
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 1.5)
        #expect(model.subtitles[1].start == 1.5)
        #expect(model.subtitles[1].end == 5.0)
    }

    @Test func overwriteSubtitleProposalUsesFallbackForMultiCoveredGrowth() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let outer = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Outer")
        let current = SubtitleSegment(index: 4, start: 4.0, end: 5.0, text: "Current")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, outer, current]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: second.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [second.id, outer.id],
            selectedSegmentIDs: [second.id, outer.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 30,
            proposedEndFrame: 150,
            previewSubtitles: []
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.map(\.text) == ["First", "Current"])
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 1.0)
        #expect(model.subtitles[1].start == 1.0)
        #expect(model.subtitles[1].end == 5.0)
    }

    @Test func overwriteSubtitleSelectionCanExpandAcrossOnlyVirtualGapWithoutOverlap() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let gap = model.timelineSubtitles.first { $0.isGap && abs($0.start - 1.0) < 0.0001 && abs($0.end - 2.0) < 0.0001 }
        guard let gap else {
            Issue.record("Expected a virtual gap between current and next subtitle.")
            return
        }

        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, gap.id],
            targetSegmentID: gap.id,
            direction: .next,
            startFrame: 0,
            endFrame: 60
        )

        model.overwriteSubtitleSelection(selection)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
    }

    @Test func overwriteSubtitleProposalDropsVirtualGapPreviewRowsAndCoveredSubtitles() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [current, next]
        let virtualGap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: current.id,
            rightSegmentID: next.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [virtualGap.id, next.id],
            selectedSegmentIDs: [current.id, virtualGap.id, next.id],
            draggedSegmentID: current.id,
            target: .next,
            proposedStartFrame: 0,
            proposedEndFrame: 90,
            previewSubtitles: [
                SubtitleSegment(id: current.id, index: 1, start: 0.0, end: 3.0, text: "Current"),
                virtualGap,
                next
            ]
        )

        model.deleteCoveredSubtitleSegment(proposal)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == current.id)
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 3.0) < 0.0001)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles, fps: 30).isEmpty)
    }

    @Test func deleteSubtitleMergeProposalRemovesOnlyDeleteTargetSegment() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let trailing = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Trailing")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, current, trailing]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id],
            selectedSegmentIDs: [first.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 30,
            proposedEndFrame: 120,
            previewSubtitles: []
        )

        model.selectSubtitle(current.id)
        model.deleteSubtitleMergeProposal(proposal)

        #expect(model.subtitles.map(\.text) == ["Current", "Trailing"])
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
    }

    @Test func deleteSubtitleMergeProposalWithMultipleCoveredSegmentsDeletesAllCoveredSegments() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let current = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Current")
        let trailing = SubtitleSegment(index: 4, start: 3.0, end: 4.0, text: "Trailing")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, current, trailing]
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: first.id,
            rightSegmentID: current.id,
            keepSegmentID: current.id,
            coveredSegmentIDs: [first.id, second.id],
            selectedSegmentIDs: [first.id, second.id, current.id],
            draggedSegmentID: current.id,
            target: .previous,
            proposedStartFrame: 0,
            proposedEndFrame: 120,
            previewSubtitles: []
        )

        model.selectSubtitle(current.id)
        model.deleteSubtitleMergeProposal(proposal)

        #expect(model.subtitles.map(\.text) == ["Current", "Trailing"])
        #expect(model.selectedSubtitleID == current.id)
    }

    @Test func mergeSubtitleSelectionCombinesSelectedRowsIntoAnchorSegment() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 0,
            endFrame: 90
        )

        model.mergeSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].index == 1)
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 3.0)
        #expect(model.subtitles[0].text == "First Second Third")
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentsMergedMessage)
        #expect(recorder.events.last?.0 == "subtitle_segments_merged")
        #expect(recorder.events.last?.1["anchor_segment_id"] == .string(second.id.uuidString))
        #expect(recorder.events.last?.1["selection_count"] == .int(3))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPressSelection"))
    }

    @Test func mergeSubtitleSelectionMultiLineKeepsOneLinePerSelectedSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Subtitle 1")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Subtitle\n2")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Subtitle 3")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 0,
            endFrame: 90
        )

        model.mergeSubtitleSelection(selection, mergeStyle: .multiLine)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].text == "Subtitle 1\nSubtitle 2\nSubtitle 3")
    }

    @Test func overwriteSubtitleSelectionKeepsAnchorTextAndDeletesTheRest() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [first, second, third]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [first.id, second.id, third.id],
            targetSegmentID: first.id,
            direction: .previous,
            startFrame: 0,
            endFrame: 90
        )

        model.overwriteSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == second.id)
        #expect(model.subtitles[0].text == "Second")
        #expect(model.subtitles[0].start == 0.0)
        #expect(model.subtitles[0].end == 3.0)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentOverwriteAppliedMessage)
        #expect(recorder.events.last?.0 == "subtitle_segment_overwrite_applied")
        #expect(recorder.events.last?.1["deleted_segment_count"] == .int(2))
        #expect(recorder.events.last?.1["selection_count"] == .int(3))
        #expect(recorder.events.last?.1["presentation"] == .string("segmentLongPressSelection"))
    }

    @Test func deleteSubtitleSelectionRemovesSelectedRowsAndLogsDeletion() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.subtitles = [first, second, third]
        model.selectedSubtitleID = second.id
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: second.id,
            selectedSegmentIDs: [second.id, third.id],
            targetSegmentID: third.id,
            direction: .next,
            startFrame: 30,
            endFrame: 90
        )

        model.deleteSubtitleSelection(selection)

        #expect(model.subtitles.count == 1)
        #expect(model.subtitles[0].id == first.id)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
        #expect(recorder.events.last?.0 == "subtitle_selection_deleted")
        #expect(recorder.events.last?.1["selection_count"] == .int(2))
    }

    @Test func deleteSubtitleSelectionAlsoRemovesAnchorOnlySelectionWithoutException() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: first.id,
            selectedSegmentIDs: [first.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 0,
            endFrame: 30
        )

        model.deleteSubtitleSelection(selection)

        #expect(model.subtitles.map(\.id) == [second.id])
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage == AppUIStrings.subtitleSelectionDeletedMessage)
    }

    @Test func undoSubtitleEditRestoresPreviousSubtitleState() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)
        let originalSubtitles = model.subtitles
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Undo target")
        let didUndo = model.undoSubtitleEdit()

        #expect(didUndo == true)
        #expect(model.subtitles == originalSubtitles)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == true)
        #expect(model.statusMessage == AppUIStrings.subtitleUndoAppliedMessage)
        #expect(model.unsavedSubtitleChanges.isEmpty)
        #expect(hapticProvider.mediumFeedbackCount == 1)
    }

    @Test func undoSubtitleEditPublishesFocusTargetForChangedSegment() {
        let model = ContentViewModel(previewMode: true)
        let changedSegment = model.subtitles[0]
        model.selectedSubtitleID = model.subtitles.last?.id

        model.updateSubtitleText(for: changedSegment.id, to: "Undo target")
        model.undoSubtitleEdit()

        let expectedRange = FrameClockSync.segmentFrameRange(for: changedSegment, fps: model.videoState.normalizedFPS)
        #expect(model.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget?.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget.map { expectedRange.contains($0.frame) } == true)
    }

    @Test func redoSubtitleEditRestoresUndoneSubtitleState() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)
        let segmentID = model.subtitles[0].id

        model.updateSubtitleText(for: segmentID, to: "Redo target")
        model.undoSubtitleEdit()
        let didRedo = model.redoSubtitleEdit()

        #expect(didRedo == true)
        #expect(model.subtitles[0].text == "Redo target")
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleRedoAppliedMessage)
        #expect(model.unsavedSubtitleChanges.hasTextChange(for: segmentID))
        #expect(hapticProvider.mediumFeedbackCount == 2)
    }

    @Test func redoSubtitleEditPublishesFocusTargetForChangedSegment() {
        let model = ContentViewModel(previewMode: true)
        let changedSegment = model.subtitles[0]
        model.selectedSubtitleID = model.subtitles.last?.id

        model.updateSubtitleText(for: changedSegment.id, to: "Redo target")
        model.undoSubtitleEdit()
        model.redoSubtitleEdit()

        let expectedRange = FrameClockSync.segmentFrameRange(for: model.subtitles[0], fps: model.videoState.normalizedFPS)
        #expect(model.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget?.selectedSubtitleID == changedSegment.id)
        #expect(model.subtitleEditHistoryFocusTarget.map { expectedRange.contains($0.frame) } == true)
    }

    @Test func undoSubtitleEditRestoresAddedAndDeletedRowsInOrder() {
        let model = ContentViewModel(previewMode: true)
        let originalSubtitles = model.subtitles
        let deletedID = model.subtitles[1].id

        model.addSubtitleRow()
        model.deleteSubtitleRow(for: deletedID)
        model.undoSubtitleEdit()
        #expect(model.subtitles.count == originalSubtitles.count + 1)
        #expect(model.subtitles.map(\.index) == Array(1...model.subtitles.count))

        model.undoSubtitleEdit()
        #expect(model.subtitles == originalSubtitles)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == true)
    }

    @Test func undoSubtitleEditReportsEmptyHistory() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)

        let didUndo = model.undoSubtitleEdit()

        #expect(didUndo == false)
        #expect(model.subtitles == SubtitleSegment.examples)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleUndoUnavailableMessage)
        #expect(hapticProvider.mediumFeedbackCount == 0)
    }

    @Test func redoSubtitleEditReportsEmptyHistory() {
        let hapticProvider = MockHapticFeedbackProvider()
        let model = ContentViewModel(previewMode: true, subtitleEditHapticProvider: hapticProvider)

        let didRedo = model.redoSubtitleEdit()

        #expect(didRedo == false)
        #expect(model.subtitles == SubtitleSegment.examples)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.subtitleRedoUnavailableMessage)
        #expect(hapticProvider.mediumFeedbackCount == 0)
    }

    // MARK: - Edit Part 2 (originally lines 3544-3780)
    @Test func timelineInteractionPausesPlayback() {
        let model = ContentViewModel(previewMode: true)
        model.isPlaying = true

        model.pausePlaybackForTimelineInteraction()

        #expect(model.isPlaying == false)
    }

    @Test func backgroundEnergySavingPausesPlaybackState() {
        var events: [String] = []
        let model = ContentViewModel(previewMode: true, automationLogger: { event, _ in
            events.append(event)
        })
        model.isPlaying = true

        model.prepareForBackgroundEnergySaving()

        #expect(model.isPlaying == false)
        #expect(events.contains("video_playback_paused_for_energy_saving"))
    }

    @Test func selectedSubtitleLoopPlaybackTogglesFromTrackpadSpecialButton() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/loop-source.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "loop-video",
            displayName: "Loop Source.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.4, text: "Loop me")
        ]
        let segmentID = model.subtitles[0].id
        model.selectSubtitle(segmentID)

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopStartedMessage)

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(!model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopStoppedMessage)
    }

    @Test func selectedSubtitleLoopPlaybackRequiresSelectedSubtitleSegment() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/loop-source-empty.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "loop-video-empty",
            displayName: "Loop Source Empty.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.subtitles = []
        model.selectedSubtitleID = nil

        model.toggleSelectedSubtitleLoopPlayback()

        #expect(!model.isSelectedSubtitleLoopPlaybackActive)
        #expect(model.statusMessage == AppUIStrings.timelineTrackpadSegmentLoopUnavailableMessage)
    }

    @Test func waveformScrubMovesPlayheadByFrameAndPausesPlayback() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.isPlaying = true

        model.scrubWaveform(toFrame: 90, finished: true)

        #expect(model.videoState.currentFrame == 90)
        #expect(abs(model.videoState.currentTime - 3.0) < 0.0001)
        #expect(model.isPlaying == false)
    }

    @Test func togglePlaybackClearsStaleScrubPreviewSoObservedPlaybackTimeCanAdvancePlayhead() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/playback-preview.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "playback-preview",
            displayName: "Playback Preview.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "Playback Preview.mov"
        )
        model.activeTimelineScrubPreviewFrame = 90

        model.togglePlayback()
        model.syncPlaybackState(currentTime: 2)

        #expect(model.player != nil)
        #expect(model.isPlaying == true)
        #expect(model.activeTimelineScrubPreviewFrame == nil)
        #expect(model.videoState.currentFrame == 60)
        #expect(abs(model.videoState.currentTime - 2.0) < 0.0001)
    }

    @Test func editorSubtitlesShowSilenceRowsBetweenSubtitleRows() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "One"),
            SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "Two")
        ]

        let rows = model.editorSubtitles

        #expect(rows.count == 4)
        #expect(rows[0].isGap)
        #expect(rows[2].isGap)
        #expect(rows[2].start == 2.0)
        #expect(rows[2].end == 4.0)
        #expect(rows.filter { !$0.isGap }.map(\.index) == [1, 2])
    }

    @Test func editorSubtitlesAppendTrailingSilenceWhenVideoIsLongerThanLastSubtitle() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 3.0, text: "Only")
        ]

        let rows = model.editorSubtitles

        #expect(model.timelineTotalFrames == 300)
        #expect(model.timelineDurationFrameTime == 10.0)
        #expect(rows.count == 2)
        #expect(rows.last?.isGap == true)
        #expect(rows.last?.start == 3.0)
        #expect(rows.last?.end == 10.0)
    }

    @Test func timelineDurationExtendsWhenSubtitleRunsLongerThanVideo() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        let longSubtitle = SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        model.subtitles = [longSubtitle]

        #expect(model.timelineTotalFrames == 180)
        #expect(model.timelineDurationFrameTime == 6.0)
        #expect(model.timelineSubtitles == [longSubtitle])
        #expect(model.editorSubtitles == [longSubtitle])
    }

    @Test func subtitleBoundaryDragCanExtendPastVideoEndWhenSubtitleTailIsLonger() {
        let model = ContentViewModel(previewMode: false)
        let longSubtitle = SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [longSubtitle]

        model.beginSubtitleBoundaryDrag(
            segmentID: longSubtitle.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.updateSubtitleBoundaryDrag(
            segmentID: longSubtitle.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: 170
        )

        let adjusted = try! #require(model.subtitles.first)
        #expect(FrameClockSync.segmentFrameRange(for: adjusted, fps: 30).upperBound == 170)
    }

    @Test func previewFrameJumpPastVideoEndKeepsLastVideoFrameWhilePlayheadContinues() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 6.0, text: "Long tail")
        ]

        model.previewFrameJump(to: 150)

        #expect(model.videoState.currentFrame == 150)
        #expect(model.videoState.currentTime == 4)
    }

    @Test func overlappingSubtitleIDsExposeInvalidTimingRowsForEditorHighlight() {
        let model = ContentViewModel(previewMode: false)
        let long = SubtitleSegment(index: 1, start: 1.0, end: 10.0, text: "Long")
        let nested = SubtitleSegment(index: 2, start: 2.0, end: 5.0, text: "Nested")
        let clean = SubtitleSegment(index: 3, start: 10.0, end: 11.0, text: "Clean")
        model.subtitles = [long, nested, clean]

        #expect(model.overlappingSubtitleIDs == Set([long.id, nested.id]))
    }

    @Test func overlappingSubtitleIDsDoNotPaintRowsCoveredBySameStartLongError() {
        let model = ContentViewModel(previewMode: false)
        let shortError = SubtitleSegment(index: 1, start: 73.0, end: 75.0, text: "Ah")
        let longError = SubtitleSegment(index: 2, start: 73.0, end: 104.0, text: "Menu")
        let coveredClean = SubtitleSegment(index: 3, start: 75.0, end: 77.0, text: "Put it in the kickboard")
        let laterClean = SubtitleSegment(index: 4, start: 77.0, end: 79.0, text: "This is 100 won")
        model.subtitles = [shortError, longError, coveredClean, laterClean]

        #expect(model.overlappingSubtitleIDs == Set([shortError.id, longError.id]))
    }

    @Test func editorPanelSubtitlesKeepTemporalOrderEvenWhenRowsHaveErrors() {
        let model = ContentViewModel(previewMode: false)
        let clean = SubtitleSegment(index: 10, start: 12.0, end: 14.0, text: "Clean")
        let errorA = SubtitleSegment(index: 2, start: 1.0, end: 5.0, text: "Error A")
        let errorB = SubtitleSegment(index: 1, start: 3.0, end: 4.0, text: "Error B")
        let nonError = SubtitleSegment(index: 11, start: 10.0, end: 11.0, text: "Non-error")
        model.subtitles = [clean, errorA, errorB, nonError]

        let displayedSubtitles = model.editorPanelSubtitles
        #expect(model.overlappingSubtitleIDs == Set([errorA.id, errorB.id]))

        let orderedNonGapSubtitles = displayedSubtitles.filter { !$0.isGap }
        #expect(orderedNonGapSubtitles.map(\.id) == [errorA.id, errorB.id, nonError.id, clean.id])
    }

    // MARK: - Edit Part 3 (originally lines 5326-5710)
    @Test func splitSubtitleSegmentCutsTimingAndTextAtFrame() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 3.0, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 60,
            leftText: "Hello there",
            rightText: "world"
        )

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles[0].id == segment.id)
        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)
        #expect(model.subtitles[0].text == "Hello there")
        #expect(model.subtitles[1].text == "world")
        #expect(model.selectedSubtitleID == model.subtitles[1].id)
        #expect(model.statusMessage == AppUIStrings.subtitleSplitMessage)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func splitSubtitleSegmentClampsToMinimumFrameSpan() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "- Left\n- Right")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 1,
            leftText: "- Left",
            rightText: "- Right"
        )

        #expect(model.subtitles.count == 2)
        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(model.subtitles[0].text == "Left")
        #expect(model.subtitles[1].text == "Right")
    }

    @Test func splitSubtitleSegmentAtEndCreatesSilenceAndNewSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 4.0, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 120,
            leftText: "Hello there world",
            rightText: ""
        )

        #expect(model.subtitles.count == 3)
        #expect(model.subtitles.map(\.index) == [1, 2, 3])
        #expect(model.subtitles[0].text == "Hello there world")
        #expect(model.subtitles[0].isGap == false)
        #expect(model.subtitles[1].text == "")
        #expect(model.subtitles[1].isGap == true)
        #expect(model.subtitles[2].text == AppUIStrings.newSubtitleText)
        #expect(model.subtitles[2].isGap == false)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.8) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.8) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.4) < 0.0001)
        #expect(abs(model.subtitles[2].start - 3.4) < 0.0001)
        #expect(abs(model.subtitles[2].end - 4.0) < 0.0001)

        #expect(model.selectedSubtitleID == model.subtitles[2].id)
    }

    @Test func splitSubtitleSegmentAtStartCreatesSilenceAndOriginalText() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 4.0, text: "Hello there world")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [segment]

        model.splitSubtitleSegment(
            segmentID: segment.id,
            splitFrame: 60,
            leftText: "",
            rightText: "Hello there world"
        )

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles[0].text == "")
        #expect(model.subtitles[0].isGap == true)
        #expect(model.subtitles[1].text == "Hello there world")
        #expect(model.subtitles[1].isGap == false)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 4.0) < 0.0001)

        #expect(model.selectedSubtitleID == model.subtitles[1].id)
    }

    @Test func diamondBoundaryAdjustmentMovesAttachedNeighborEdges() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.adjustSubtitleBoundary(segmentID: right.id, edge: .start, targetFrame: 45)

        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.5) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.segmentBoundaryAdjustedMessage)
    }

    @Test func boundaryAdjustmentAcrossDetachedGapClosesGapInsteadOfIgnoringIt() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.adjustSubtitleBoundary(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.segmentBoundaryAdjustedMessage)
    }

    @Test func liveDiamondBoundaryDragCommitsSingleUndoStepOnRelease() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.5) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func liveDetachedDiamondBoundaryDragDoesNotCreateUndoOrMoveSubtitles() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, targetFrame: 60)

        #expect(model.subtitles == [current, next])
        #expect(model.canUndoSubtitleEdit == false)
    }

    @Test func liveSingleGapCloseOvershootSnapsWithoutOverwritingNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "single-gap-close.mp4"
        )
        model.editorInterfaceSettings.enableMagnetSnapping = true
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 61)

        #expect(model.subtitles.first(where: { $0.id == current.id })?.end == 2.0)
        #expect(model.subtitles.first(where: { $0.id == next.id })?.start == 2.0)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 61)

        #expect(model.subtitles.count == 2)
        #expect(model.subtitles.first(where: { $0.id == current.id })?.end == 2.0)
        #expect(model.subtitles.first(where: { $0.id == next.id })?.start == 2.0)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: model.subtitles).isEmpty)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func liveSubtitleSegmentMoveCommitsSingleUndoStepOnRelease() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]

        model.beginSubtitleSegmentMove(segmentID: current.id)
        model.updateSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(abs((model.subtitles[1].end) - 2.0) < 0.0001)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func liveSubtitleSelectionMoveReflowsAndCommitsSingleUndoStep() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.subtitles = [previous, current, next]
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: current.id,
            selectedSegmentIDs: [current.id, next.id],
            targetSegmentID: nil,
            direction: nil,
            startFrame: 90,
            endFrame: 180
        )

        model.beginSubtitleSelectionMove(selection)
        model.updateSubtitleSelectionMove(selection, targetStartFrame: 40)

        let previewCurrent = model.subtitles.first { $0.id == current.id }
        let previewNext = model.subtitles.first { $0.id == next.id }
        #expect(FrameClockSync.segmentFrameRange(for: previewCurrent!, fps: 30).lowerBound == 40)
        #expect(FrameClockSync.segmentFrameRange(for: previewNext!, fps: 30).lowerBound == 100)
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSelectionMove(selection, targetStartFrame: 40)

        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func segmentArrowDragMovesBothBoundariesWhenDetached() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs((model.subtitles[0].start) - 0.0) < 0.0001)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 3.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func segmentArrowDragShiftsBothBoundariesWhenDetachedWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 45)

        #expect(abs((model.subtitles[0].start) - 0.5) < 0.0001)
        #expect(abs((model.subtitles[0].end) - 1.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 3.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func segmentArrowDragPullsAwayFromAttachedNeighborAndLeavesGap() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 15)

        #expect(abs((model.subtitles[0].end) - 0.5) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 1.0) < 0.0001)
        #expect(model.timelineSubtitles.contains { segment in
            segment.isGap && abs(segment.start - 0.5) < 0.0001 && abs(segment.end - 1.0) < 0.0001
        })

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 15)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToPreviousByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        model.subtitles = [previous, current]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge, targetFrame: 31)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdge, targetFrame: 31)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToPreviousByMovingCurrentSegmentWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        model.subtitles = [previous, current]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove, targetFrame: 31)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .start, behavior: .singleEdgeMove, targetFrame: 31)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToNextByStretchingCurrentSegment() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 59)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragClosesGapToNextByMovingCurrentSegmentWithMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowMoveCommitsBeforeRightSubtitleAtExactGuideBoundary() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.43, end: 2.00, text: "Here 78")
        let moving = SubtitleSegment(index: 2, start: 2.00, end: 3.64, text: "Moving")
        let okay = SubtitleSegment(index: 3, start: 3.64, end: 4.30, text: "Okay")
        let trailing = SubtitleSegment(index: 4, start: 4.30, end: 5.91, text: "78")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 8,
            currentFrame: 0,
            totalFrames: 800,
            fps: 100,
            resolution: .zero,
            sourceName: "short.mp4"
        )
        model.subtitles = [previous, moving, okay, trailing]

        model.beginSubtitleBoundaryDrag(segmentID: moving.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: moving.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 594)

        #expect(model.subtitles.map(\.text) == ["Here 78", "Okay", "Moving", "78"])
        #expect(abs(model.subtitles[2].start - 4.30) < 0.0001)
        #expect(abs(model.subtitles[2].end - 5.94) < 0.0001)
        #expect(abs(model.subtitles[3].start - 5.94) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: moving.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 594)

        #expect(model.subtitles.map(\.text) == ["Here 78", "Okay", "Moving", "78"])
        #expect(abs(model.subtitles[2].start - 4.30) < 0.0001)
        #expect(abs(model.subtitles[2].end - 5.94) < 0.0001)
        #expect(abs(model.subtitles[3].start - 5.94) < 0.0001)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragModePromotionKeepsOriginalGapSourceWhenSwitchingToMovingBehavior() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(abs(model.subtitles[0].start - 1.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 3.0) < 0.0001)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdgeMove, targetFrame: 59)

        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentArrowDragPushesAttachedNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.0) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [current, next])
    }

    @Test func segmentArrowDragClosesSingleGapWithoutOverwritingDetachedNextSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let current = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Current")
        let next = SubtitleSegment(index: 2, start: 1.5, end: 2.0, text: "Next")
        model.subtitles = [current, next]

        model.beginSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge)
        model.updateSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 75)

        #expect(model.subtitles.map(\.id) == [current.id, next.id])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: current.id, edge: .end, behavior: .singleEdge, targetFrame: 75)

        #expect(model.canUndoSubtitleEdit == true)
        model.undoSubtitleEdit()
        #expect(model.subtitles == [current, next])
    }

    @Test func diamondBoundaryDragKeepsDesktopMinimumSpan() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, targetFrame: 1)

        #expect(abs((model.subtitles[0].end) - 0.1) < 0.0001)
        #expect(abs((model.subtitles[1].start) - 0.1) < 0.0001)
    }

    @Test func applySubtitleDurationWithRippleShiftsFollowingSegmentsForward() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Third")
        model.subtitles = [first, second, third]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.5)

        #expect(didApply)
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.5) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.5) < 0.0001)
        #expect(abs(model.subtitles[2].start - 2.5) < 0.0001)
        #expect(abs(model.subtitles[2].end - 3.5) < 0.0001)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func applySubtitleDurationWithRippleShiftsFollowingSegmentsEvenWhenTheyOverlapAnchorEnd() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 0.8, end: 1.6, text: "Second")
        let third = SubtitleSegment(index: 3, start: 1.6, end: 2.4, text: "Third")
        model.subtitles = [first, second, third]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.3)

        #expect(didApply)
        #expect(abs(model.subtitles[0].end - 1.3) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 1.9) < 0.0001)
        #expect(abs(model.subtitles[2].start - 1.9) < 0.0001)
        #expect(abs(model.subtitles[2].end - 2.7) < 0.0001)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func applySubtitleDurationWithRippleReturnsFalseWhenDurationUnchanged() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        model.subtitles = [first]

        let didApply = model.applySubtitleDurationWithRipple(for: first.id, newDuration: 1.0)

        #expect(didApply == false)
        #expect(model.subtitles == [first])
    }

    @Test func playheadScrubSnapsToVADSpeechRanges() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "vad-test.mp4"
        )
        // Add a speech range from frame 60 (2.0s) to 90 (3.0s)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 2.0, end: 3.0)
        ]
        
        // Scrub near the start of the VAD region (frame 60)
        // threshold is max(1, baseThreshold / 3) = max(1, 6 / 3) = 2 frames
        // So raw frame 58 should snap to 60.
        model.scrubWaveform(toFrame: 58, finished: false)
        #expect(model.videoState.currentFrame == 60)
        
        // Scrub near the end of the VAD region (frame 90)
        // raw frame 92 should snap to 90.
        model.scrubWaveform(toFrame: 92, finished: false)
        #expect(model.videoState.currentFrame == 90)
        
        // Raw frame 93 (dist = 3 > threshold 2) should not snap.
        model.scrubWaveform(toFrame: 93, finished: false)
        #expect(model.videoState.currentFrame == 93)
        
        // Scrub far away (frame 100), should not snap
        model.scrubWaveform(toFrame: 100, finished: false)
        #expect(model.videoState.currentFrame == 100)
        
        // Test: Snapping disabled in editor interface settings
        model.editorInterfaceSettings.enableMagnetSnapping = false
        model.scrubWaveform(toFrame: 58, finished: false)
        #expect(model.videoState.currentFrame == 58)
        
        // Re-enable snapping
        model.editorInterfaceSettings.enableMagnetSnapping = true
        
        // Test: Snapping bypassed during trackpad playhead scrubbing
        model.scrubTimelineNavigation(toFrame: 58, finished: false, isTrackpadPlayheadScrub: true)
        #expect(model.videoState.currentFrame == 58)
        
        // Standard timeline scrub (isTrackpadPlayheadScrub = false) should snap
        model.scrubTimelineNavigation(toFrame: 58, finished: false, isTrackpadPlayheadScrub: false)
        #expect(model.videoState.currentFrame == 60)
    }

    @Test func adjustSubtitleBoundaryAcrossGapCanMergeAndOverwrite() {
        let model = ContentViewModel(previewMode: false)
        // Subtitle A from 0.0s to 1.0s (frames 0 to 30)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        // Subtitle B from 2.0s to 3.0s (frames 60 to 90)
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]

        // 1. Adjusting boundary of 'first' within the gap (e.g. extending end to frame 45, which is 1.5s)
        // Since frame 45 is within the gap [30, 60] and does not overlap 'second''s start (60),
        // it should just extend 'first' and not return any merge proposal.
        let proposal1 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 45)
        #expect(proposal1 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 1.5)

        // 2. Reaching the exact far edge of the gap (frame 60) should just delete the silence gap and attach.
        // Only moving past that boundary should hand off to the merge / overwrite / delete popup contract.
        let proposal2 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 60)
        #expect(proposal2 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 2.0)

        let proposal3 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 61)
        #expect(proposal3 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.end == 2.0)
    }

    @Test func adjustFirstSegmentStartAndLastSegmentEndBoundaryViaKeyboardShortcutSuccess() {
        let model = ContentViewModel(previewMode: false)
        // Subtitle A from 1.0s to 2.0s (frames 30 to 60)
        let first = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "First")
        // Subtitle B from 3.0s to 4.0s (frames 90 to 120)
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]

        // 1. Adjust first segment's start boundary (which is index 0 in subtitles, not attached to anything on the left).
        // Calling adjustSubtitleBoundary(segmentID: edge: targetFrame:) (simulating keyboard shortcut)
        // should adjust it to frame 20 (0.666s) instead of returning nil or snapping back.
        let proposal1 = model.adjustSubtitleBoundary(segmentID: first.id, edge: .start, targetFrame: 20)
        #expect(proposal1 == nil)
        #expect(model.subtitles.first(where: { $0.id == first.id })?.start == FrameClockSync.time(for: 20, fps: 30.0))

        // 2. Adjust last segment's end boundary (which is index 1/last in subtitles, not attached to anything on the right).
        // Adjusting it to frame 140 (4.666s) should succeed.
        let proposal2 = model.adjustSubtitleBoundary(segmentID: second.id, edge: .end, targetFrame: 140)
        #expect(proposal2 == nil)
        #expect(model.subtitles.first(where: { $0.id == second.id })?.end == FrameClockSync.time(for: 140, fps: 30.0))
    }
}
