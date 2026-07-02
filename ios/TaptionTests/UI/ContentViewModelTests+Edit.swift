import AVFoundation
import Combine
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

    @Test func timelineNavigationSelectionDoesNotRepublishSameFocusedSubtitle() {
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
            sourceName: "navigation-selection.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        var publishedIDs: [UUID?] = []
        let cancellable = model.$selectedSubtitleID
            .dropFirst()
            .sink { publishedIDs.append($0) }

        model.syncTimelineNavigationSelection(targetFrame: 15)

        withExtendedLifetime(cancellable) {
            #expect(publishedIDs.isEmpty)
            #expect(model.selectedSubtitleID == first.id)
        }
    }

    @Test func timelineNavigationSelectionPublishesOnceWhenFocusedSubtitleChanges() {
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
            sourceName: "navigation-selection.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        var publishedIDs: [UUID?] = []
        let cancellable = model.$selectedSubtitleID
            .dropFirst()
            .sink { publishedIDs.append($0) }

        model.syncTimelineNavigationSelection(targetFrame: 75)
        model.syncTimelineNavigationSelection(targetFrame: 75)

        withExtendedLifetime(cancellable) {
            #expect(publishedIDs == [second.id])
            #expect(model.selectedSubtitleID == second.id)
        }
    }

    @Test func playbackActiveSubtitleProjectionReusesWithinSameSegment() {
        var syncedEvents: [[String: AutomationLogValue]] = []
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "playback_active_subtitle_synced" {
                syncedEvents.append(fields)
            }
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-projection.mp4"
        )
        model.subtitles = [first]
        model.isPlaying = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 16) == false)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 17) == false)
        model.logPlaybackSwiftUIPublishBudgetSample()

        #expect(model.selectedSubtitleID == nil)
        #expect(model.pendingPlaybackSelectionSyncID == first.id)
        #expect(model.activeSubtitleID == first.id)
        #expect(syncedEvents.count == 1)
        #expect(syncedEvents.first?["segment_id"] == .string(first.id.uuidString))
        #expect(syncedEvents.first?["start_frame"] == .int(0))
        #expect(syncedEvents.first?["end_frame"] == .int(30))
        #expect(syncedEvents.first?["c107b_selection_sync_policy"] == .string("deferred_playback"))
        #expect(syncedEvents.first?["c107b_selected_subtitle_publish_deferred"] == .bool(true))
        #expect(budgetEvents.last?["active_subtitle_projection_reuse_count"] == .int(2))
        #expect(budgetEvents.last?["is_c128_playback_boundary_snapshot_active"] == .bool(true))
        #expect(budgetEvents.last?["c128_playback_boundary_snapshot_hit_count"] == .int(1))
        #expect(budgetEvents.last?["c128_playback_boundary_snapshot_miss_count"] == .int(0))
        #expect(budgetEvents.last?["is_c129_playback_deferral_active"] == .bool(true))
        #expect(budgetEvents.last?["c129_playback_snap_candidate_refresh_deferred_count"] == .int(0))
        #expect(budgetEvents.last?["c129_playback_cache_invalidation_deferred_count"] == .int(0))
        #expect(budgetEvents.last?["c129_playback_boundary_analysis_deferred_count"] == .int(0))
        #expect(budgetEvents.last?["c107b_deferred_selected_subtitle_change_count"] == .int(1))
        #expect(budgetEvents.last?["c107b_selected_subtitle_publish_count"] == .int(0))
        #expect(budgetEvents.last?["c107b_has_pending_deferred_selected_subtitle"] == .bool(true))
        #expect(model.playbackActiveSubtitleProjectionReuseCount == 0)
    }

    @Test func playbackTimelineSnapshotReusesDuringPlaybackAndInvalidatesOnMutation() {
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
            sourceName: "playback-session-snapshot.mp4"
        )
        model.subtitles = [first, second]
        model.isPlaying = true

        let initialSnapshot = model.playbackTimelineStateForActiveSubtitleSync()
        #expect(model.playbackTimelineCacheSnapshot == initialSnapshot)
        #expect(model.playbackTimelineStateForActiveSubtitleSync() == initialSnapshot)

        model.subtitles = [first]

        #expect(model.playbackTimelineCacheSnapshot == nil)
        let rebuiltSnapshot = model.playbackTimelineStateForActiveSubtitleSync()
        #expect(model.playbackTimelineCacheSnapshot == rebuiltSnapshot)
        #expect(rebuiltSnapshot != initialSnapshot)

        model.setPlaybackActive(false)
        #expect(model.playbackTimelineCacheSnapshot == nil)
    }

    @Test func playbackC129DefersSnapshotAndSnapRefreshUntilScrubStarts() {
        var flushEvents: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "playback_deferred_timeline_cache_invalidation_flushed" ||
                event == "playback_deferred_snap_candidate_refresh_flushed" {
                flushEvents.append(event)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-c129-scrub-flush.mp4"
        )
        model.subtitles = [first, second]
        model.scrubTimelineNavigation(toFrame: 31, finished: true)
        #expect(model.playheadSnapCandidateCache != nil)

        model.setPlaybackActive(true)
        let initialSnapshot = model.playbackTimelineStateForActiveSubtitleSync()

        model.subtitles = [first, second]

        #expect(model.playbackTimelineCacheSnapshot == initialSnapshot)
        #expect(model.timelineCache == initialSnapshot)
        #expect(model.playbackHasDeferredTimelineCacheInvalidation == true)
        #expect(model.playbackDeferredTimelineCacheInvalidationCount == 1)
        #expect(model.playbackHasDeferredPlayheadSnapCandidateRefresh == true)
        #expect(model.playbackDeferredPlayheadSnapCandidateRefreshCount == 1)
        #expect(model.playheadSnapCandidateCache != nil)

        model.scrubTimelineNavigation(toFrame: 35, finished: false)

        #expect(model.playbackTimelineCacheSnapshot == nil)
        #expect(model.playbackHasDeferredTimelineCacheInvalidation == false)
        #expect(model.playbackHasDeferredPlayheadSnapCandidateRefresh == false)
        #expect(model.playheadSnapCandidateCache != nil)
        #expect(flushEvents.contains("playback_deferred_timeline_cache_invalidation_flushed"))
        #expect(flushEvents.contains("playback_deferred_snap_candidate_refresh_flushed"))
    }

    @Test func playbackC129DeferredInvalidationFlushesWhenPlaybackStops() {
        var flushEvents: [String] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, _ in
            if event == "playback_deferred_timeline_cache_invalidation_flushed" ||
                event == "playback_deferred_snap_candidate_refresh_flushed" {
                flushEvents.append(event)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-c129-stop-flush.mp4"
        )
        model.subtitles = [first, second]
        model.scrubTimelineNavigation(toFrame: 31, finished: true)
        model.setPlaybackActive(true)
        _ = model.playbackTimelineStateForActiveSubtitleSync()

        model.subtitles = [first, second]
        model.setPlaybackActive(false)

        #expect(model.timelineCache == nil)
        #expect(model.playbackTimelineCacheSnapshot == nil)
        #expect(model.playbackHasDeferredTimelineCacheInvalidation == false)
        #expect(model.playbackHasDeferredPlayheadSnapCandidateRefresh == false)
        #expect(model.playheadSnapCandidateCache == nil)
        #expect(flushEvents.contains("playback_deferred_timeline_cache_invalidation_flushed"))
        #expect(flushEvents.contains("playback_deferred_snap_candidate_refresh_flushed"))
    }

    @Test func playbackActiveSubtitleProjectionDoesNotReuseAcrossGapOrOverride() {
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
            sourceName: "playback-projection-gap.mp4"
        )
        model.subtitles = [first, second]
        model.isPlaying = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 45) == true)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.lastPlaybackActiveSubtitleProjection?.segment.isGap == true)
        #expect(model.pendingPlaybackSelectionSyncID == nil)

        model.selectedSubtitleID = second.id
        model.armPlaybackSelectionOverride(for: second.id, expectedFrameRange: 60...90)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75) == true)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 76) == false)
        #expect(model.playbackActiveSubtitleProjectionReuseCount == 0)
    }

    @Test func playbackBoundarySyncLogsC108TransactionContext() {
        var syncedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "playback_active_subtitle_synced" {
                syncedEvents.append(fields)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-c108-boundary.mp4"
        )
        model.subtitles = [first, second]
        model.isPlaying = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75) == true)

        #expect(syncedEvents.count == 2)
        let boundaryFields = syncedEvents[1]
        #expect(boundaryFields["c108_boundary_crossing_index"] == .int(1))
        #expect(boundaryFields["c108_boundary_frame"] == .int(60))
        #expect(boundaryFields["c108_boundary_delta_frames"] == .int(15))
        #expect(boundaryFields["c108_previous_index"] == .int(1))
        #expect(boundaryFields["c108_previous_start_frame"] == .int(0))
        #expect(boundaryFields["c108_previous_end_frame"] == .int(30))
        #expect(boundaryFields["c108_previous_is_gap"] == .bool(false))
        #expect(boundaryFields["c108_next_index"] == .int(2))
        #expect(boundaryFields["c108_next_start_frame"] == .int(60))
        #expect(boundaryFields["c108_next_end_frame"] == .int(90))
        #expect(boundaryFields["c108_next_is_gap"] == .bool(false))
        #expect(boundaryFields["c108_transition_kind"] == .string("subtitle_to_subtitle"))
    }

    @Test func playbackActiveSubtitleSyncCompactsBoundaryPayloadWithoutDroppingC108Context() {
        var syncedEvents: [[String: AutomationLogValue]] = []
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "playback_active_subtitle_synced" {
                syncedEvents.append(fields)
            }
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })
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
            sourceName: "playback-c127-compact.mp4"
        )
        model.subtitles = [first, second, third]
        model.isPlaying = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 135) == true)
        model.logPlaybackSwiftUIPublishBudgetSample()

        #expect(syncedEvents.count == 3)
        #expect(syncedEvents[0]["c127_active_subtitle_sync_diagnostic_payload"] == .string("full"))
        #expect(syncedEvents[1]["c127_active_subtitle_sync_diagnostic_payload"] == .string("compact"))
        #expect(syncedEvents[2]["c127_active_subtitle_sync_diagnostic_payload"] == .string("compact"))
        #expect(syncedEvents[1]["c108_previous_index"] == .int(1))
        #expect(syncedEvents[1]["c108_next_index"] == .int(2))
        #expect(syncedEvents[2]["c108_previous_index"] == .int(2))
        #expect(syncedEvents[2]["c108_next_index"] == .int(3))
        #expect(budgetEvents.last?["is_c127_active_subtitle_sync_diagnostic_coalescing_active"] == .bool(true))
        #expect(budgetEvents.last?["c127_active_subtitle_sync_diagnostic_total_count"] == .int(3))
        #expect(budgetEvents.last?["c127_active_subtitle_sync_diagnostic_full_payload_count"] == .int(1))
        #expect(budgetEvents.last?["c127_active_subtitle_sync_diagnostic_compact_payload_count"] == .int(2))
        #expect(budgetEvents.last?["c127_active_subtitle_boundary_crossing_count"] == .int(2))
    }

    @Test func playbackDeferredSelectionPreservesPendingOverrideBeforePlaybackReachesIt() {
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
            sourceName: "playback-override-preserve.mp4"
        )
        model.subtitles = [first, second]
        model.isPlaying = true
        model.selectedSubtitleID = second.id
        model.armPlaybackSelectionOverride(for: second.id, expectedFrameRange: 60...90)

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)

        #expect(model.selectedSubtitleID == second.id)
        #expect(model.pendingPlaybackSelectionSyncID == nil)
    }

    @Test func playbackSelectionDefersDuringPlaybackAndFlushesWhenStopped() {
        var flushEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "playback_deferred_selected_subtitle_sync_flushed" {
                flushEvents.append(fields)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-selection-flush.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = [first, second]
        model.isPlaying = true
        var publishedIDs: [UUID?] = []
        let cancellable = model.$selectedSubtitleID
            .dropFirst()
            .sink { publishedIDs.append($0) }

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75) == true)
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-selection-flush.mp4"
        )

        withExtendedLifetime(cancellable) {
            #expect(publishedIDs.isEmpty)
            #expect(model.selectedSubtitleID == nil)
            #expect(model.pendingPlaybackSelectionSyncID == second.id)
            #expect(model.activeSubtitleID == second.id)

            model.setPlaybackActive(false)

            #expect(publishedIDs == [second.id])
            #expect(model.selectedSubtitleID == second.id)
            #expect(model.pendingPlaybackSelectionSyncID == nil)
            #expect(flushEvents.count == 1)
            #expect(flushEvents.first?["reason"] == .string("playback_stopped"))
            #expect(flushEvents.first?["selected_subtitle_id"] == .string(second.id.uuidString))
        }
    }

    @Test func playbackSelectionFollowsActiveSubtitleDuringSTTDeferral() {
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
            sourceName: "playback-stt-follow.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = [first, second]
        model.isPlaying = true
        model.whisperProgressiveRecognitionStartUptime = ProcessInfo.processInfo.systemUptime - 1
        model.postSTTPlaybackTimeUpdateDeferredUntilUptime = ProcessInfo.processInfo.systemUptime + 1
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 2.5)

        withExtendedLifetime(cancellable) {
            #expect(model.silentVideoState.currentFrame == 75)
            #expect(model.videoState.currentFrame == 0)
            #expect(model.activeSubtitleID == second.id)
            #expect(model.selectedSubtitleID == nil)
            #expect(model.pendingPlaybackSelectionSyncID == second.id)
            #expect(publishedPositions.isEmpty)
        }
    }

    @Test func directSubtitleSelectionClearsDeferredPlaybackSelectionSync() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.subtitles = [first, second]
        model.pendingPlaybackSelectionSyncID = first.id

        model.selectSubtitle(second.id)

        #expect(model.selectedSubtitleID == second.id)
        #expect(model.pendingPlaybackSelectionSyncID == nil)
    }

    @Test func playbackActiveSubtitleProjectionInvalidatesAfterSubtitleMutation() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let moved = SubtitleSegment(id: first.id, index: 1, start: 2, end: 3, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-projection-mutation.mp4"
        )
        model.subtitles = [first]
        model.isPlaying = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.lastPlaybackActiveSubtitleProjection?.lowerBound == 0)

        model.subtitles = [moved]

        #expect(model.lastPlaybackActiveSubtitleProjection == nil)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75) == true)
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.pendingPlaybackSelectionSyncID == nil)
        #expect(model.lastPlaybackActiveSubtitleProjection?.lowerBound == 60)
    }

    @Test func playbackActiveSubtitleProjectionDoesNotReuseDuringBoundaryDrag() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-projection-drag.mp4"
        )
        model.subtitles = [first]
        model.isPlaying = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        model.beginSubtitleBoundaryDrag(segmentID: first.id, edge: .end, behavior: .singleEdge)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 16) == false)
        #expect(model.playbackActiveSubtitleProjectionReuseCount == 0)
    }

    @Test func timelineNavigationSelectionRefreshesLoopRangeForSameFocusedSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let segmentID = UUID()
        let original = SubtitleSegment(
            id: segmentID,
            index: 1,
            start: 1,
            end: 2,
            text: "Loop"
        )
        let updated = SubtitleSegment(
            id: segmentID,
            index: 1,
            start: 1.5,
            end: 2.5,
            text: "Loop"
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "navigation-loop.mp4"
        )
        model.subtitles = [original]
        model.selectedSubtitleID = segmentID
        model.selectedSubtitleLoopSegmentID = segmentID
        model.selectedSubtitleLoopTimeRange = original.start...original.end
        model.isSelectedSubtitleLoopPlaybackActive = true
        model.subtitles = [updated]
        var publishedIDs: [UUID?] = []
        let cancellable = model.$selectedSubtitleID
            .dropFirst()
            .sink { publishedIDs.append($0) }

        model.syncTimelineNavigationSelection(targetFrame: 60)

        withExtendedLifetime(cancellable) {
            #expect(publishedIDs == [segmentID])
            #expect(model.selectedSubtitleID == segmentID)
            #expect(model.selectedSubtitleLoopSegmentID == segmentID)
            #expect(model.selectedSubtitleLoopTimeRange?.lowerBound == updated.start)
            #expect(model.selectedSubtitleLoopTimeRange?.upperBound == updated.end)
        }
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

    @Test func playbackActiveSubtitleWinsOverSelectedRowWhilePlaying() {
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

        #expect(model.activeSubtitleID == second.id)
        #expect(model.selectedSubtitleID == first.id)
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

    @Test func mergeSubtitleSegmentsPreservesLargeTimelineOrderAndIndices() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = (0..<400).map { offset in
            SubtitleSegment(
                index: offset + 1,
                start: Double(offset),
                end: Double(offset) + 0.8,
                text: "S\(offset)"
            )
        }
        let left = model.subtitles[150]
        let right = model.subtitles[151]

        model.mergeSubtitleSegments(leftSegmentID: left.id, rightSegmentID: right.id)

        #expect(model.subtitles.count == 399)
        #expect(model.subtitles.map(\.index) == Array(1...399))
        #expect(model.subtitles[150].id == left.id)
        #expect(model.subtitles[150].start == left.start)
        #expect(model.subtitles[150].end == right.end)
        #expect(model.subtitles[150].text == "S150 S151")
        #expect(model.subtitles[151].text == "S152")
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

    @Test func playbackTickDoesNotRepublishUnchangedPlayheadSnapState() {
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
        model.silentVideoState = model.videoState
        model.isPlaying = true
        model.isPlayheadSnapped = false
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        model.syncPlaybackState(currentTime: 1)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues.isEmpty)
            #expect(model.isPlayheadSnapped == false)
            #expect(model.silentVideoState.currentFrame == 30)
            #expect(model.videoState.currentFrame == 0)
        }
    }

    @Test func pausedExplicitSeekIgnoresStaleObserverTick() {
        var suppressedEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "paused_seek_stale_time_update_suppressed" {
                suppressedEvents.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 13.5,
            duration: 180,
            currentFrame: 405,
            totalFrames: 5400,
            fps: 30,
            resolution: .zero,
            sourceName: "paused-seek.mp4"
        )
        model.silentVideoState = model.videoState

        model.seek(toFrame: 5399, exact: true, clearsSelection: false)
        model.syncPlaybackState(currentTime: 13.5)

        #expect(model.videoState.currentFrame == 5399)
        #expect(model.silentVideoState.currentFrame == 5399)
        #expect(suppressedEvents.last?["observer_frame"] == .int(405))
        #expect(suppressedEvents.last?["explicit_seek_frame"] == .int(5399))
        #expect(suppressedEvents.last?["status"] == .string("suppressed"))
    }

    @Test func playbackTickPublishesLivePositionForFrameTimeWidgetsWithoutFullVideoStatePublish() {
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
        model.silentVideoState = model.videoState
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 1)

        withExtendedLifetime(cancellable) {
            #expect(publishedPositions.last?.currentFrame == 30)
            #expect(abs((publishedPositions.last?.currentTime ?? 0) - 1.0) < 0.0001)
            #expect(model.silentVideoState.currentFrame == 30)
            #expect(model.videoState.currentFrame == 0)
        }
    }

    @Test func playbackTickCoalescesDuplicateLivePositionFramePublisher() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sample.mp4"
        )
        model.silentVideoState = model.videoState
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 1)
        model.syncPlaybackState(currentTime: 1.01)
        model.syncPlaybackState(currentTime: 1.02)
        model.syncPlaybackState(currentTime: 1.08)
        model.logPlaybackSwiftUIPublishBudgetSample()

        withExtendedLifetime(cancellable) {
            #expect(publishedPositions.map { $0.currentFrame } == [30, 32])
            #expect(model.silentVideoState.currentFrame == 32)
            #expect(model.videoState.currentFrame == 0)
            #expect(budgetEvents.last?["current_frame"] == .int(32))
            #expect(budgetEvents.last?["playback_position_publish_count"] == .int(2))
            #expect(budgetEvents.last?["playback_position_publish_skip_count"] == .int(1))
            #expect(budgetEvents.last?["is_c109_playback_position_coalescing_active"] == .bool(true))
            #expect(budgetEvents.last?["c109_playback_position_publish_coalesced_count"] == .int(1))
            #expect(budgetEvents.last?["c109_boundary_position_publish_coalesced_count"] == .int(0))
            #expect(budgetEvents.last?["is_c117_boundary_position_publish_reducer_active"] == .bool(true))
            #expect(budgetEvents.last?["c117_playback_position_publish_count"] == .int(2))
            #expect(budgetEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_suppressed_count"] == .int(0))
        }
    }

    @Test func playbackBoundaryTransactionLocalizesVisualActiveSubtitleWithoutVideoStatePublish() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        var syncEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
            if event == "playback_active_subtitle_synced" {
                syncEvents.append(fields)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-c109-boundary.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = [first, second]
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }
        var visualTransactions: [PlaybackActiveSubtitleVisualTransaction] = []
        let visualTransactionCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .filter { $0.sourceName == "playback-c109-boundary.mp4" }
            .sink { visualTransactions.append($0) }

        model.syncPlaybackState(currentTime: 0.5)
        var rootPublishCount = 0
        let objectWillChangeCancellable = model.objectWillChange
            .sink { _ in rootPublishCount += 1 }
        model.syncPlaybackState(currentTime: 1.5)
        model.logPlaybackSwiftUIPublishBudgetSample()

        withExtendedLifetime((cancellable, objectWillChangeCancellable, visualTransactionCancellable)) {
            #expect(publishedPositions.map { $0.currentFrame } == [15])
            #expect(model.silentVideoState.currentFrame == 45)
            #expect(model.videoState.currentFrame == 0)
            #expect(model.activeSubtitleID == second.id)
            #expect(rootPublishCount == 0)
            #expect(visualTransactions.count == 1)
            #expect(visualTransactions.first?.previousSubtitleID == first.id)
            #expect(visualTransactions.first?.activeSubtitleID == second.id)
            #expect(visualTransactions.first?.activeSubtitleText == "Second")
            #expect(visualTransactions.first?.activeSubtitleSegment?.id == second.id)
            #expect(syncEvents.last?["is_c110_localized_boundary_visual_transaction_active"] == .bool(true))
            #expect(syncEvents.last?["c110_boundary_visual_transaction_kind"] == .string("subtitle_to_subtitle"))
            #expect(syncEvents.last?["c110_boundary_visual_transaction_cell_update_count"] == .int(2))
            #expect(syncEvents.last?["c110_active_highlight_localized_update_count"] == .int(2))
            #expect(syncEvents.last?["c110_active_highlight_previous_subtitle_id"] == .string(first.id.uuidString))
            #expect(syncEvents.last?["c110_active_highlight_next_subtitle_id"] == .string(second.id.uuidString))
            #expect(syncEvents.last?["c110_video_state_whole_surface_invalidation_count"] == .int(0))
            #expect(syncEvents.last?["is_c111_playback_visual_active_subtitle_publish_suppressed"] == .bool(true))
            #expect(syncEvents.last?["c111_root_active_subtitle_publish_count"] == .int(0))
            #expect(syncEvents.last?["c111_root_active_subtitle_publish_suppressed_count"] == .int(1))
            #expect(syncEvents.last?["c111_visual_transaction_bus_publish_count"] == .int(1))
            #expect(syncEvents.last?["c111_snap_state"] == .string("on"))
            #expect(syncEvents.last?["c111_boundary_near_visual_transaction_count"] == .int(1))
            #expect(syncEvents.last?["is_c117_boundary_position_publish_reducer_active"] == .bool(true))
            #expect(syncEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(1))
            #expect(syncEvents.last?["c117_boundary_position_publish_owner_candidate"] == .string("boundary_publish_fanout"))
            #expect(budgetEvents.last?["playback_position_publish_count"] == .int(1))
            #expect(budgetEvents.last?["c109_playback_position_publish_coalesced_count"] == .int(1))
            #expect(budgetEvents.last?["c109_boundary_position_publish_coalesced_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_suppressed_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_sent_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_owner_candidate"] == .string("boundary_publish_fanout_reduced"))
            #expect(budgetEvents.last?["is_c110_localized_boundary_visual_transaction_active"] == .bool(true))
            #expect(budgetEvents.last?["c110_visual_active_subtitle_publish_count"] == .int(2))
            #expect(budgetEvents.last?["c110_localized_boundary_visual_transaction_count"] == .int(1))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_count"] == .int(0))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_elided_count"] == .int(1))
            #expect(budgetEvents.last?["c110_localized_boundary_segment_count_max"] == .int(2))
            #expect(budgetEvents.last?["is_c111_root_active_subtitle_publish_suppression_active"] == .bool(true))
            #expect(budgetEvents.last?["c111_budget_root_active_subtitle_publish_count"] == .int(0))
            #expect(budgetEvents.last?["c111_budget_root_active_subtitle_publish_suppressed_count"] == .int(1))
            #expect(budgetEvents.last?["c111_budget_visual_transaction_bus_publish_count"] == .int(1))
        }
    }

    @Test func playbackBoundaryReducerBypassesDuringTimelineDragSession() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-c109-drag-bypass.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = [first, second]
        model.timelineDragSession = .boundary(
            SubtitleBoundaryDragSession(
                segmentID: first.id,
                edge: .end,
                behavior: .pairedBoundary,
                originalSubtitles: [first, second],
                dragContext: SubtitleBoundaryDragContext(
                    rows: [first, second],
                    ranges: [
                        first.id: SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 30),
                        second.id: SubtitleBoundaryFrameRange(startFrame: 60, endFrame: 90)
                    ],
                    normalizedFPS: 30,
                    totalFrames: 120
                )
            )
        )
        model.isPlaying = true
        var publishedPositions: [(currentTime: TimeInterval, currentFrame: Int)] = []
        let cancellable = model.playTimePublisher
            .sink { publishedPositions.append($0) }

        model.syncPlaybackState(currentTime: 0.5)
        model.syncPlaybackState(currentTime: 1.5)
        model.logPlaybackSwiftUIPublishBudgetSample()

        withExtendedLifetime(cancellable) {
            #expect(publishedPositions.map { $0.currentFrame } == [15, 45])
            #expect(budgetEvents.last?["playback_position_publish_count"] == .int(2))
            #expect(budgetEvents.last?["c109_playback_position_publish_coalesced_count"] == .int(0))
            #expect(budgetEvents.last?["c109_boundary_position_publish_coalesced_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_attempt_count"] == .int(1))
            #expect(budgetEvents.last?["c117_boundary_position_publish_suppressed_count"] == .int(0))
            #expect(budgetEvents.last?["c117_boundary_position_publish_sent_count"] == .int(1))
            #expect(budgetEvents.last?["c110_localized_boundary_visual_transaction_count"] == .int(0))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_count"] == .int(1))
            #expect(budgetEvents.last?["c110_boundary_video_state_publish_elided_count"] == .int(0))
        }
    }

    #if DEBUG
    @Test func debugAVOnlyCPUProbeFlagReadsEnvironment() {
        #expect(ContentViewModel.shouldRunDebugAVOnlyCPUProbe(environment: ["TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE": "1"]))
        #expect(!ContentViewModel.shouldRunDebugAVOnlyCPUProbe(environment: [:]))
    }

    @Test func playbackBudgetLogsDebugAVOnlyCPUProbeTicks() {
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })
        model.playbackDebugAVOnlyCPUProbeTickCount = 3

        model.logPlaybackSwiftUIPublishBudgetSample()

        #expect(budgetEvents.last?["debug_av_only_cpu_probe_tick_count"] == .int(3))
        #expect(model.playbackDebugAVOnlyCPUProbeTickCount == 0)
    }
    #endif

    @Test func playbackTickClearsActivePlayheadSnapOnce() {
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
        model.silentVideoState = model.videoState
        model.isPlaying = true
        model.isPlayheadSnapped = true
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        model.syncPlaybackState(currentTime: 1)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues == [false])
            #expect(model.isPlayheadSnapped == false)
            #expect(model.silentVideoState.currentFrame == 30)
            #expect(model.videoState.currentFrame == 0)
        }
    }

    @Test func togglePlaybackClearsStaleScrubPreviewSoObservedPlaybackTimeCanAdvancePlayhead() async {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/playback-preview.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "playback-preview",
            displayName: "Playback Preview.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        await waitForViewModelTasks()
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

    @Test func togglePlaybackCanPreserveSelectedSubtitleForEditingRoute() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/playback-editing-preview.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "playback-editing-preview",
            displayName: "Playback Editing Preview.mov",
            asset: asset
        )
        model.loadPhotoLibraryVideo(video)
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Edit")
        model.subtitles = [segment]
        model.selectedSubtitleID = segment.id
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "Playback Editing Preview.mov"
        )
        model.activeTimelineScrubPreviewFrame = 90

        model.togglePlayback(preservingSelectionForEditing: true)

        #expect(model.player != nil)
        #expect(model.isPlaying == true)
        #expect(model.activeTimelineScrubPreviewFrame == nil)
        #expect(model.selectedSubtitleID == segment.id)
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
        model.finishSubtitleBoundaryDrag(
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
}
