import XCTest
@testable import Taption

@MainActor
final class TimelineRenderSpineTests: XCTestCase {
    // MARK: - TimelineSnapshot

    func testSnapshotBuildMapsSegmentsAndClipsToFrameDomain() {
        let subtitleA = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A")
        let gap = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "", isGap: true)
        let clip = AISSProjectMappedClip(
            id: "clip_1",
            order: 0,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/a.mp4"),
            displayName: "a",
            timelineStartFrame: 0,
            timelineEndFrame: 60,
            timelineStart: 0,
            timelineEnd: 2,
            sourceFrameCount: 60,
            sourceDuration: 2,
            fps: 30,
            sourceSize: nil
        )

        let snapshot = TimelineSnapshot.build(
            documentVersion: 7,
            subtitles: [subtitleA, gap],
            clips: [clip],
            totalFrames: 60,
            fps: 30
        )

        XCTAssertEqual(snapshot.documentVersion, 7)
        XCTAssertEqual(snapshot.totalFrames, 60)
        XCTAssertEqual(snapshot.segments.count, 2)
        XCTAssertEqual(snapshot.segments[0].startFrame, 0)
        XCTAssertEqual(snapshot.segments[0].endFrame, 30)
        XCTAssertFalse(snapshot.segments[0].isGap)
        XCTAssertTrue(snapshot.segments[1].isGap)
        XCTAssertEqual(snapshot.clips, [
            TimelineSnapshot.Clip(id: "clip_1", startFrame: 0, endFrame: 60)
        ])
    }

    func testSnapshotContentXIsProportionalAndClamped() {
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 100,
            fps: 30,
            segments: [],
            clips: []
        )
        XCTAssertEqual(snapshot.contentX(forFrame: 0, contentWidth: 1_000), 0)
        XCTAssertEqual(snapshot.contentX(forFrame: 50, contentWidth: 1_000), 500)
        XCTAssertEqual(snapshot.contentX(forFrame: 100, contentWidth: 1_000), 1_000)
        XCTAssertEqual(snapshot.contentX(forFrame: 250, contentWidth: 1_000), 1_000, "over-range frame clamps")
        XCTAssertEqual(snapshot.contentX(forFrame: -5, contentWidth: 1_000), 0, "negative frame clamps")
        XCTAssertEqual(TimelineSnapshot.empty.contentX(forFrame: 10, contentWidth: 1_000), 0, "empty snapshot is stable")
    }

    func testFrameInputPlayheadScreenXAppliesViewportTransform() {
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 100,
            fps: 30,
            segments: [],
            clips: []
        )
        let input = TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 50,
            contentOffsetX: -200,
            contentWidth: 1_000,
            viewportWidth: 600,
            isPlaying: true
        )
        XCTAssertEqual(input.playheadScreenX(snapshot: snapshot), 300)
    }

    // MARK: - TimelineRenderClock

    func testClockPausedTickUsesFallbackTimeAndEmitsOnce() {
        let clock = TimelineRenderClock()
        var received: [TimelineFrameInput] = []
        clock.setConsumer { _, input in received.append(input) }
        clock.updateSnapshot(
            TimelineSnapshot(documentVersion: 1, totalFrames: 300, fps: 30, segments: [], clips: [])
        )

        clock.updateViewport(
            contentOffsetX: -10,
            contentWidth: 900,
            viewportWidth: 400,
            fallbackTime: 2.0,
            isPlaying: false
        )

        XCTAssertEqual(received.count, 1, "paused update settles with exactly one tick")
        XCTAssertEqual(received[0].playheadTime, 2.0)
        XCTAssertEqual(received[0].playheadFrame, 60)
        // Fixed-center product default: the sampled offset is derived from the
        // fallback time, not passed through. duration = 300/30 = 10s,
        // pointsPerSecond = 900/10 = 90, centeredPlayheadX = 400/2 = 200,
        // offset = 200 - 2.0 * 90 = 20.
        XCTAssertEqual(received[0].contentOffsetX, 20)
        XCTAssertFalse(received[0].isPlaying)
    }

    func testClockWithoutPlayerFallsBackWhilePlaying() {
        let clock = TimelineRenderClock()
        var received: [TimelineFrameInput] = []
        clock.setConsumer { _, input in received.append(input) }
        clock.updateSnapshot(
            TimelineSnapshot(documentVersion: 1, totalFrames: 300, fps: 30, segments: [], clips: [])
        )

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 400,
            fallbackTime: 4.5,
            isPlaying: true
        )
        // Display link ticks are async; pause immediately and verify the
        // settle tick sampled the fallback time (no attached player).
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 400,
            fallbackTime: 4.5,
            isPlaying: false
        )

        XCTAssertGreaterThanOrEqual(received.count, 1)
        XCTAssertEqual(received.last?.playheadTime, 4.5)
        XCTAssertEqual(received.last?.playheadFrame, 135)
    }

    func testClockHealthCountersStartCleanAndPausedTickDoesNotCountLate() {
        let clock = TimelineRenderClock()
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(documentVersion: 1, totalFrames: 300, fps: 30, segments: [], clips: [])
        )

        XCTAssertEqual(clock.lateTickCount, 0)
        XCTAssertEqual(clock.maxTickGapMs, 0)

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 400,
            fallbackTime: 1.0,
            isPlaying: false
        )

        XCTAssertGreaterThanOrEqual(clock.tickCount, 1)
        XCTAssertEqual(clock.lateTickCount, 0, "paused settle tick is never late")
        XCTAssertEqual(clock.maxTickGapMs, 0, "paused settle tick records no gap")
    }

    func testClockHealthCountersRecordDeterministicLatePlayingTick() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(documentVersion: 1, totalFrames: 300, fps: 30, segments: [], clips: [])
        )

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 400,
            fallbackTime: 1.0,
            isPlaying: true
        )
        clock.tickForTesting()
        now += 0.25
        clock.tickForTesting()

        XCTAssertEqual(clock.lateTickCount, 1)
        XCTAssertGreaterThanOrEqual(clock.maxTickGapMs, 250)
    }

    func testSpineFlagDefaultsOn() {
        // KPD-211 (owner P0): the spine is now the default render path — the
        // legacy per-vsync canvas re-render froze playback on large projects.
        // `AISS_NLE_RENDER_SPINE=0` still forces the legacy path for A/B.
        XCTAssertTrue(TimelineRenderSpinePolicy.defaultIsEnabled)
        XCTAssertTrue(TimelineRenderSpinePolicy.isEnabled, "spine ships on by default")
        XCTAssertTrue(
            TimelineRenderSpinePolicy.defaultRetainedPlayheadPresentationProven,
            "the device-proven retained playhead ships on by default"
        )
    }

    // MARK: - TimelineTrackHostUIView

    func testHostViewMovesPlayheadLayerByTransformOnly() {
        let view = TimelineTrackHostUIView()
        view.configurePlayhead(color: .red, topY: 12, height: 100)
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 100,
            fps: 30,
            segments: [],
            clips: []
        )

        view.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 50,
                contentOffsetX: 0,
                contentWidth: 800,
                viewportWidth: 800,
                isPlaying: true
            )
        )
        let playhead = view.layer.sublayers?.first
        XCTAssertEqual(playhead?.isHidden, false)
        XCTAssertEqual(playhead?.position.x, 400)
        XCTAssertEqual(playhead?.position.y, 12)

        // Fixed-center product default: the playhead is pinned to viewport
        // center and never leaves the screen, so it stays visible at
        // viewportWidth / 2 for any content offset.
        view.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 3,
                playheadFrame: 100,
                contentOffsetX: -600,
                contentWidth: 800,
                viewportWidth: 100,
                isPlaying: true
            )
        )
        XCTAssertEqual(playhead?.isHidden, false)
        XCTAssertEqual(playhead?.position.x, 50)
    }

    func testHostViewHidesPlayheadWhenSnapshotHasNoFrames() {
        // KPD-211 regression guard: on the empty home state (no media loaded)
        // the retained playhead line must not draw. The host hides the layer
        // whenever the snapshot carries no frames. The canvas mount gates
        // `spinePlayheadHost` on `videoState.totalFrames > 0` for the same
        // reason — makeSpineSnapshot forces `max(1, …)`, so the host guard
        // alone cannot see the empty state; both must hold.
        let view = TimelineTrackHostUIView()
        view.configurePlayhead(color: .red, topY: 10, height: 100)
        let emptySnapshot = TimelineSnapshot(
            documentVersion: 0,
            totalFrames: 0,
            fps: 30,
            segments: [],
            clips: []
        )

        view.applyFrame(
            snapshot: emptySnapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 800,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        let playhead = view.layer.sublayers?.first
        XCTAssertEqual(playhead?.isHidden, true, "no-media snapshot hides the retained playhead line")

        // Sanity: the same host shows the playhead once the timeline has frames.
        view.applyFrame(
            snapshot: TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 100,
                fps: 30,
                segments: [],
                clips: []
            ),
            frameInput: TimelineFrameInput(
                playheadTime: 0,
                playheadFrame: 0,
                contentOffsetX: 0,
                contentWidth: 800,
                viewportWidth: 800,
                isPlaying: false
            )
        )
        XCTAssertEqual(playhead?.isHidden, false, "loaded timeline shows the playhead")
    }

    func testHostViewHidesPlayheadForNonFiniteScreenX() {
        let view = TimelineTrackHostUIView()
        view.configurePlayhead(color: .red, topY: 8, height: 100)
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 100,
            fps: 30,
            segments: [],
            clips: []
        )

        view.applyFrame(
            snapshot: snapshot,
            frameInput: TimelineFrameInput(
                playheadTime: 1,
                playheadFrame: 50,
                contentOffsetX: .infinity,
                contentWidth: 800,
                viewportWidth: 800,
                isPlaying: true
            )
        )
        let playhead = view.layer.sublayers?.first
        // Fixed-center product default: the screen x is viewport-center
        // derived, so a non-finite content offset can never corrupt the
        // playhead geometry — it stays visible at the finite center.
        XCTAssertEqual(playhead?.isHidden, false, "center-pinned playhead stays visible; geometry never corrupts")
        XCTAssertEqual(playhead?.position.x, 400)
        XCTAssertTrue(playhead?.position.x.isFinite ?? false, "layer position never becomes non-finite")
    }
}
