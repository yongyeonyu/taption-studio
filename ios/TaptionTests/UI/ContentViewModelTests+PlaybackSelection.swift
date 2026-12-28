import AVFoundation
import Combine
import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

extension ContentViewModelTests {
    @Test func mainBoundaryJumpVisitsDetectedCutsWithinSubtitlesAndSilence() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 10, currentFrame: 0, totalFrames: 300,
            fps: 30, resolution: .zero, sourceName: "boundary-cuts.mp4"
        )
        let first = SubtitleSegment(index: 1, start: 1, end: 4, text: "Across a cut")
        let second = SubtitleSegment(index: 2, start: 6, end: 9, text: "Later")
        model.subtitles = [first, second]
        model.timelineCutBoundaryCandidates = .detected(frames: [75, 150, 240], totalFrames: 300)

        for frame in [30, 75, 120, 150, 180, 240, 270, 300] {
            model.jumpToNextBoundary()
            #expect(model.videoState.currentFrame == frame)
            if frame == 75 { #expect(model.selectedSubtitleID == first.id) }
            if frame == 150 { #expect(model.selectedSubtitleID == nil) }
        }
        for frame in [270, 240, 180, 150, 120, 75, 30, 0] {
            model.jumpToPreviousBoundary()
            #expect(model.videoState.currentFrame == frame)
        }
        #expect(model.subtitles == [first, second])
    }

    @Test func mainBoundaryJumpRefreshesCutCacheAfterAddMoveAndDelete() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 2, duration: 10, currentFrame: 60, totalFrames: 300,
            fps: 30, resolution: .zero, sourceName: "boundary-cache.mp4"
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 1, end: 4, text: "Cue")]
        #expect(model.playbackBoundaryNavigationIndex().sortedFrames == [0, 30, 120, 300])

        for (cuts, expected) in [([75], 75), ([90], 90), ([], 120)] {
            model.timelineCutBoundaryCandidates = .detected(frames: cuts, totalFrames: 300)
            model.seek(toFrame: 60, exact: true, clearsSelection: false)
            model.jumpToNextBoundary()
            #expect(model.videoState.currentFrame == expected)
        }
    }

    @Test func mainBoundaryJumpKeepsFractionalFPSAndDeduplicatesSharedCut() {
        let model = ContentViewModel(previewMode: false)
        let fps = 60_000.0 / 1001.0
        model.videoState = VideoPresentationState(
            currentTime: 90 / fps, duration: 300 / fps, currentFrame: 90, totalFrames: 300,
            fps: fps, resolution: .zero, sourceName: "boundary-ntsc.mp4"
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 120 / fps, end: 240 / fps, text: "NTSC")]
        model.timelineCutBoundaryCandidates = .detected(frames: [101, 120, 201], totalFrames: 300)
        for frame in [101, 120, 201, 240] {
            model.jumpToNextBoundary()
            #expect(model.videoState.currentFrame == frame)
        }
        #expect(model.videoState.normalizedFPS == fps)
    }

    @Test func activeSubtitleSyncDiagnosticsStayOffTheInteractionHotPath() {
        #expect(
            !PlaybackActiveSubtitleSyncDiagnosticPolicy.shouldLog(
                isInteractionActive: true,
                isBoundaryTransaction: true,
                isPlaying: false,
                selectionSyncPolicy: "deferred_global_canvas_overview"
            )
        )
        #expect(
            PlaybackActiveSubtitleSyncDiagnosticPolicy.shouldLog(
                isInteractionActive: false,
                isBoundaryTransaction: true,
                isPlaying: false,
                selectionSyncPolicy: "deferred_global_canvas_overview"
            )
        )

        let model = ContentViewModel(previewMode: false)
        model.isTimelineNavigationSubtitleSelectionDeferralActive = true
        #expect(
            !model.shouldLogPlaybackActiveSubtitleSync(
                isBoundaryTransaction: true,
                selectionSyncPolicy: "deferred_global_canvas_overview"
            )
        )
    }

    /// Owner (2026-07-29): a silence row highlights like any other row, so a
    /// playhead resting inside one resolves to the silence row id (the caption
    /// PREVIEW text stays empty — silence has no text to show).
    @Test func playbackFrameDrivesActiveSubtitleAndHighlightsSilenceGaps() {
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
        let expectedGapID = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001
                && abs(segment.end - 2.0) < 0.0001
        }?.id

        model.scrubTimelineNavigation(
            toFrame: 15,
            finished: false,
            bypassesVADSnapping: true
        )
        #expect(model.activeSubtitleID == first.id)
        #expect(model.activeSubtitleText == "First")

        model.scrubTimelineNavigation(
            toFrame: 45,
            finished: false,
            bypassesVADSnapping: true
        )
        #expect(expectedGapID != nil)
        #expect(model.activeSubtitleID == expectedGapID)
        #expect(model.activeSubtitleText == "")

        model.scrubTimelineNavigation(
            toFrame: 75,
            finished: false,
            bypassesVADSnapping: true
        )
        #expect(model.activeSubtitleID == second.id)
        #expect(model.activeSubtitleText == "Second")
    }

    @Test func playbackBeforeDelayedFirstSubtitleKeepsActivePreviewEmpty() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "delayed-first-subtitle.mp4"
        )
        model.subtitles = [first]
        model.selectedSubtitleID = first.id
        model.isPlaying = true

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15)
        let leadingGapID = model.timelineSubtitles.first { $0.isGap && $0.start == 0.0 }?.id
        #expect(model.activeSubtitleID == leadingGapID)
        #expect(model.activeSubtitleText == "")

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 30) == true)
        #expect(model.activeSubtitleID == first.id)
        #expect(model.activeSubtitleText == "First")
    }

    @Test func timelineNavigationKeepsRootSelectionStableUntilRelease() {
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

        #expect(model.videoState.currentFrame == 0)
        #expect(model.silentVideoState.currentFrame == 135)
        #expect(model.selectedSubtitleID == nil)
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
        #expect(model.playbackTimelineCacheSnapshot != nil)
        model.playbackTimelineCacheSnapshot = nil
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 16) == false)
        #expect(model.playbackTimelineCacheSnapshot == nil)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 17) == false)
        #expect(model.playbackTimelineCacheSnapshot == nil)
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
        #expect(model.playbackSyncDiagnostics.activeSubtitleProjectionReuseCount == 0)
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
        let fullRebuildsBeforeCommit = model.timelineCacheFullRebuildTotalCount

        model.subtitles = [first, second]

        #expect(model.playbackTimelineCacheSnapshot == initialSnapshot)
        // The commit advances the source revision, so a cache that survived it
        // MUST carry the new fingerprint — the old one would only mean the next
        // read rebuilds. What the deferral has to prove is that no full
        // O(document) rebuild ran: `publishCommittedSubtitlePresentation` reads
        // `timelineDerivedState()` from this same didSet, so a cache left on
        // the stale revision pays that rebuild while the C129 counters still
        // report it as deferred.
        #expect(model.timelineCacheFullRebuildTotalCount == fullRebuildsBeforeCommit)
        #expect(
            model.timelineCache?.replacingSignature(initialSnapshot.signature)
                == initialSnapshot
        )
        #expect(model.playbackHasDeferredTimelineCacheInvalidation == true)
        #expect(model.playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount == 1)
        #expect(model.playbackHasDeferredPlayheadSnapCandidateRefresh == true)
        #expect(model.playbackSyncDiagnostics.deferredPlayheadSnapCandidateRefreshCount == 1)
        #expect(model.playheadSnapCandidateCache != nil)

        model.scrubTimelineNavigation(toFrame: 35, finished: false)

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
        #expect(model.playbackSyncDiagnostics.activeSubtitleProjectionReuseCount == 0)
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
        #expect(boundaryFields["c127_active_subtitle_sync_diagnostic_payload"] == .string("compact"))
        #expect(boundaryFields["c108_boundary_crossing_index"] == .int(1))
        #expect(boundaryFields["c108_previous_index"] == .int(1))
        #expect(boundaryFields["c108_next_index"] == .int(2))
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

    @Test func playbackSelectionDefersDuringPlaybackAndFlushesOnStop() {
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

            #expect(model.selectedSubtitleID == second.id)
            #expect(model.pendingPlaybackSelectionSyncID == nil)
            #expect(publishedIDs == [second.id])
            #expect(flushEvents.count == 1)
            #expect(flushEvents.first?["reason"] == .string("playback_stopped"))
        }
    }

    @Test func playbackStopPublishesCommittedFrameAndSelectionBeforeStoppedState() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.subtitles = [first, second]
        model.videoState = VideoPresentationState(
            currentTime: 0.5,
            duration: 4,
            currentFrame: 15,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-stop-order.mp4"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 1.5,
            duration: 4,
            currentFrame: 45,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-stop-order.mp4"
        )
        model.selectedSubtitleID = first.id
        model.pendingPlaybackSelectionSyncID = second.id
        model.isPlaying = true

        var observedStoppedFrame: Int?
        var observedStoppedSelection: UUID?
        let cancellable = model.$isPlaying
            .dropFirst()
            .sink { playing in
                guard !playing else { return }
                observedStoppedFrame = model.videoState.currentFrame
                observedStoppedSelection = model.selectedSubtitleID
            }

        model.setPlaybackActive(false)

        withExtendedLifetime(cancellable) {
            #expect(observedStoppedFrame == 45)
            #expect(observedStoppedSelection == second.id)
            #expect(model.videoState.currentFrame == 45)
            #expect(model.selectedSubtitleID == second.id)
        }
    }

    @Test func timelineInteractionAnchorUsesLivePlaybackFrameBeforePausing() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 30,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-touch-anchor.mp4"
        )
        model.silentVideoState = VideoPresentationState(
            currentTime: 2.5,
            duration: 4,
            currentFrame: 75,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "playback-touch-anchor.mp4"
        )
        model.isPlaying = true
        var publishedFrames: [Int] = []
        let cancellable = model.playTimePublisher
            .sink { publishedFrames.append($0.currentFrame) }

        #expect(model.timelineInteractionAnchorFrame() == 75)

        model.pausePlaybackForTimelineInteraction()

        withExtendedLifetime(cancellable) {
            #expect(model.isPlaying == false)
            #expect(model.videoState.currentFrame == 75)
            #expect(model.timelineInteractionAnchorFrame() == 75)
            #expect(publishedFrames.last == 75)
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
            #expect(publishedPositions.last?.currentFrame == 75)
            #expect(model.playbackSyncDiagnostics.positionPublishCount == 1)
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
        #expect(model.selectedSubtitleID == nil)
        #expect(model.pendingPlaybackSelectionSyncID == nil)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75) == true)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.pendingPlaybackSelectionSyncID == first.id)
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
        #expect(model.playbackSyncDiagnostics.activeSubtitleProjectionReuseCount == 0)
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

    @Test func trackpadViewportFocusMovesEditorSelectionAndPreservesNavigatedPlayhead() {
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

        #expect(model.videoState.currentFrame == 135)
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

    @Test func nextBoundaryJumpVisitsNearestSubtitleEndAndClearsGapSelection() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0.5,
            duration: 4,
            currentFrame: 15,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary-jump-next.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id

        let expectedGapID = model.timelineSubtitles.first { segment in
            segment.isGap && abs(segment.start - 1.0) < 0.0001
                && abs(segment.end - 2.0) < 0.0001
        }?.id

        model.jumpToNextBoundary()

        #expect(model.videoState.currentFrame == 30)
        // Gaps still carry no EDITABLE row, so the boundary jump clears the
        // selection. The silence row does highlight though (owner 2026-07-29):
        // the active id is the row under the playhead.
        #expect(model.selectedSubtitleID == nil)
        #expect(model.activeSubtitleID == expectedGapID)
        #expect(model.selectedSubtitleID != first.id)
    }

    @Test func previousBoundaryJumpVisitsNearestSubtitleStartAndKeepsRightSelection() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 64.0 / 30.0,
            duration: 4,
            currentFrame: 64,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary-jump-previous.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = second.id

        model.jumpToPreviousBoundary()

        #expect(model.videoState.currentFrame == 60)
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.activeSubtitleID == second.id)
    }

    @Test func boundaryJumpSelectionSyncClearsStaleLeftSelectionAndPendingDeferral() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 2.0,
            duration: 4,
            currentFrame: 60,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary-jump-sync.mp4"
        )
        model.subtitles = [first, second]
        // Stale editing selection on the left segment plus a pending deferred
        // playback sync — both must be resolved onto the right (active) segment.
        model.selectedSubtitleID = first.id
        model.pendingPlaybackSelectionSyncID = first.id

        model.syncEditorSelectionAfterBoundaryJump()

        #expect(model.selectedSubtitleID == second.id)
        #expect(model.pendingPlaybackSelectionSyncID == nil)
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

        model.scrubTimelineNavigation(
            toFrame: 45,
            finished: true,
            avoidEdgeSubtitleSelection: true,
            bypassesVADSnapping: true
        )
        #expect(model.videoState.currentFrame == 45)
        #expect(model.selectedSubtitleID == first.id)

        model.beginSubtitleSegmentMove(segmentID: second.id)
        model.finishSubtitleSegmentMove(segmentID: second.id, targetStartFrame: 180)
        let movedSecond = model.subtitles.first(where: { $0.id == second.id })
        #expect(movedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).lowerBound } == 150)
        #expect(movedSecond.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 210)

        model.adjustSubtitleBoundary(segmentID: first.id, edge: .end, targetFrame: 75)
        let adjustedFirst = model.subtitles.first(where: { $0.id == first.id })
        #expect(adjustedFirst.map { FrameClockSync.segmentFrameRange(for: $0, fps: 30).upperBound } == 75)

        let subtitleCountBeforeGapAdd = model.subtitles.count
        let gap = model.timelineSubtitles.first { gapCandidate in
            guard gapCandidate.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: gapCandidate, fps: 30)
            return range.lowerBound == 75 && range.upperBound == 90
        }
        #expect(gap != nil)
        var createdSubtitleID: UUID?
        if let gap {
            #expect(model.addSubtitleFromSilenceSegment(gap) == gap.id)
            createdSubtitleID = model.addSubtitleFromSilenceSegment(gap.updatingText("입력"))
        }

        #expect(createdSubtitleID != nil)
        #expect(model.subtitles.count == subtitleCountBeforeGapAdd)
        #expect(model.subtitles.contains { $0.id == createdSubtitleID && !$0.isGap })
        #expect(model.canUndoSubtitleEdit == true)
    }

    // MARK: - Edit-session playback selection follow (owner: 재생 중 하이라이트 즉시 전환)

    @Test func editModePlaybackSelectionHandsOffImmediatelyAtBoundary() {
        var syncedEvents: [[String: AutomationLogValue]] = []
        var handoffEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "playback_active_subtitle_synced" {
                syncedEvents.append(fields)
            }
            if event == "edit_mode_highlight_handoff" {
                handoffEvents.append(fields)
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
            sourceName: "edit-follow-boundary.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        model.isPlaying = true
        model.playbackEditingSessionSelectionFollowActive = true
        var publishedIDs: [UUID?] = []
        let cancellable = model.$selectedSubtitleID
            .dropFirst()
            .sink { publishedIDs.append($0) }

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 45) == true)

        withExtendedLifetime(cancellable) {
            // PLB928R249: the highlight hands off at the boundary tick through
            // the visual bus (active ID + edit-follow target). The root
            // selection is released once and the live target stays pending
            // until the playback-stop flush, so no per-boundary root publish.
            #expect(model.selectedSubtitleID == nil)
            #expect(model.pendingPlaybackSelectionSyncID == second.id)
            #expect(model.playbackSelectionSyncReferenceID == second.id)
            #expect(model.activeSubtitleID == second.id)
            #expect(publishedIDs == [nil])
            #expect(syncedEvents.last?["c107b_selection_sync_policy"] == .string("deferred_edit_follow"))
            #expect(syncedEvents.last?["c107b_selected_subtitle_publish_deferred"] == .bool(true))
            #expect(handoffEvents.count == 1)
            #expect(handoffEvents.first?["handoff_action"] == .string("moved"))
            #expect(handoffEvents.first?["previous_selected_id_present"] == .bool(true))
            #expect(handoffEvents.first?["previous_selected_id"] == .string(first.id.uuidString))
            #expect(handoffEvents.first?["next_active_id_present"] == .bool(true))
            #expect(handoffEvents.first?["next_active_id"] == .string(second.id.uuidString))
            #expect(handoffEvents.first?["keyboard_visible"] == .bool(true))
            #expect(handoffEvents.first?["boundary_frame"] == .int(30))
            // Frame 45 observed the frame-30 boundary: 15 frames at 30 fps.
            #expect(handoffEvents.first?["elapsed_ms"] == .double(500))
            #expect(handoffEvents.first?["selection_sync_policy"] == .string("deferred_edit_follow"))
        }

        // The stop flush commits exactly the target the bus carried.
        model.silentVideoState = model.videoState
        model.silentVideoState.currentFrame = 45
        model.flushDeferredPlaybackSelectionSyncIfNeeded(reason: "test_stop")
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.pendingPlaybackSelectionSyncID == nil)
    }

    @Test func editModePlaybackBoundaryBusTransactionCarriesEditingFollowTarget() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "edit-follow-bus.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        model.isPlaying = true
        model.playbackEditingSessionSelectionFollowActive = true
        var transactions: [PlaybackActiveSubtitleVisualTransaction] = []
        let cancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .sink { transactions.append($0) }

        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15)
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 45)

        withExtendedLifetime(cancellable) {
            let boundary = transactions.last { $0.carriesEditingFollowSelection }
            #expect(boundary?.activeSubtitleID == second.id)
            #expect(boundary?.editingFollowSelectionID == second.id)
            #expect(boundary?.editingFollowReleasedSelectionID == first.id)
        }
    }

    @Test func editModePlaybackSelectionClearsInGapAndReacquiresNextSubtitleImmediately() {
        var handoffEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "edit_mode_highlight_handoff" {
                handoffEvents.append(fields)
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
            sourceName: "edit-follow-gap.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        model.isPlaying = true
        model.playbackEditingSessionSelectionFollowActive = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 45) == true)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.pendingPlaybackSelectionSyncID == nil)

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 75) == true)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.pendingPlaybackSelectionSyncID == second.id)
        #expect(handoffEvents.count == 2)
        #expect(handoffEvents.first?["handoff_action"] == .string("cleared"))
        #expect(handoffEvents.first?["next_active_id_present"] == .bool(true))
        #expect(handoffEvents.last?["handoff_action"] == .string("moved"))
        #expect(handoffEvents.last?["next_active_id"] == .string(second.id.uuidString))
    }

    @Test func editModePlaybackSelectionFollowKeepsSelectionAndActiveSubtitleAligned() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        let third = SubtitleSegment(index: 3, start: 2, end: 3, text: "Third")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "edit-follow-sweep.mp4"
        )
        model.subtitles = [first, second, third]
        model.isPlaying = true
        model.playbackEditingSessionSelectionFollowActive = true
        var publishedIDs: [UUID?] = []
        let cancellable = model.$selectedSubtitleID
            .dropFirst()
            .sink { publishedIDs.append($0) }

        for frame in stride(from: 0, through: 85, by: 5) {
            _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: frame)
            // 아주 빠르고 정확하게: at every tick the live selection target
            // and the editor's active row (activeSubtitleID) must reference
            // the same segment.
            #expect(model.playbackSelectionSyncReferenceID == model.activeSubtitleID)
        }

        withExtendedLifetime(cancellable) {
            // PLB928R249: the first (non-boundary) entry commits once, the
            // first boundary releases once; later boundaries publish nothing
            // at the root.
            #expect(publishedIDs == [first.id, nil])
        }
    }

    @Test func editModePlaybackSelectionFollowStillHonorsArmedOverrideUntilPlaybackReachesIt() {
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
            sourceName: "edit-follow-override.mp4"
        )
        model.subtitles = [first, second]
        model.isPlaying = true
        model.playbackEditingSessionSelectionFollowActive = true
        model.selectedSubtitleID = second.id
        model.armPlaybackSelectionOverride(for: second.id, expectedFrameRange: 60...90)

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)

        // A just-selected editing row stays selected until playback actually
        // reaches it (stale-callback guard), even in edit-session follow mode.
        #expect(model.selectedSubtitleID == second.id)
        #expect(model.pendingPlaybackSelectionSyncID == nil)
    }

    @Test func nonEditPlaybackKeepsDeferralAndEmitsNoHighlightHandoffDiagnostics() {
        var handoffEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "edit_mode_highlight_handoff" {
                handoffEvents.append(fields)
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
            sourceName: "normal-playback-deferral.mp4"
        )
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        model.isPlaying = true

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15) == true)
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 45) == true)

        // C107b pinned contract: without an edit session the boundary crossing
        // stays deferred and the handoff diagnostic stays silent.
        #expect(model.selectedSubtitleID == first.id)
        #expect(model.pendingPlaybackSelectionSyncID == second.id)
        #expect(handoffEvents.isEmpty)
    }

    @Test func togglePlaybackPreservingEditingArmsSelectionFollowAndPauseClearsIt() {
        let model = ContentViewModel(previewMode: false)
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/playback-edit-follow.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "playback-edit-follow",
            displayName: "Playback Edit Follow.mov",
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
            sourceName: "Playback Edit Follow.mov"
        )

        model.togglePlayback(preservingSelectionForEditing: true)

        #expect(model.isPlaying == true)
        #expect(model.playbackEditingSessionSelectionFollowActive == true)
        #expect(model.selectedSubtitleID == segment.id)

        model.togglePlayback(preservingSelectionForEditing: true)

        #expect(model.isPlaying == false)
        #expect(model.playbackEditingSessionSelectionFollowActive == false)

        // A normal (non-editing) start must not arm the follow mode.
        model.togglePlayback()

        #expect(model.isPlaying == true)
        #expect(model.playbackEditingSessionSelectionFollowActive == false)
    }

    @Test func clipSelectionStaysStableDuringPlaybackThenFollowsStoppedPlayheadAndScrub() {
        let model = ContentViewModel(previewMode: false)
        let first = makeNLESaveClip(
            id: "clip_1",
            order: 0,
            sourcePath: "/tmp/clip_1.mov",
            startFrame: 0,
            endFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100,
            sourceMediaFrameCount: 100
        )
        let second = makeNLESaveClip(
            id: "clip_2",
            order: 1,
            sourcePath: "/tmp/clip_2.mov",
            startFrame: 100,
            endFrame: 200,
            sourceStartFrame: 0,
            sourceEndFrame: 100,
            sourceMediaFrameCount: 100
        )
        model.nleTimelineClips = [first, second]
        model.selectedNLEClipID = first.id
        model.isPlaying = true

        #expect(model.syncSelectedNLEClipWithPlayhead(120) == false)
        #expect(model.selectedNLEClipID == first.id)
        #expect(model.syncSelectedNLEClipWithPlayhead(150) == false)

        model.isPlaying = false
        #expect(model.syncSelectedNLEClipAfterPlaybackStop(120, reason: "test") == true)
        #expect(model.selectedNLEClipID == second.id)
        #expect(model.syncSelectedNLEClipWithPlayhead(20) == true)
        #expect(model.selectedNLEClipID == first.id)
    }

    @Test func timelineScrubPreviewDefersRootClipSelectionUntilRelease() {
        let model = ContentViewModel(previewMode: false)
        let first = makeNLESaveClip(
            id: "clip_1",
            order: 0,
            sourcePath: "/tmp/clip_1.mov",
            startFrame: 0,
            endFrame: 100,
            sourceStartFrame: 0,
            sourceEndFrame: 100,
            sourceMediaFrameCount: 100
        )
        let second = makeNLESaveClip(
            id: "clip_2",
            order: 1,
            sourcePath: "/tmp/clip_2.mov",
            startFrame: 100,
            endFrame: 200,
            sourceStartFrame: 0,
            sourceEndFrame: 100,
            sourceMediaFrameCount: 100
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 200.0 / 30.0,
            currentFrame: 0,
            totalFrames: 200,
            fps: 30,
            resolution: .zero,
            sourceName: "scrub-selection.mov"
        )
        model.silentVideoState = model.videoState
        model.nleTimelineClips = [first, second]
        model.selectedNLEClipID = first.id
        model.activeTimelineScrubPreviewFrame = 120

        model.previewTimelinePosition(toFrame: 120)

        #expect(model.selectedNLEClipID == first.id)
        #expect(model.nleLastPlaybackClipDiagnosticID == nil)

        model.activeTimelineScrubPreviewFrame = nil
        model.previewTimelinePosition(toFrame: 120)

        #expect(model.selectedNLEClipID == second.id)
        #expect(model.nleLastPlaybackClipDiagnosticID == second.id)
    }

    /// 658 device evidence: with 730 legacy-recognized subtitles the post-STT
    /// playback heartbeat failed at p95 103.37 ms / max 178.55 ms, while the
    /// same media/model with 3 subtitles passed at p95 17.82 ms. The steady
    /// per-tick path must therefore stay independent of the subtitle count:
    /// one snapshot is built when playback arms, and every following tick
    /// resolves the active row through the boundary snapshot instead of
    /// rebuilding the O(n) timeline cache.
    @Test func densePlaybackTicksNeverRebuildTheFullTimelineCache() {
        let model = ContentViewModel(previewMode: false)
        let subtitleCount = 760
        let fps = 30.0
        var segments: [SubtitleSegment] = []
        segments.reserveCapacity(subtitleCount)
        for index in 0..<subtitleCount {
            let start = Double(index) * 2.0
            segments.append(
                SubtitleSegment(
                    index: index + 1,
                    start: start,
                    end: start + 1.5,
                    text: "dense row \(index + 1)"
                )
            )
        }
        let duration = Double(subtitleCount) * 2.0 + 2.0
        let totalFrames = Int((duration * fps).rounded())
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: duration,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "dense-post-stt-playback.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = segments
        model.setPlaybackActive(true)
        // The post-STT prewarm installs exactly one playback snapshot before
        // the first tick; everything after it must reuse that snapshot.
        _ = model.playbackTimelineStateForActiveSubtitleSync()
        model.betaDeviceTimelineFullRebuildCount = 0
        model.playbackSyncDiagnostics.boundarySnapshotHitCount = 0
        model.playbackSyncDiagnostics.boundarySnapshotMissCount = 0
        model.playbackSyncDiagnostics.boundarySnapshotLookupMSMax = 0

        var tickCount = 0
        for frame in stride(from: 0, to: totalFrames, by: 11) {
            _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: frame)
            tickCount += 1
        }

        #expect(tickCount > 1_000)
        #expect(model.betaDeviceTimelineFullRebuildCount == 0)
        #expect(model.playbackTimelineCacheSnapshot != nil)
        #expect(model.playbackSyncDiagnostics.boundarySnapshotMissCount == 0)
        #expect(model.playbackSyncDiagnostics.boundarySnapshotHitCount > 0)
        // Per-tick active-row resolution is a binary search over the boundary
        // snapshot: microseconds on 760 rows. The ceiling is deliberately
        // generous so it fails only on a return to an O(n) scan.
        #expect(model.playbackSyncDiagnostics.boundarySnapshotLookupMSMax < 5.0)

        // Mutation guard: the rebuild counter above is only meaningful because
        // a genuinely invalidated snapshot still costs one full rebuild.
        model.playbackTimelineCacheSnapshot = nil
        model.timelineCache = nil
        _ = model.playbackTimelineStateForActiveSubtitleSync()
        #expect(model.betaDeviceTimelineFullRebuildCount == 1)
    }

    @Test func scrubReleaseIntoTrailingSilenceGapFocusesTrailingGapNotPrecedingSubtitle() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4.0,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "trailing-gap-focus.mp4"
        )
        model.subtitles = [first, second]
        let trailingGapID = model.timelineSubtitles.last(where: { $0.isGap })?.id
        #expect(trailingGapID != nil)

        model.scrubTimelineNavigation(toFrame: 115, finished: true, bypassesVADSnapping: true)
        #expect(model.selectedSubtitleID == trailingGapID)
        #expect(model.activeSubtitleID == trailingGapID)
        #expect(model.activeSubtitleText == "")

        model.selectedSubtitleID = nil
        #expect(model.activeSubtitleID == trailingGapID)
        #expect(model.activeSubtitleText == "")

        model.videoState = TimelinePlayerSync.synchronizedTimelineState(
            from: model.videoState,
            targetFrame: 75
        )
        model.selectedSubtitleID = second.id
        model.jumpToNextBoundary()
        #expect(model.videoState.currentFrame == 90)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.activeSubtitleID == trailingGapID)
        #expect(model.activeSubtitleText == "")
    }
}
