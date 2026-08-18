import Combine
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// D3 — 30-minute / 1000-subtitle global-canvas overview drag root-selection
/// fan-out (adapted from PR20 `bf078a8e5` for the current retained-playhead
/// source).
///
/// During an intermediate global-canvas overview drag tick
/// (`usesGlobalCanvasOverviewSeekThrottle == true`, `finished == false`) the
/// playhead crosses hundreds of subtitle and NLE-clip boundaries.
/// `scrubTimelineNavigation → previewTimelinePosition` (and any throttled
/// `seek`) previously published root `@Published selectedSubtitleID` and
/// `selectedNLEClipID` on every crossing, invalidating the whole editor tree.
/// The bounded fix suppresses BOTH root selection publishes for the duration of
/// each intermediate overview tick while the leaf playhead
/// (`playTimePublisher`) and `PlaybackActiveSubtitleVisualTransactionBus` keep
/// tracking every input, then publishes each final selection at most once on
/// release. Detailed navigation applies the same optimization to subtitle and
/// clip crossings; retained leaf surfaces derive their live selection from the
/// shared project frame so trim/edit chrome still follows the containing clip.
@Suite(.serialized)
@MainActor
struct GlobalCanvasOverviewSelectionDeferralTests {

    // MARK: - Core contract

    @Test func intermediateOverviewDragDefersRootSelectionAndKeepsLeafLive() {
        let fixture = makeFixture(sourceName: "d3-overview-defer.mp4")
        let model = fixture.model

        var subtitlePublishes = 0
        var clipPublishes = 0
        var leafFrames: [Int] = []
        let subtitleCancellable = model.$selectedSubtitleID.dropFirst().sink { _ in subtitlePublishes += 1 }
        let clipCancellable = model.$selectedNLEClipID.dropFirst().sink { _ in clipPublishes += 1 }
        let leafCancellable = model.playTimePublisher.sink { leafFrames.append($0.currentFrame) }

        // 36 intermediate overview ticks crossing many subtitle + clip boundaries,
        // mirroring the D3 device harness (bypassesVADSnapping + overview throttle).
        let targets = overviewDragFrames(count: 36)
        for target in targets {
            model.scrubTimelineNavigation(
                toFrame: target,
                finished: false,
                timelineIsExpanded: true,
                bypassesVADSnapping: true,
                usesGlobalCanvasOverviewSeekThrottle: true
            )
        }

        withExtendedLifetime((subtitleCancellable, clipCancellable, leafCancellable)) {
            // Root selection publishes 0/0 across all intermediate ticks.
            #expect(subtitlePublishes == 0)
            #expect(clipPublishes == 0)
            // The gate actually suppressed real pending publishes (not a no-op):
            // the same drag on the detailed path publishes selection live.
            #expect(model.editingLatencyOverviewDeferredSelectionSuppressedCount > 0)
            #expect(model.editingLatencySelectedSubtitlePublishCount == 0)
            #expect(model.editingLatencySelectedNLEClipPublishCount == 0)
            // Leaf playhead tracked every distinct input.
            #expect(leafFrames == targets)
            // Root video state stayed frozen; the live mirror followed the finger.
            #expect(model.videoState.currentFrame == 0)
            #expect(model.silentVideoState.currentFrame == targets.last!)
            // No cross-tick pending selection state armed.
            #expect(model.isDeferringGlobalCanvasOverviewSelectionPublication == false)
        }
    }

    @Test func overviewReleasePublishesFinalSelectionExactlyOnce() {
        let fixture = makeFixture(sourceName: "d3-overview-release.mp4")
        let model = fixture.model
        // Release lands inside a known subtitle and a known clip.
        let releaseSegment = fixture.subtitles[10]
        let releaseFrame = FrameClockSync.frame(for: releaseSegment.start + 0.2, fps: 30, mode: .nearest)
        let expectedClipID = model.syncedNLEClipID(at: releaseFrame)
        #expect(expectedClipID != nil)

        // Drive a few intermediate ticks first (all deferred), then release.
        for target in overviewDragFrames(count: 12) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }

        var subtitleValues: [UUID?] = []
        var clipValues: [String?] = []
        let subtitleCancellable = model.$selectedSubtitleID.dropFirst().sink { subtitleValues.append($0) }
        let clipCancellable = model.$selectedNLEClipID.dropFirst().sink { clipValues.append($0) }

        model.scrubTimelineNavigation(
            toFrame: releaseFrame,
            finished: true,
            timelineIsExpanded: true,
            bypassesVADSnapping: true,
            usesGlobalCanvasOverviewSeekThrottle: true
        )

        withExtendedLifetime((subtitleCancellable, clipCancellable)) {
            // Each root selection publishes at most once on release, with the
            // exact final value for the release frame.
            #expect(subtitleValues.count <= 1)
            #expect(clipValues.count <= 1)
            #expect(model.selectedSubtitleID == releaseSegment.id)
            #expect(model.selectedNLEClipID == expectedClipID)
            // Release commits the exact final root video frame.
            #expect(model.videoState.currentFrame == releaseFrame)
        }
    }

    // MARK: - Non-regression: detailed navigation defers root selection

    @Test func detailedNavigationScrubDefersRootSelectionAndKeepsLeafSelectionLive() {
        let fixture = makeFixture(sourceName: "d2-detailed-live.mp4")
        let model = fixture.model

        var subtitlePublishes = 0
        var clipPublishes = 0
        var visualTransactions: [PlaybackActiveSubtitleVisualTransaction] = []
        let subtitleCancellable = model.$selectedSubtitleID.dropFirst().sink { _ in subtitlePublishes += 1 }
        let clipCancellable = model.$selectedNLEClipID.dropFirst().sink { _ in clipPublishes += 1 }
        let visualCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .filter { $0.sourceName == model.silentVideoState.sourceName }
            .sink { visualTransactions.append($0) }

        // Same crossing drag WITHOUT the overview throttle: detailed navigation
        // keeps both roots stable while publishing the exact changing subtitle
        // to the video overlay, timeline lane and subtitle editor leaf surfaces.
        // The retained clip host reads the same project frame directly, so its
        // edit/trim chrome stays live without root SwiftUI invalidation.
        for target in overviewDragFrames(count: 36) {
            model.scrubTimelineNavigation(
                toFrame: target,
                finished: false,
                timelineIsExpanded: true,
                bypassesVADSnapping: true,
                usesGlobalCanvasOverviewSeekThrottle: false
            )
        }

        withExtendedLifetime((subtitleCancellable, clipCancellable, visualCancellable)) {
            #expect(subtitlePublishes == 0)
            #expect(clipPublishes == 0)
            #expect(model.editingLatencyOverviewDeferredSelectionSuppressedCount > 0)
            #expect(!visualTransactions.isEmpty)
            #expect(
                visualTransactions.allSatisfy {
                    $0.presentationSource == .timelineTrackpad && !$0.isFinal
                }
            )
            #expect(visualTransactions.contains { $0.activeSubtitleID != nil })
        }
    }

    // MARK: - Edge cases

    @Test func cancelWithoutReleasePublishesNoSelectionAndLeavesFlagClear() {
        let fixture = makeFixture(sourceName: "d3-cancel.mp4")
        let model = fixture.model
        let initialSubtitle = model.selectedSubtitleID
        let initialClip = model.selectedNLEClipID

        var subtitlePublishes = 0
        var clipPublishes = 0
        let subtitleCancellable = model.$selectedSubtitleID.dropFirst().sink { _ in subtitlePublishes += 1 }
        let clipCancellable = model.$selectedNLEClipID.dropFirst().sink { _ in clipPublishes += 1 }

        // Intermediate ticks then the gesture is cancelled (no `finished` tick).
        for target in overviewDragFrames(count: 20) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }

        withExtendedLifetime((subtitleCancellable, clipCancellable)) {
            // Deferred-until-release: a cancelled overview drag never mutates root
            // selection, and no cross-tick pending state lingers.
            #expect(subtitlePublishes == 0)
            #expect(clipPublishes == 0)
            #expect(model.selectedSubtitleID == initialSubtitle)
            #expect(model.selectedNLEClipID == initialClip)
            #expect(model.isDeferringGlobalCanvasOverviewSelectionPublication == false)
            #expect(model.pendingPlaybackSelectionSyncID == nil)
        }
    }

    @Test func singleClipTimelineNeverPublishesClipSelectionDuringOverview() {
        let fixture = makeFixture(sourceName: "d3-single-clip.mp4", clipCount: 1)
        let model = fixture.model
        #expect(model.nleTimelineClips.count == 1)

        var clipPublishes = 0
        let clipCancellable = model.$selectedNLEClipID.dropFirst().sink { _ in clipPublishes += 1 }

        for target in overviewDragFrames(count: 24) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }
        model.scrubTimelineNavigation(
            toFrame: overviewDragFrames(count: 24).last!, finished: true, timelineIsExpanded: true,
            bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
        )

        withExtendedLifetime(clipCancellable) {
            // A single-clip timeline has no clip selection to sync at all.
            #expect(clipPublishes == 0)
            #expect(model.selectedNLEClipID == nil)
        }
    }

    @Test func overviewReleaseIntoGapResolvesFinalSubtitleAndClipExactly() {
        let fixture = makeFixture(sourceName: "d3-release-gap.mp4")
        let model = fixture.model
        // A frame between two subtitles (in the constructed inter-cue gap).
        let before = fixture.subtitles[8]
        let after = fixture.subtitles[9]
        let gapMidSeconds = (before.end + after.start) / 2
        let gapFrame = FrameClockSync.frame(for: gapMidSeconds, fps: 30, mode: .nearest)
        let expectedClipID = model.syncedNLEClipID(at: gapFrame)

        for target in overviewDragFrames(count: 12) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }
        model.scrubTimelineNavigation(
            toFrame: gapFrame, finished: true, timelineIsExpanded: true,
            bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
        )

        // The final clip resolves through the single clip-sync writer exactly.
        #expect(model.selectedNLEClipID == expectedClipID)
        #expect(model.videoState.currentFrame == gapFrame)
    }

    // MARK: - Single-release root video-state publish (D3 req #3)

    /// A settled paused-seek time-observer update re-reports the exact frame the
    /// scrub release already committed. The equality guard in
    /// `applyPlaybackTickState` must elide that same-frame write so a release
    /// commits at most one root video-state publish (device root_publish_count
    /// == 2 → 1). A genuinely new paused frame still publishes.
    @Test func settledSameFramePausedTickDoesNotRepublishRootVideoState() {
        let fixture = makeFixture(sourceName: "d3-single-release.mp4")
        let model = fixture.model
        let committedFrame = 600
        let committed = TimelinePlayerSync.synchronizedTimelineState(
            from: model.videoState,
            targetFrame: committedFrame
        )
        model.videoState = committed
        #expect(model.videoState.currentFrame == committedFrame)

        var rootPublishes = 0
        let cancellable = model.$videoState.dropFirst().sink { _ in rootPublishes += 1 }

        withExtendedLifetime(cancellable) {
            // Settled same-frame observer tick: no new root publish.
            model.applyPlaybackTickState(committed)
            #expect(rootPublishes == 0)
            #expect(model.videoState.currentFrame == committedFrame)

            // A genuinely different paused frame still publishes exactly once.
            let moved = TimelinePlayerSync.synchronizedTimelineState(
                from: model.videoState,
                targetFrame: committedFrame + 30
            )
            model.applyPlaybackTickState(moved)
            #expect(rootPublishes == 1)
            #expect(model.videoState.currentFrame == committedFrame + 30)
        }
    }

    /// End-to-end: a single overview release commits the root video state exactly
    /// once (the DEBUG per-scale device counter must stay <= 1).
    @Test func overviewReleaseCommitsRootVideoStateAtMostOnce() {
        let fixture = makeFixture(sourceName: "d3-release-once.mp4")
        let model = fixture.model
        let releaseFrame = FrameClockSync.frame(
            for: fixture.subtitles[6].start + 0.2, fps: 30, mode: .nearest
        )

        for target in overviewDragFrames(count: 18) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }

        model.editingLatencyVideoStatePublishCount = 0
        model.scrubTimelineNavigation(
            toFrame: releaseFrame, finished: true, timelineIsExpanded: true,
            bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
        )
        #expect(model.editingLatencyVideoStatePublishCount <= 1)
        #expect(model.videoState.currentFrame == releaseFrame)
    }

    // MARK: - Delayed asynchronous callbacks (rev428)

    /// The synchronous `defer` only spans the `scrubTimelineNavigation` call
    /// stack. A periodic time-observer / settled-seek callback lands *after* it
    /// clears (`syncPlaybackState → applyPlaybackTickState →
    /// publishLivePlaybackPosition / syncPlaybackActiveSubtitleIfNeeded`). While
    /// the overview preview gesture is still active these delayed callbacks must
    /// stay deferred too, or the root selection republishes 1–3 times mid-drag.
    @Test func delayedAsyncCallbackDuringOverviewGestureStaysDeferred() {
        let fixture = makeFixture(sourceName: "d3-async-defer.mp4")
        let model = fixture.model

        // Drive intermediate overview ticks. After the last synchronous call
        // returns the per-call flag is cleared but the gesture-persistent flag
        // stays armed while a live preview frame exists.
        for target in overviewDragFrames(count: 18) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }
        #expect(model.isDeferringGlobalCanvasOverviewSelectionPublication == false)
        #expect(model.isGlobalCanvasOverviewSelectionDeferralActive == true)
        #expect(model.activeTimelineScrubPreviewFrame != nil)
        #expect(model.shouldDeferGlobalCanvasOverviewSelectionPublication == true)

        var subtitlePublishes = 0
        var clipPublishes = 0
        let subtitleCancellable = model.$selectedSubtitleID.dropFirst().sink { _ in subtitlePublishes += 1 }
        let clipCancellable = model.$selectedNLEClipID.dropFirst().sink { _ in clipPublishes += 1 }
        let suppressedBefore = model.editingLatencyOverviewDeferredSelectionSuppressedCount

        // Simulate delayed async callbacks (the periodic time-observer sinks)
        // landing on new subtitle + clip frames while the gesture is still active.
        for i in [12, 20, 26] {
            let lateFrame = FrameClockSync.frame(
                for: fixture.subtitles[i].start + 0.1, fps: 30, mode: .nearest
            )
            let lateState = TimelinePlayerSync.synchronizedTimelineState(
                from: model.silentVideoState, targetFrame: lateFrame
            )
            _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: lateFrame)
            model.publishLivePlaybackPosition(lateState, reason: "timeline_scrub_tick")
        }

        withExtendedLifetime((subtitleCancellable, clipCancellable)) {
            // No root selection publish from the delayed callbacks.
            #expect(subtitlePublishes == 0)
            #expect(clipPublishes == 0)
            // The persistent gate elided real pending publishes (not a no-op).
            #expect(model.editingLatencyOverviewDeferredSelectionSuppressedCount > suppressedBefore)
            // No cross-tick pending selection state armed by the async path.
            #expect(model.pendingPlaybackSelectionSyncID == nil)
        }
    }

    /// After the exact release the gesture-persistent flag is cleared and the
    /// preview frame is nil. A late settled callback re-reporting the already
    /// committed release frame must not republish the (already final) selection —
    /// preventing a stale late double-publish.
    @Test func lateCallbackAfterReleaseDoesNotRepublishFinalSelection() {
        let fixture = makeFixture(sourceName: "d3-late-release.mp4")
        let model = fixture.model
        let releaseSeg = fixture.subtitles[10]
        let releaseFrame = FrameClockSync.frame(for: releaseSeg.start + 0.2, fps: 30, mode: .nearest)

        for target in overviewDragFrames(count: 12) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }
        model.scrubTimelineNavigation(
            toFrame: releaseFrame, finished: true, timelineIsExpanded: true,
            bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
        )
        #expect(model.selectedSubtitleID == releaseSeg.id)
        #expect(model.isGlobalCanvasOverviewSelectionDeferralActive == false)
        #expect(model.activeTimelineScrubPreviewFrame == nil)
        #expect(model.shouldDeferGlobalCanvasOverviewSelectionPublication == false)

        var subtitlePublishes = 0
        var clipPublishes = 0
        let subtitleCancellable = model.$selectedSubtitleID.dropFirst().sink { _ in subtitlePublishes += 1 }
        let clipCancellable = model.$selectedNLEClipID.dropFirst().sink { _ in clipPublishes += 1 }

        // A settled time-observer callback re-reporting the committed release
        // frame after the gesture ended.
        let committed = TimelinePlayerSync.synchronizedTimelineState(
            from: model.silentVideoState, targetFrame: releaseFrame
        )
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: releaseFrame)
        model.publishLivePlaybackPosition(committed, reason: "timeline_scrub_tick")

        withExtendedLifetime((subtitleCancellable, clipCancellable)) {
            // The release already committed the final selection; no republish.
            #expect(subtitlePublishes == 0)
            #expect(clipPublishes == 0)
        }
    }

    /// Non-overview transition mid-gesture clears the persistent flag so a
    /// following delayed callback publishes live again (detailed lane semantics).
    @Test func nonOverviewTransitionClearsPersistentDeferral() {
        let fixture = makeFixture(sourceName: "d3-nonoverview-transition.mp4")
        let model = fixture.model

        for target in overviewDragFrames(count: 10) {
            model.scrubTimelineNavigation(
                toFrame: target, finished: false, timelineIsExpanded: true,
                bypassesVADSnapping: true, usesGlobalCanvasOverviewSeekThrottle: true
            )
        }
        #expect(model.isGlobalCanvasOverviewSelectionDeferralActive == true)

        // Transition to detailed (non-overview) navigation without finishing.
        model.scrubTimelineNavigation(
            toFrame: overviewDragFrames(count: 10).last!, finished: false,
            timelineIsExpanded: true, bypassesVADSnapping: true,
            usesGlobalCanvasOverviewSeekThrottle: false
        )
        // The persistent overview deferral is dropped on the non-overview tick.
        #expect(model.isGlobalCanvasOverviewSelectionDeferralActive == false)
    }

    // MARK: - Fixture

    private struct Fixture {
        let model: ContentViewModel
        let subtitles: [SubtitleSegment]
        let clips: [AISSProjectMappedClip]
    }

    /// 30 fps, ~2-minute editable window with 30 dense cues (90-frame cue,
    /// 30-frame gap) and `clipCount` contiguous clips — enough boundary density
    /// that an overview drag crosses many subtitle and clip edges.
    private func makeFixture(sourceName: String, clipCount: Int = 6) -> Fixture {
        let model = ContentViewModel(previewMode: false)
        let totalFrames = 3_600
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: FrameClockSync.time(for: totalFrames, fps: 30),
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: 30,
            resolution: .zero,
            sourceName: sourceName
        )
        var subtitles: [SubtitleSegment] = []
        for i in 0..<30 {
            let startFrame = 90 + i * 120
            let start = FrameClockSync.time(for: startFrame, fps: 30)
            let end = FrameClockSync.time(for: startFrame + 90, fps: 30)
            subtitles.append(SubtitleSegment(index: i + 1, start: start, end: end, text: "Cue \(i + 1)"))
        }
        model.subtitles = subtitles

        var clips: [AISSProjectMappedClip] = []
        let clipSpan = max(1, totalFrames / max(1, clipCount))
        for c in 0..<clipCount {
            let startFrame = c * clipSpan
            let endFrame = (c == clipCount - 1) ? totalFrames : (c + 1) * clipSpan
            clips.append(makeClip(id: "clip_\(c)", startFrame: startFrame, endFrame: endFrame))
        }
        model.nleTimelineClips = clips
        return Fixture(model: model, subtitles: subtitles, clips: clips)
    }

    /// Evenly spaced intermediate targets sweeping across the cue/clip field.
    private func overviewDragFrames(count: Int) -> [Int] {
        (0..<count).map { 120 + $0 * 90 }
    }

    private func makeClip(id: String, startFrame: Int, endFrame: Int) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            order: startFrame,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/\(id).mp4"),
            displayName: id,
            timelineStartFrame: startFrame,
            timelineEndFrame: endFrame,
            timelineStart: FrameClockSync.time(for: startFrame, fps: 30),
            timelineEnd: FrameClockSync.time(for: endFrame, fps: 30),
            sourceFrameCount: endFrame - startFrame,
            sourceDuration: FrameClockSync.time(for: endFrame - startFrame, fps: 30),
            fps: 30,
            sourceSize: nil
        )
    }
}
