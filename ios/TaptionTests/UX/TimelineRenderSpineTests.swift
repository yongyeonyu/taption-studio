import Combine
import QuartzCore
import SwiftUI
import UIKit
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
            TimelineSnapshot.Clip(
                id: "clip_1",
                startFrame: 0,
                endFrame: 60,
                title: "a"
            )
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

    func testFrameInputFitWidthKeepsPlayheadCenteredWhenPaused() {
        // Absolute fixed-center contract: pausing never moves the playhead off
        // the shared center X; content is what carries the frame position.
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 100,
            fps: 30,
            segments: [],
            clips: []
        )
        let input = TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 25,
            contentOffsetX: 0,
            contentWidth: 600,
            viewportWidth: 600,
            isPlaying: false
        )

        XCTAssertEqual(input.playheadScreenX(snapshot: snapshot), 300)
    }

    func testPresentationPacketUsesOneExactCenteredFrameTransform() {
        let timeline = TimelineSnapshot(
            documentVersion: 11,
            totalFrames: 1_000,
            fps: 60,
            segments: [],
            clips: []
        )
        let scene = TimelineSceneSnapshot(
            timeline: timeline,
            waveformRevision: 3,
            styleRevision: 5
        )
        let packet = TimelinePresentationPacket(
            generation: 9,
            scene: scene,
            frameInput: TimelineFrameInput(
                playheadTime: 8,
                playheadFrame: 480,
                contentOffsetX: -999,
                contentWidth: 4_000,
                viewportWidth: 600,
                isPlaying: false
            )
        )

        XCTAssertEqual(packet.generation, 9)
        XCTAssertEqual(packet.documentVersion, 11)
        XCTAssertEqual(packet.projectFrame, 480)
        XCTAssertEqual(packet.totalFrames, 1_000)
        XCTAssertEqual(packet.centerX, 300)
        XCTAssertEqual(packet.screenX(forFrame: 480), 300, accuracy: 0.001)
        XCTAssertEqual(packet.screenX(forFrame: 0), -1_620, accuracy: 0.001)
    }

    func testSceneDeltaContainsOnlyRealContentChanges() {
        let segmentID = UUID()
        let unchangedClip = TimelineSnapshot.Clip(
            id: "clip",
            startFrame: 0,
            endFrame: 100,
            title: "clip.mov"
        )
        let previous = TimelineSceneSnapshot(
            timeline: TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 100,
                fps: 30,
                segments: [
                    .init(
                        id: segmentID,
                        startFrame: 0,
                        endFrame: 30,
                        isGap: false,
                        text: "Before"
                    )
                ],
                clips: [unchangedClip]
            ),
            waveformRevision: 4,
            styleRevision: 7
        )
        let next = TimelineSceneSnapshot(
            timeline: TimelineSnapshot(
                documentVersion: 2,
                totalFrames: 100,
                fps: 30,
                segments: [
                    .init(
                        id: segmentID,
                        startFrame: 0,
                        endFrame: 30,
                        isGap: false,
                        text: "After"
                    )
                ],
                clips: [unchangedClip]
            ),
            waveformRevision: 4,
            styleRevision: 8
        )

        let delta = TimelineSceneDelta.replacing(
            previous: previous,
            next: next
        )

        XCTAssertEqual(delta.changedSegmentIDs, [segmentID])
        XCTAssertTrue(delta.changedClipIDs.isEmpty)
        XCTAssertTrue(delta.removedSegmentIDs.isEmpty)
        XCTAssertFalse(delta.waveformChanged)
        XCTAssertTrue(delta.styleChanged)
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
        // Fixed-center: the settled offset derives from the fallback time
        // (center 200 - 2s * 90 pt/s = 20), not the stale model offset.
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

    func testClockFitWidthMovesContentUnderCenteredPlayhead() {
        let clock = TimelineRenderClock()
        var received: [TimelineFrameInput] = []
        clock.setConsumer { _, input in received.append(input) }
        clock.updateSnapshot(
            TimelineSnapshot(documentVersion: 1, totalFrames: 300, fps: 30, segments: [], clips: [])
        )
        // Freeze the uptime source so the playing-without-player extrapolation
        // samples exactly the fallback time instead of racing the test host.
        clock.setUptimeProviderForTesting { 100 }

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 600,
            viewportWidth: 600,
            fallbackTime: 2,
            isPlaying: true
        )
        clock.requestSettlingTick()

        let playingInput = received.last
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 600,
            viewportWidth: 600,
            fallbackTime: 2,
            isPlaying: false
        )
        XCTAssertEqual(playingInput?.contentOffsetX ?? 0, 180, accuracy: 0.01)
        XCTAssertEqual(playingInput?.playheadFrame, 60)
        XCTAssertEqual(playingInput?.playheadScreenX(snapshot: TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 300,
            fps: 30,
            segments: [],
            clips: []
        )), 300)
    }

    func testClockPublishesSameContentTranslationUsedByCenteredPlayhead() {
        let clock = TimelineRenderClock()
        let owner = NSObject()
        var received: [TimelineFrameInput] = []
        clock.setContentTranslationConsumer(owner: owner) { _, input in received.append(input) }
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 300,
            fps: 30,
            segments: [],
            clips: []
        )
        clock.updateSnapshot(snapshot)

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 600,
            viewportWidth: 600,
            fallbackTime: 2,
            isPlaying: true
        )
        clock.requestSettlingTick()

        let playingInput = received.last
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 600,
            viewportWidth: 600,
            fallbackTime: 2,
            isPlaying: false
        )
        XCTAssertEqual(playingInput?.contentOffsetX ?? 0, 180, accuracy: 0.01)
        XCTAssertEqual(playingInput?.playheadScreenX(snapshot: snapshot), 300)
    }

    func testStaleContentHostCannotClearReplacementSubtitleTransform() {
        let clock = TimelineRenderClock()
        let staleOwner = NSObject()
        let activeOwner = NSObject()
        var staleCount = 0
        var activeCount = 0
        clock.setContentTranslationConsumer(owner: staleOwner) { _, _ in
            staleCount += 1
        }
        clock.setContentTranslationConsumer(owner: activeOwner) { _, _ in
            activeCount += 1
        }

        // SwiftUI may dismantle an old presentation driver after its
        // replacement has already registered. That late teardown must not
        // unregister the active subtitle-segment driver.
        clock.removeContentTranslationConsumer(owner: staleOwner)
        clock.updateSnapshot(TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 300,
            fps: 30,
            segments: [],
            clips: []
        ))
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 6_000,
            viewportWidth: 600,
            fallbackTime: 2,
            isPlaying: false
        )

        XCTAssertEqual(staleCount, 0)
        XCTAssertEqual(activeCount, 1)
    }

    func testSiblingRetainedPagesConsumeTheSameRenderFrame() {
        let clock = TimelineRenderClock()
        let waveformOwner = NSObject()
        let clipOwner = NSObject()
        var waveformInputs: [TimelineFrameInput] = []
        var clipInputs: [TimelineFrameInput] = []
        clock.setContentTranslationConsumer(owner: waveformOwner) {
            _, input in waveformInputs.append(input)
        }
        clock.setContentTranslationConsumer(owner: clipOwner) {
            _, input in clipInputs.append(input)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 4,
                totalFrames: 600,
                fps: 60,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 6_000,
            viewportWidth: 600,
            fallbackTime: 3,
            isPlaying: false
        )

        XCTAssertEqual(waveformInputs.count, 1)
        XCTAssertEqual(clipInputs.count, 1)
        XCTAssertEqual(waveformInputs.last, clipInputs.last)
        XCTAssertEqual(waveformInputs.last?.playheadFrame, 180)

        clock.removeContentTranslationConsumer(owner: waveformOwner)
        clock.requestSettlingTick()
        XCTAssertEqual(waveformInputs.count, 1)
        XCTAssertEqual(clipInputs.count, 2)
    }

    func testSceneConsumersReceiveTheSameIndivisibleGeneration() {
        let clock = TimelineRenderClock()
        let waveformOwner = NSObject()
        let segmentOwner = NSObject()
        var waveformPackets: [TimelinePresentationPacket] = []
        var segmentPackets: [TimelinePresentationPacket] = []
        clock.setSceneConsumer(owner: waveformOwner) {
            _, packet in waveformPackets.append(packet)
        }
        clock.setSceneConsumer(owner: segmentOwner) {
            _, packet in segmentPackets.append(packet)
        }
        clock.updateSceneSnapshot(
            TimelineSceneSnapshot(
                timeline: TimelineSnapshot(
                    documentVersion: 8,
                    totalFrames: 600,
                    fps: 60,
                    segments: [],
                    clips: []
                ),
                waveformRevision: 2,
                styleRevision: 3
            )
        )

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 6_000,
            viewportWidth: 600,
            fallbackTime: 3,
            isPlaying: false
        )

        XCTAssertEqual(waveformPackets.count, 1)
        XCTAssertEqual(segmentPackets.count, 1)
        XCTAssertEqual(waveformPackets[0], segmentPackets[0])
        XCTAssertEqual(waveformPackets[0].projectFrame, 180)
        XCTAssertEqual(waveformPackets[0].documentVersion, 8)
        XCTAssertEqual(
            waveformPackets[0].screenX(forFrame: 180),
            300,
            accuracy: 0.001
        )
    }

    // MARK: - Owner contract 8: one shared value every surface can name

    /// Normal mode mounts clip and subtitle retained surfaces in separate
    /// canvases. The common position publish must keep all synchronous
    /// subscribers inside one outer Core Animation transaction so their nested
    /// layer commits cannot land on alternating display frames.
    func testInputFramePresentationTransactionBatchesSynchronousSubscribers() {
        let coordinator = TimelineInputFramePresentationTransaction.shared
        let startingGeneration = coordinator.generation
        var observedGenerations: [UInt64?] = []

        coordinator.perform {
            observedGenerations.append(coordinator.activeGeneration)
            XCTAssertTrue(CATransaction.disableActions())

            // Re-entrant publication stays in the current batch instead of
            // creating a commit boundary inside the subscriber fan-out.
            coordinator.perform {
                observedGenerations.append(coordinator.activeGeneration)
                XCTAssertTrue(CATransaction.disableActions())
            }
        }

        XCTAssertEqual(
            observedGenerations,
            [startingGeneration &+ 1, startingGeneration &+ 1]
        )
        XCTAssertEqual(coordinator.generation, startingGeneration &+ 1)
        XCTAssertNil(coordinator.activeGeneration)
    }

    func testLivePositionPublisherUsesTheSharedPresentationTransaction()
        throws {
        let source = try sourceText(
            "Taption/UI/Release/ContentViewModel+Playback.swift"
        )
        let functionStart = try XCTUnwrap(
            source.range(of: "func publishLivePlaybackPosition(")
        )
        let nextFunction = try XCTUnwrap(
            source.range(
                of: "func syncSelectedNLEClipWithPlayhead(",
                range: functionStart.upperBound ..< source.endIndex
            )
        )
        let body = String(
            source[functionStart.lowerBound ..< nextFunction.lowerBound]
        )
        let transaction = try XCTUnwrap(
            body.range(
                of: "TimelineInputFramePresentationTransaction.shared.perform"
            )
        )
        let send = try XCTUnwrap(
            body.range(of: "playTimePublisher.send((")
        )

        XCTAssertLessThan(transaction.lowerBound, send.lowerBound)
        XCTAssertEqual(
            body.components(
                separatedBy:
                    "TimelineInputFramePresentationTransaction.shared.perform"
            ).count - 1,
            1
        )
    }

    func testIntermediateScrubDefersDuplicateRetainedHostRender() {
        XCTAssertFalse(
            TimelineActiveSubtitleHostRenderPolicy.requiresImmediateRender(
                presentationSource: .timelineTrackpad,
                isFinal: false
            )
        )
        XCTAssertFalse(
            TimelineActiveSubtitleHostRenderPolicy.requiresImmediateRender(
                presentationSource: .globalCanvas,
                isFinal: false
            )
        )
        XCTAssertTrue(
            TimelineActiveSubtitleHostRenderPolicy.requiresImmediateRender(
                presentationSource: .timelineTrackpad,
                isFinal: true
            )
        )
        XCTAssertTrue(
            TimelineActiveSubtitleHostRenderPolicy.requiresImmediateRender(
                presentationSource: .playback,
                isFinal: false
            )
        )
    }

    func testRetainedTextAuditStaysOutsideLiveInputPresentation() {
        XCTAssertFalse(
            TimelineRetainedTextAuditDiagnosticPolicy.shouldEvaluate(
                force: false,
                isInputPresentationActive: true
            )
        )
        XCTAssertTrue(
            TimelineRetainedTextAuditDiagnosticPolicy.shouldEvaluate(
                force: false,
                isInputPresentationActive: false
            )
        )
        XCTAssertTrue(
            TimelineRetainedTextAuditDiagnosticPolicy.shouldEvaluate(
                force: true,
                isInputPresentationActive: true
            )
        )
        XCTAssertFalse(
            TimelineRetainedHostLifecycleDiagnosticPolicy.shouldEvaluate(
                force: false,
                isInteractionActive: true
            )
        )
        XCTAssertTrue(
            TimelineRetainedHostLifecycleDiagnosticPolicy.shouldEvaluate(
                force: false,
                isInteractionActive: false
            )
        )
        XCTAssertTrue(
            TimelineRetainedHostLifecycleDiagnosticPolicy.shouldEvaluate(
                force: true,
                isInteractionActive: true
            )
        )
    }

    /// The packet generation a POD-consuming retained lane is driven by must be
    /// readable from the clock DURING that lane's callback, and must equal the
    /// generation the packet-consuming Metal scene received in the same tick.
    ///
    /// Without this, `presented_generation` existed for exactly one surface and
    /// every other lane was fail-open on generation identity.
    func testRetainedLanesCanNameThePacketGenerationOfTheDrivingTick() {
        let clock = TimelineRenderClock()
        let sceneOwner = NSObject()
        let laneOwner = NSObject()
        var packetGenerations: [UInt64] = []
        var laneObservedGenerations: [UInt64] = []
        clock.setSceneConsumer(owner: sceneOwner) { _, packet in
            packetGenerations.append(packet.generation)
        }
        clock.setContentTranslationConsumer(owner: laneOwner) { [weak clock] _, _ in
            laneObservedGenerations.append(clock?.presentationGeneration ?? 0)
        }
        clock.updateSceneSnapshot(
            TimelineSceneSnapshot(
                timeline: TimelineSnapshot(
                    documentVersion: 3,
                    totalFrames: 600,
                    fps: 60,
                    segments: [],
                    clips: []
                ),
                waveformRevision: 0,
                styleRevision: 0
            )
        )

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 6_000,
            viewportWidth: 600,
            fallbackTime: 3,
            fallbackFrame: 180,
            isPlaying: false
        )
        clock.requestSettlingTick()

        XCTAssertEqual(packetGenerations.count, 2)
        XCTAssertEqual(laneObservedGenerations, packetGenerations)
        // Monotonic, one generation per sampled frame.
        XCTAssertEqual(packetGenerations[1], packetGenerations[0] &+ 1)
    }

    /// The ledger must carry the generation forward with the frame it produced,
    /// and the per-clock span must stay readable when two clocks are mixed.
    func testLaneSampleCarriesPresentationGenerationAndSameClockSpan() {
        let seeded = TimelineRetainedLaneFrameSample.unrecorded(
            role: "waveform_panel"
        )
        let advanced = seeded.advanced(
            projectFrame: 120,
            contentOffsetX: -40,
            clockInstanceID: 2,
            presentationGeneration: 91_245,
            participatesInTranslationComparison: true,
            isPlaying: false
        )
        XCTAssertEqual(advanced.presentationGeneration, 91_245)
        XCTAssertEqual(advanced.clockInstanceID, 2)

        let sibling = TimelineRetainedLaneFrameSample(
            role: "waveform_clip_overlay",
            projectFrame: 120,
            contentOffsetX: -40,
            clockInstanceID: 2,
            presentationGeneration: 91_242
        )
        let otherClock = TimelineRetainedLaneFrameSample(
            role: "subtitle_frame_track",
            projectFrame: 120,
            contentOffsetX: -40,
            clockInstanceID: 1,
            presentationGeneration: 7
        )
        let clockless = TimelineRetainedLaneFrameSample(
            role: "video_preview",
            projectFrame: 120,
            contentOffsetX: 0,
            clockInstanceID: 0,
            presentationGeneration: 0,
            // Production shape: the preview has no timeline translation.
            participatesInTranslationComparison: false
        )
        let samples = [advanced, sibling, otherClock, clockless]

        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.generationFieldValue(samples),
            "subtitle_frame_track=7;video_preview=0;"
                + "waveform_clip_overlay=91242;waveform_panel=91245"
        )
        // Only the two lanes that share clock 2 contribute a span; the unrelated
        // counter on clock 1 and the clockless preview cannot manufacture one.
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy
                .sameClockGenerationSpan(samples),
            3
        )
        // Reporting only: a generation difference must never change the verdict.
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples)
        )
    }

    /// A-5 contract pin (was the divergence tripwire).
    ///
    /// `TimelineRenderClock.tickOnce()` derives ONE sampled time and must
    /// publish ONE horizontal projection of it:
    ///   * `TimelineFrameInput.contentOffsetX` — continuous, from the sampled
    ///     time (consumed by the retained ruler/waveform/clip/subtitle lanes),
    ///   * `TimelinePresentationPacket.contentOffsetX` — the SAME sampled
    ///     value (consumed by the Metal waveform scene).
    ///
    /// The packet used to re-derive its offset from the quantized project
    /// frame. While paused the two agreed, because the anchor is quantized to
    /// the caller's exact frame; while PLAYING they diverged by up to half a
    /// frame of content width — `0.4 * pointsPerFrame = 4 pt` here.
    ///
    /// Mutation detection: reverting `TimelinePresentationPacket` to the
    /// frame-derived offset puts the packet back on -1_500 and fails both the
    /// tolerance assertion and the explicit "not the quantized value" pin.
    /// The divergence must never be "fixed" in the other direction either, by
    /// quantizing the four retained lanes, which would visibly step playback
    /// scrolling at frame rate — hence the lane offset is pinned to its exact
    /// continuous value.
    func testPlaybackPacketAdoptsTheSampledRetainedLaneOffset() {
        let clock = TimelineRenderClock()
        clock.setUptimeProviderForTesting { 1_000 }
        let laneOwner = NSObject()
        let sceneOwner = NSObject()
        var laneOffsets: [CGFloat] = []
        var packetOffsets: [CGFloat] = []
        var laneFrames: [Int] = []
        var packetFrames: [Int] = []
        clock.setContentTranslationConsumer(owner: laneOwner) { _, input in
            laneOffsets.append(input.contentOffsetX)
            laneFrames.append(input.playheadFrame)
        }
        clock.setSceneConsumer(owner: sceneOwner) { _, packet in
            packetOffsets.append(packet.contentOffsetX)
            packetFrames.append(packet.projectFrame)
        }
        clock.updateSceneSnapshot(
            TimelineSceneSnapshot(
                timeline: TimelineSnapshot(
                    documentVersion: 1,
                    totalFrames: 600,
                    fps: 60,
                    segments: [],
                    clips: []
                ),
                waveformRevision: 0,
                styleRevision: 0
            )
        )

        // 0.4 of a frame past frame 180. Playing, so the anchor is NOT quantized.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 6_000,
            viewportWidth: 600,
            fallbackTime: 3.0 + 0.4 / 60.0,
            isPlaying: true
        )
        clock.requestSettlingTick()
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 6_000,
            viewportWidth: 600,
            fallbackTime: 3.0 + 0.4 / 60.0,
            isPlaying: false
        )

        XCTAssertGreaterThanOrEqual(laneOffsets.count, 1)
        XCTAssertEqual(laneOffsets.count, packetOffsets.count)
        // Both projections agree on the exact project frame AND on the one
        // horizontal projection of the sampled time.
        XCTAssertEqual(laneFrames[0], 180)
        XCTAssertEqual(packetFrames[0], 180)
        // The lane offset stays continuous: quantizing the lanes instead is a
        // visible playback-scroll regression, so this literal must not move.
        XCTAssertEqual(laneOffsets[0], -1_504, accuracy: 0.001)
        XCTAssertEqual(packetOffsets[0], -1_504, accuracy: 0.001)
        // Mutation detection: the pre-fix frame-derived value.
        XCTAssertNotEqual(packetOffsets[0], -1_500, accuracy: 0.001)
        XCTAssertLessThanOrEqual(
            abs(laneOffsets[0] - packetOffsets[0]),
            TimelineRetainedLaneFrameSyncPolicy.contentOffsetTolerance
        )
    }

    /// Every sub-frame phase of one playing tick keeps both consumers exactly
    /// aligned, not just the 0.4-frame phase above. Before the fix the worst
    /// phase was half a frame of content width (5 pt here).
    func testPlaybackOffsetsAgreeAtEverySubFramePhase() {
        for phase in stride(from: 0.0, through: 0.9, by: 0.1) {
            let clock = TimelineRenderClock()
            clock.setUptimeProviderForTesting { 1_000 }
            let laneOwner = NSObject()
            let sceneOwner = NSObject()
            var laneOffsets: [CGFloat] = []
            var packetOffsets: [CGFloat] = []
            clock.setContentTranslationConsumer(owner: laneOwner) { _, input in
                laneOffsets.append(input.contentOffsetX)
            }
            clock.setSceneConsumer(owner: sceneOwner) { _, packet in
                packetOffsets.append(packet.contentOffsetX)
            }
            clock.updateSceneSnapshot(
                TimelineSceneSnapshot(
                    timeline: TimelineSnapshot(
                        documentVersion: 1,
                        totalFrames: 600,
                        fps: 60,
                        segments: [],
                        clips: []
                    ),
                    waveformRevision: 0,
                    styleRevision: 0
                )
            )
            clock.updateViewport(
                contentOffsetX: 0,
                contentWidth: 6_000,
                viewportWidth: 600,
                fallbackTime: 3.0 + phase / 60.0,
                isPlaying: true
            )
            clock.requestSettlingTick()
            clock.updateViewport(
                contentOffsetX: 0,
                contentWidth: 6_000,
                viewportWidth: 600,
                fallbackTime: 3.0 + phase / 60.0,
                isPlaying: false
            )

            XCTAssertGreaterThanOrEqual(laneOffsets.count, 1, "phase \(phase)")
            XCTAssertEqual(laneOffsets.count, packetOffsets.count)
            for index in laneOffsets.indices {
                XCTAssertLessThanOrEqual(
                    abs(laneOffsets[index] - packetOffsets[index]),
                    TimelineRetainedLaneFrameSyncPolicy.contentOffsetTolerance,
                    "phase \(phase) sample \(index)"
                )
            }
        }
    }

    /// Paused behavior must be byte-identical to the pre-fix path: the anchor
    /// is already quantized to the caller's exact frame, so the sampled offset
    /// IS the frame projection and adoption changes nothing.
    func testPausedPacketOffsetStillEqualsTheExactFrameProjection() {
        let clock = TimelineRenderClock()
        clock.setUptimeProviderForTesting { 1_000 }
        let laneOwner = NSObject()
        let sceneOwner = NSObject()
        var laneOffsets: [CGFloat] = []
        var packetOffsets: [CGFloat] = []
        var packetScreenX: [CGFloat] = []
        clock.setContentTranslationConsumer(owner: laneOwner) { _, input in
            laneOffsets.append(input.contentOffsetX)
        }
        clock.setSceneConsumer(owner: sceneOwner) { _, packet in
            packetOffsets.append(packet.contentOffsetX)
            packetScreenX.append(packet.screenX(forFrame: packet.projectFrame))
        }
        clock.updateSceneSnapshot(
            TimelineSceneSnapshot(
                timeline: TimelineSnapshot(
                    documentVersion: 1,
                    totalFrames: 600,
                    fps: 60,
                    segments: [],
                    clips: []
                ),
                waveformRevision: 0,
                styleRevision: 0
            )
        )

        // Paused caller with an exact frame anchor, 0.4 of a frame of time
        // noise on top of it: the anchor policy quantizes it away.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 6_000,
            viewportWidth: 600,
            fallbackTime: 3.0 + 0.4 / 60.0,
            fallbackFrame: 180,
            isPlaying: false
        )

        XCTAssertEqual(laneOffsets.count, 1)
        XCTAssertEqual(packetOffsets.count, 1)
        XCTAssertEqual(laneOffsets[0], -1_500, accuracy: 0.001)
        XCTAssertEqual(packetOffsets[0], -1_500, accuracy: 0.001)
        // The paused playhead still lands exactly on the fixed center X.
        XCTAssertEqual(packetScreenX[0], 300, accuracy: 0.001)
    }

    /// Fail-closed bound on adoption. An offset that cannot have come from this
    /// packet's geometry (pre-zoom width, raw pan value, stale seed) is
    /// rejected and the exact frame projection is published instead.
    func testPacketRejectsAnOffsetFromDifferentGeometry() {
        // frame 180 of 600 at 6_000 pt content width, 600 pt viewport:
        // pointsPerFrame = 10, frame projection = 300 - 1_800 = -1_500.
        let exact = TimelinePresentationPacket.fixedCenterContentOffsetX(
            frame: 180,
            contentWidth: 6_000,
            totalFrames: 600,
            viewportWidth: 600
        )
        XCTAssertEqual(exact, -1_500, accuracy: 0.001)

        func adopted(_ sampled: CGFloat) -> CGFloat {
            TimelinePresentationPacket.adoptedContentOffsetX(
                sampledContentOffsetX: sampled,
                frame: 180,
                contentWidth: 6_000,
                totalFrames: 600,
                viewportWidth: 600
            )
        }

        // Inside the half-frame sub-frame bound: adopted verbatim.
        XCTAssertEqual(adopted(-1_504), -1_504, accuracy: 0.001)
        XCTAssertEqual(adopted(-1_495), -1_495, accuracy: 0.001)
        XCTAssertEqual(adopted(-1_505), -1_505, accuracy: 0.001)
        // Beyond it: the exact frame projection wins.
        XCTAssertEqual(adopted(-1_506), -1_500, accuracy: 0.001)
        XCTAssertEqual(adopted(0), -1_500, accuracy: 0.001)
        XCTAssertEqual(adopted(-999), -1_500, accuracy: 0.001)
        XCTAssertEqual(adopted(.infinity), -1_500, accuracy: 0.001)
        XCTAssertEqual(adopted(.nan), -1_500, accuracy: 0.001)
    }

    /// Pinch pixel pin. The pinch surface publishes its own offset for the
    /// width it just scaled to; that value must equal, to the point, what the
    /// packet initializer used to re-derive before/during/after the gesture.
    func testPinchGeometryOffsetIsUnchangedBeforeDuringAndAfterTheGesture() {
        let totalFrames = 600
        let viewportWidth: CGFloat = 600
        let baseContentWidth: CGFloat = 6_000
        let projectFrame = 180
        for scaleX in [1.0, 1.25, 2.0, 3.5, 0.5] as [CGFloat] {
            let contentWidth = max(viewportWidth, baseContentWidth * scaleX)
            let published =
                TimelinePresentationPacket.fixedCenterContentOffsetX(
                    frame: projectFrame,
                    contentWidth: contentWidth,
                    totalFrames: totalFrames,
                    viewportWidth: viewportWidth
                )
            // What the surface actually renders after the packet has run its
            // adoption gate on the published value.
            let packet = TimelinePresentationPacket(
                generation: 1,
                scene: TimelineSceneSnapshot(
                    timeline: TimelineSnapshot(
                        documentVersion: 1,
                        totalFrames: totalFrames,
                        fps: 60,
                        segments: [],
                        clips: []
                    ),
                    waveformRevision: 0,
                    styleRevision: 0
                ),
                frameInput: TimelineFrameInput(
                    playheadTime: 3,
                    playheadFrame: projectFrame,
                    contentOffsetX: published,
                    contentWidth: contentWidth,
                    viewportWidth: viewportWidth,
                    isPlaying: false
                )
            )
            // Pre-fix reference: center minus the frame's content X.
            let frameDerived =
                300 - contentWidth * CGFloat(projectFrame)
                / CGFloat(totalFrames)
            XCTAssertEqual(
                packet.contentOffsetX,
                frameDerived,
                accuracy: 0.001,
                "scaleX \(scaleX)"
            )
            // The pinch keeps the pinched frame on the fixed center X.
            XCTAssertEqual(
                packet.screenX(forFrame: projectFrame),
                300,
                accuracy: 0.001,
                "scaleX \(scaleX)"
            )
        }
    }

    /// Structural pin for the precursor of the adoption change: the pinch
    /// surface must project the offset for the width it just scaled to. Handing
    /// the previous packet's offset to the initializer worked only while the
    /// initializer threw that offset away; now it would pin the Metal surface
    /// to the pre-zoom offset for the whole gesture.
    func testPinchGeometryPublishesItsOwnOffsetForTheScaledWidth() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        let start = try XCTUnwrap(
            source.range(of: "    func applyTimelinePinchGeometry(")
        )
        let end = try XCTUnwrap(
            source.range(
                of: "    func finishTimelinePinchGeometry(",
                range: start.upperBound ..< source.endIndex
            )
        )
        let body = String(source[start.upperBound ..< end.lowerBound])
        XCTAssertTrue(
            body.contains(
                "TimelinePresentationPacket.fixedCenterContentOffsetX("
            ),
            "the pinch owns the offset for its scaled width"
        )
        XCTAssertFalse(
            body.contains("contentOffsetX: packet.contentOffsetX"),
            "a pre-zoom offset must never be published with a zoomed width"
        )
    }

    func testContentTranslationDriverAppliesOnlyFiniteChangedOffsets() {
        let driver = TimelineContentTranslationDriver(contentOffsetX: 12)
        let finiteInput = TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 30,
            contentOffsetX: -45,
            contentWidth: 600,
            viewportWidth: 600,
            isPlaying: true
        )
        driver.apply(finiteInput)
        XCTAssertEqual(driver.contentOffsetX, -45)

        let invalidInput = TimelineFrameInput(
            playheadTime: 2,
            playheadFrame: 60,
            contentOffsetX: .infinity,
            contentWidth: 600,
            viewportWidth: 600,
            isPlaying: true
        )
        driver.apply(invalidInput)
        XCTAssertEqual(driver.contentOffsetX, -45)

        #if DEBUG
        let snapshot = driver.retainedContentPresentationSnapshot
        XCTAssertEqual(snapshot.sampleCount, 1)
        XCTAssertEqual(snapshot.appliedFrame, 30)
        XCTAssertEqual(snapshot.appliedOffsetX, -45)
        XCTAssertEqual(snapshot.requestedOffsetX, -45)
        XCTAssertEqual(snapshot.layerOffsetX, -45)
        XCTAssertEqual(snapshot.reverseDirectionCount, 0)
        XCTAssertEqual(snapshot.layerMismatchCount, 0)
        #endif
    }

    func testRetainedLayerHostOwnsKnownTimelineSurfacesAtEveryContentWidth() {
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: 1_366,
                viewportWidth: 1_366,
                surfaceRole: "waveform_panel"
            )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: 4_098,
                viewportWidth: 1_366,
                surfaceRole: "waveform_panel"
            )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: 4_099,
                viewportWidth: 1_366,
                surfaceRole: "waveform_panel"
            )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: 96_000,
                viewportWidth: 1_366,
                surfaceRole: "waveform_panel"
            )
        )
        XCTAssertFalse(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: .infinity,
                viewportWidth: 1_366,
                surfaceRole: "waveform_panel"
            )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: 1_366,
                viewportWidth: 1_366,
                surfaceRole: "subtitle_frame_track"
            )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: 96_000,
                viewportWidth: 1_366,
                surfaceRole: "subtitle_frame_track"
            )
        )
        XCTAssertFalse(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: 1_366,
                viewportWidth: 1_366,
                surfaceRole: "future_timeline_surface"
            )
        )
    }

    /// Owner regression (build 656): clip boxes stood still under a drag while
    /// ruler, waveform and subtitle lanes moved, and a zoom left two clip
    /// highlights on screen.
    ///
    /// The clip artwork was split out of `waveform_panel` into its own
    /// `waveform_clip_overlay` retained page after this whitelist was written
    /// and was never added to it, so the page silently fell back to
    /// `.offset(x: driver.contentOffsetX)`. That path publishes an
    /// `ObservableObject` instead of writing the CALayer transform inside the
    /// render-clock tick, and it never reaches
    /// `TimelinePinchSurfaceCoordinator.registerSurface`, so pinch could not
    /// hide the stale raster over `clip_segment_vector_geometry` either. Every
    /// field pinch record in that session reported
    /// `retained_surface_roles = subtitle_frame_track,waveform_panel`.
    func testClipOverlayIsARetainedLaneSoItTranslatesInsideTheRenderClockTick() {
        for contentWidth in [1_366.0, 4_099.0, 96_000.0, 289_014.3] {
            XCTAssertTrue(
                TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                    contentWidth: CGFloat(contentWidth),
                    viewportWidth: 1_366,
                    surfaceRole: "waveform_clip_overlay"
                ),
                "the clip page must translate like the lanes it is aligned to"
            )
        }
        XCTAssertFalse(
            TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
                contentWidth: .nan,
                viewportWidth: 1_366,
                surfaceRole: "waveform_clip_overlay"
            ),
            "an invalid geometry still fails closed"
        )
        XCTAssertEqual(
            TimelineLiveSurfacePresentationPolicy.gpuResidentBaseSurfaceRoles,
            ["waveform_panel", "waveform_clip_overlay", "subtitle_frame_track", "emoticon_segment_row"],
            "the four lanes that share one frame-to-X transform (incl. EMOSEG1213 emoticon_segment_row)"
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.clipLaneUsesRetainedPath,
            "the clip lane is retained by default; the flag is the escape hatch"
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.isRetainedLaneRole(
                "waveform_panel"
            )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.isRetainedLaneRole(
                "subtitle_frame_track"
            )
        )
        XCTAssertFalse(
            TimelineLiveSurfacePresentationPolicy.isRetainedLaneRole(
                "future_timeline_surface"
            )
        )
    }

    /// The escape hatch may only ever remove the clip lane; a typo or an unset
    /// variable must keep the fixed behavior rather than silently reverting it.
    func testClipLaneEscapeHatchOnlyOptsOutOnAnExplicitOffValue() throws {
        let source = try sourceText(
            "Taption/Core/Engine/Presentation/TimelineLiveSurfacePresentationPolicy.swift"
        )
        XCTAssertTrue(source.contains("AISS_NLE_CLIP_RETAINED_LANE"))
        let flag = try XCTUnwrap(
            source.range(of: "static let clipLaneUsesRetainedPath: Bool = {")
        )
        let end = try XCTUnwrap(
            source.range(
                of: "static func isRetainedLaneRole(",
                range: flag.upperBound ..< source.endIndex
            )
        )
        let body = String(source[flag.upperBound ..< end.lowerBound])
        XCTAssertTrue(
            body.contains("case \"0\", \"false\", \"no\", \"off\":"),
            "only an explicit off value opts out"
        )
        XCTAssertTrue(
            body.contains("default:\n            return true"),
            "an unparseable value keeps the retained lane"
        )
        XCTAssertTrue(
            body.contains("guard let rawValue = getenv(")
                && body.contains("return true"),
            "an unset variable keeps the retained lane"
        )
    }

    /// Both pages that hand their pixels to a vector replacement during pinch
    /// must be retained pages; otherwise the coordinator can never hide them
    /// and the old raster stays on screen next to the new vector geometry.
    func testEveryVectorPinchReplacementPageIsAlsoARetainedLane() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let replacementRoles = ["subtitle_frame_track", "waveform_clip_overlay"]
        for role in replacementRoles {
            XCTAssertTrue(
                source.contains("surfaceRole == \"\(role)\""),
                "\(role) is declared a vector-replacement page"
            )
            XCTAssertTrue(
                TimelineLiveSurfacePresentationPolicy
                    .gpuResidentBaseSurfaceRoles.contains(role),
                "\(role) hides its raster during pinch, so it must be retained"
            )
        }
    }

    /// The atomic pinch barrier waits for every registered page. Adding the
    /// clip page adds a participant that can stall it, so the wait is bounded
    /// instead of trusted: without this a page that never re-materializes
    /// leaves every retained lane hidden and frozen until the next pinch.
    func testPinchSettleBarrierIsBoundedWellAboveTheMeasuredSettleTime() throws {
        // Field build 656: settle_materialization_ms p50 81.8 / p95 156.9 /
        // max 276.9 over 47 pinches.
        XCTAssertGreaterThan(
            TimelinePinchSurfaceCoordinator.settleDeadlineSeconds,
            0.277 * 2,
            "the deadline cannot fire on a healthy release"
        )
        XCTAssertLessThanOrEqual(
            TimelinePinchSurfaceCoordinator.settleDeadlineSeconds,
            1.0,
            "a frozen timeline may never last a full second"
        )
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        XCTAssertTrue(source.contains("scheduleSettleDeadlineIfNeeded()"))
        XCTAssertTrue(
            source.contains("completionReason: \"settle_deadline_forced\""),
            "a forced settle must be visible in the field log"
        )
        XCTAssertTrue(
            source.contains("surface.cancelTimelinePinchPresentation()"),
            "a page that never materialized still gets its raster back"
        )
        XCTAssertTrue(source.contains("settleSessionToken &+= 1"))
    }

    /// Owner regression (build 656): "at a strange zoom ratio" the subtitle
    /// segments played a shrink-then-grow animation. `allowsTimelineEditing` is
    /// a zoom threshold, so crossing it swaps the drawn primitive set on the
    /// retained page; without an explicit transaction Core Animation animates
    /// that swap.
    func testRetainedPageRematerializationDisablesImplicitAnimation() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let update = try XCTUnwrap(
            source.range(of: "func updateUIViewController(")
        )
        let dismantle = try XCTUnwrap(
            source.range(
                of: "static func dismantleUIViewController(",
                range: update.upperBound ..< source.endIndex
            )
        )
        let body = String(source[update.upperBound ..< dismantle.lowerBound])
        XCTAssertTrue(body.contains("CATransaction.setDisableActions(true)"))
        let begin = try XCTUnwrap(body.range(of: "CATransaction.begin()"))
        let rootView = try XCTUnwrap(body.range(of: "controller.updateRootView("))
        XCTAssertLessThan(
            begin.lowerBound,
            rootView.lowerBound,
            "the root-view swap happens inside the disabled-actions transaction"
        )
        XCTAssertEqual(
            body.components(separatedBy: "CATransaction.begin()").count - 1,
            1,
            "exactly one transaction wraps the materialization"
        )
        XCTAssertEqual(
            body.components(separatedBy: "CATransaction.commit()").count - 1,
            2,
            "both the pinch-commit early return and the ordinary path commit"
        )
    }

    /// Drag/pan had no per-lane frame check at all, which is why a lane could
    /// leave the shared tick for a whole release without a failing record.
    func testDragLaneFrameSyncPolicyRequiresOneSharedProjectFrame() {
        let synchronized = [
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5
            ),
            TimelineRetainedLaneFrameSample(
                role: "waveform_clip_overlay",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5
            ),
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5
            )
        ]
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(synchronized)
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.frameSpan(synchronized),
            0
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.laneFieldValue(synchronized),
            "subtitle_frame_track=13440;waveform_clip_overlay=13440;"
                + "waveform_panel=13440"
        )

        // One lane a single frame behind is the exact failure the owner saw.
        let laggingFrame = [
            synchronized[0],
            TimelineRetainedLaneFrameSample(
                role: "waveform_clip_overlay",
                projectFrame: 13_439,
                contentOffsetX: -38_179.5
            )
        ]
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(laggingFrame)
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.frameSpan(laggingFrame),
            1
        )

        // A stalled lane keeps the frame but not the translation.
        let laggingOffset = [
            synchronized[0],
            TimelineRetainedLaneFrameSample(
                role: "waveform_clip_overlay",
                projectFrame: 13_440,
                contentOffsetX: -38_100
            )
        ]
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(laggingOffset)
        )

        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                [synchronized[0]]
            ),
            "a single registered lane cannot disagree with anything"
        )
        XCTAssertTrue(TimelineRetainedLaneFrameSyncPolicy.isSynchronized([]))
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedFrameSpan,
            0,
            "the contract is one exact shared project frame"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.contentOffsetTolerance,
            0,
            "the contract permits no translation drift"
        )

        let minimallyDifferentOffset = [
            synchronized[0],
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 13_440,
                contentOffsetX: -38_179.4999
            )
        ]
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                minimallyDifferentOffset
            ),
            "any nonzero translation drift must fail"
        )
    }

    @MainActor
    func testDragLaneLedgerReportsTheLaneThatLeftTheSharedTick() {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }
        ledger.record(
            role: "waveform_panel",
            projectFrame: 13_440,
            contentOffsetX: -38_179.5,
            isPlaying: false
        )
        ledger.record(
            role: "waveform_clip_overlay",
            projectFrame: 13_440,
            contentOffsetX: -38_179.5,
            isPlaying: false
        )
        ledger.record(
            role: "",
            projectFrame: 99,
            contentOffsetX: 0,
            isPlaying: false
        )
        #if DEBUG
        XCTAssertEqual(
            ledger.laneSamplesForTesting.count,
            2,
            "an unnamed surface cannot register as a lane"
        )
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                ledger.laneSamplesForTesting
            )
        )
        ledger.record(
            role: "waveform_clip_overlay",
            projectFrame: 13_400,
            contentOffsetX: -38_000,
            isPlaying: false
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                ledger.laneSamplesForTesting
            ),
            "the frozen clip lane is now provable without a pinch"
        )
        ledger.evaluateForTesting()
        #endif
    }

    /// Two canvases own two free-running display-link clocks during playback,
    /// so adjacent sample times may quantize to different frames. Reporting
    /// that as a failure would bury the paused drag signal in expected noise.
    @MainActor
    func testDragLaneLedgerExcludesPlaybackFromTheExactMatchContract() throws {
        // A-2: playback is now measured, but on its own tolerant arm with its
        // own counter, so it can never dilute the exact paused drag signal.
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedFrameSpan(isPlaying: false),
            0,
            "drag, pan, scrub and seek remain one exact shared project frame"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedFrameSpan(isPlaying: true),
            1,
            "free-running per-canvas display links quantize to adjacent frames"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedPlaybackFrameSpan,
            1
        )

        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let ledger = try XCTUnwrap(
            source.range(of: "final class TimelineRetainedLaneFrameSyncLedger")
        )
        let body = String(source[ledger.lowerBound ..< source.endIndex])
        XCTAssertTrue(
            body.contains(">= Self.playbackEvaluationInterval else {"),
            "a playing tick must never pay a per-vsync dispatch"
        )
        XCTAssertTrue(body.contains("lastPlaybackScheduleUptime = now"))
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncLedger.playbackEvaluationInterval,
            0.25,
            accuracy: 0.000_1
        )
        XCTAssertTrue(body.contains("\"is_playing\": .bool(isPlaying)"))
        XCTAssertTrue(
            body.contains("\"evaluation_mode\": .string("),
            "the two arms must be separable in the field log"
        )
        XCTAssertTrue(
            body.contains("isPlaying ? \"playback_tolerant\" : \"paused_exact\"")
        )
        XCTAssertTrue(body.contains("\"playback_mismatch_count\": .int(playbackMismatchCount)"))
    }

    /// Build 657 heavy-drag field records reported only `lane_count` and a
    /// frame span, so "which lane stopped" and "was the comparison starved"
    /// were both unanswerable. Every one of these fields exists to make the
    /// next device log answer that in one read.
    func testDragLaneLedgerNamesTheLaneThatStoppedAndTheEvaluationLatency() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let ledger = try XCTUnwrap(
            source.range(of: "final class TimelineRetainedLaneFrameSyncLedger")
        )
        let body = String(source[ledger.lowerBound ..< source.endIndex])
        for field in [
            "\"lane_roles\"",
            "\"mounted_lane_roles\"",
            "\"mounted_lane_count\"",
            "\"missing_lane_roles\"",
            "\"lane_record_counts\"",
            "\"lane_ages_ms\"",
            "\"evaluation_count\"",
            "\"evaluation_latency_max_ms\""
        ] {
            XCTAssertTrue(body.contains(field), "missing field \(field)")
        }
        // Mount tracking must come from the retained host's own lifecycle, not
        // from a guess, or "not mounted" and "mounted but silent" stay fused.
        XCTAssertTrue(source.contains("registerMountedLane(role: surfaceRole)"))
        XCTAssertTrue(
            source.contains("unregisterMountedLane(role: controller.surfaceRole)")
        )
    }

    @MainActor
    func testMountedButSilentLaneIsReportedSeparatelyFromAnAbsentLane() {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }
        ledger.registerMountedLane(role: "waveform_panel")
        ledger.registerMountedLane(role: "waveform_clip_overlay")
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.record(
            role: "subtitle_frame_track",
            projectFrame: 48_242,
            contentOffsetX: -137_297,
            isPlaying: false
        )
        #if DEBUG
        XCTAssertEqual(
            ledger.laneSamplesForTesting.count,
            1,
            "two mounted lanes that never recorded must not fabricate samples"
        )
        #endif
        // An unmounted lane is dropped from the comparison entirely, so a
        // single-clip project can never read as a frozen clip lane.
        ledger.unregisterMountedLane(role: "waveform_clip_overlay")
        ledger.record(
            role: "waveform_panel",
            projectFrame: 48_242,
            contentOffsetX: -137_297,
            isPlaying: false
        )
        #if DEBUG
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                ledger.laneSamplesForTesting
            )
        )
        ledger.evaluateForTesting()
        #endif
    }

    /// Contract 3 (A-2). The video preview is the fourth lane. It has no
    /// timeline translation, so it opts out of the translation half of the
    /// comparison and stays in the frame half.
    func testVideoPreviewLaneJoinsTheFrameComparisonWithoutATranslation() {
        let timelineLanes = [
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5
            ),
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5
            )
        ]
        let videoPreview = TimelineRetainedLaneFrameSample(
            role: TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole,
            projectFrame: 13_440,
            contentOffsetX: 0,
            participatesInTranslationComparison: false
        )
        XCTAssertFalse(videoPreview.participatesInTranslationComparison)
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.contentOffsetSpan(
                timelineLanes + [videoPreview]
            ),
            0,
            accuracy: 0.000_1,
            "a lane with no translation cannot widen the translation span"
        )
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                timelineLanes + [videoPreview]
            )
        )

        let laggingPreview = TimelineRetainedLaneFrameSample(
            role: TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole,
            projectFrame: 13_400,
            contentOffsetX: 0,
            participatesInTranslationComparison: false
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                timelineLanes + [laggingPreview]
            ),
            "a video preview left behind by the drag is a contract 3 failure"
        )
    }

    /// The video seek is issued before the retained clocks consume the same
    /// drag input. It must update its lane without evaluating against the
    /// retained lanes' previous input; the first retained callback schedules
    /// the existing end-of-tick comparison after every lane has caught up.
    @MainActor
    func testVideoPreviewRequestWaitsForRetainedLaneTickBeforeEvaluation() {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }

        for role in ["subtitle_frame_track", "waveform_panel"] {
            ledger.record(
                role: role,
                projectFrame: 0,
                contentOffsetX: -2_482_282,
                isPlaying: false,
                schedulesEvaluation: false
            )
        }

        ledger.recordVideoPreviewSeekRequest(
            frame: 38_455,
            isPlaying: false
        )

        #if DEBUG
        XCTAssertFalse(
            ledger.isEvaluationScheduledForTesting,
            "a new seek request cannot compare against previous-input lanes"
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                ledger.laneSamplesForTesting
            ),
            "the pre-tick mixed samples remain a real mismatch if compared"
        )

        for role in ["subtitle_frame_track", "waveform_panel"] {
            ledger.record(
                role: role,
                projectFrame: 38_455,
                contentOffsetX: -2_482_282,
                isPlaying: false
            )
        }
        XCTAssertTrue(
            ledger.isEvaluationScheduledForTesting,
            "the retained tick owns comparison scheduling"
        )
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                ledger.laneSamplesForTesting
            ),
            "the same-input lanes remain exact at the comparison boundary"
        )
        #endif
    }

    /// The lane name and its log fields must never claim a displayed frame.
    /// AVFoundation exposes no read for the frame the player layer is showing;
    /// what we have is the frame handed to its seek queue.
    func testVideoPreviewLaneNamingStaysHonestAboutRequestedFrames() throws {
        XCTAssertEqual(
            TimelineLiveSurfacePresentationPolicy.videoPreviewLaneRole,
            "video_preview"
        )
        let hostSource = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        XCTAssertTrue(
            hostSource.contains("\"video_preview_requested_frame\": .int(videoPreviewRequestedFrame)")
        )
        XCTAssertTrue(
            hostSource.contains("\"video_preview_completed_frame\": .int(videoPreviewCompletedFrame)")
        )
        XCTAssertTrue(
            hostSource.contains("\"seek_request_issued_not_displayed_frame\"")
        )
        XCTAssertFalse(
            hostSource.contains("\"video_preview_displayed_frame\""),
            "we cannot read the displayed frame, so we must not claim one"
        )
        // The event-driven lane is only compared while its sample belongs to
        // the current interaction; otherwise it is reported, not compared.
        XCTAssertTrue(
            hostSource.contains("videoPreviewLaneFreshnessWindow")
        )
        XCTAssertTrue(
            hostSource.contains("\"video_preview_lane_compared\": .bool(videoPreviewIsFresh)")
        )

        // The record sits where the drag/seek target actually reaches AVPlayer.
        let playbackSource = try sourceText(
            "Taption/UI/Release/ContentViewModel+Playback.swift"
        )
        XCTAssertEqual(
            playbackSource.components(
                separatedBy: "recordVideoPreviewSeekRequest("
            ).count - 1,
            2,
            "both the coalesced scrub arm and the exact seek arm report"
        )
        XCTAssertTrue(
            playbackSource.contains("noteVideoPreviewSeekCompleted(")
        )
        XCTAssertTrue(
            playbackSource.contains("let releaseCompletion = completionHandler ?? { _ in }"),
            "instrumentation must not change which AVPlayer seek overload runs"
        )
        XCTAssertTrue(
            playbackSource.contains(
                "cancelsPendingSeeks: true,\n                completionHandler: completionHandler\n"
            ),
            "the nil-handler arm keeps passing the caller's handler unchanged"
        )
    }

    /// The record call must stay on the live translation path; moving it into
    /// a settle-only path would restore the release-only reporting hole.
    func testEveryRetainedLaneRecordsItsPresentedFrameOnTheLivePath() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let applyLive = try XCTUnwrap(source.range(of: "    func applyLive("))
        let didMaterialize = try XCTUnwrap(
            source.range(
                of: "    func didMaterialize(",
                range: applyLive.upperBound ..< source.endIndex
            )
        )
        let body = String(source[applyLive.upperBound ..< didMaterialize.lowerBound])
        XCTAssertTrue(
            body.contains("TimelineRetainedLaneFrameSyncLedger.shared.record("),
            "the drag-path lane check reads the same input the lane applied"
        )
        XCTAssertTrue(body.contains("role: surfaceRole"))
        XCTAssertTrue(body.contains("projectFrame: frameInput.playheadFrame"))
        // Owner contract 8: the lane must name the shared published value it
        // consumed, read from the clock inside the driving tick. Dropping this
        // restores the fail-open state where only the Metal scene had a
        // generation and no lane could be told "behind" from "frozen".
        XCTAssertTrue(
            body.contains(
                "presentationGeneration: renderClock?.presentationGeneration"
            ),
            "the lane record must carry the driving packet generation"
        )
    }

    /// The ledger must carry the generation from the record call into the lane
    /// sample and into the per-clock span, so the emitted field is not decorative.
    @MainActor
    func testLedgerCarriesThePresentationGenerationIntoTheLaneSample() throws {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }
        ledger.record(
            role: "waveform_panel",
            projectFrame: 13_440,
            contentOffsetX: -38_179.5,
            isPlaying: false,
            clockInstanceID: 2,
            presentationGeneration: 91_245
        )
        ledger.record(
            role: "waveform_clip_overlay",
            projectFrame: 13_440,
            contentOffsetX: -38_179.5,
            isPlaying: false,
            clockInstanceID: 2,
            presentationGeneration: 91_242
        )
        #if DEBUG
        let samples = ledger.laneSamplesForTesting
        XCTAssertEqual(samples.count, 2)
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.generationFieldValue(samples),
            "waveform_clip_overlay=91242;waveform_panel=91245"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy
                .sameClockGenerationSpan(samples),
            3
        )
        // The frames still agree, so the generation lag is reported without
        // changing the verdict.
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples)
        )
        #endif
    }

    // MARK: - 660: waveform lanes frozen for a whole drag

    /// Build 660 root cause. The waveform canvas is the only canvas that mounts
    /// `TimelineWaveformGPUSceneHostView`, and that representable wrote the
    /// canvas clock's paused time anchor from `initialFrameInput.playheadTime`
    /// — which is `videoState.currentTime`, the *committed* model time. A
    /// preview-only drag deliberately does not commit per input, so every
    /// SwiftUI update during the gesture rewound that clock to the pre-drag
    /// frame while `subtitle_frame_track`/`video_preview` (driven by the live
    /// `playTimePublisher`) advanced. This proves the reconfiguration path can
    /// no longer move the shared project frame.
    func testGeometryOnlyReconfigurationCannotRewindTheLiveDragAnchor() {
        let clock = TimelineRenderClock()
        var waveformPanelFrames: [Int] = []
        var clipOverlayFrames: [Int] = []
        let panelOwner = NSObject()
        let overlayOwner = NSObject()
        clock.setContentTranslationConsumer(owner: panelOwner) { _, input in
            waveformPanelFrames.append(input.playheadFrame)
        }
        clock.setContentTranslationConsumer(owner: overlayOwner) { _, input in
            clipOverlayFrames.append(input.playheadFrame)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 101_419,
                fps: 30,
                segments: [],
                clips: []
            )
        )

        // Pre-drag committed position: the frozen value in the 660 records.
        let committedTime = 47_983.0 / 30.0
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: committedTime,
            isPlaying: false
        )
        XCTAssertTrue(clock.hasTimeAnchor)
        XCTAssertEqual(waveformPanelFrames.last, 47_983)

        // One live drag publish, then the waveform surface reconfigures inside
        // the same update pass with only the committed geometry available.
        let liveTime = 29_449.0 / 30.0
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: liveTime,
            isPlaying: false
        )
        XCTAssertTrue(
            clock.updateViewportGeometry(
                contentOffsetX: 0,
                contentWidth: 2_048,
                viewportWidth: 1_366,
                isPlaying: false
            ),
            "the geometry update must still deliver a tick to both lanes"
        )

        XCTAssertEqual(
            waveformPanelFrames.last,
            29_449,
            "a geometry-only reconfiguration must not rewind the live frame"
        )
        XCTAssertEqual(clipOverlayFrames.last, 29_449)
        XCTAssertNotEqual(
            waveformPanelFrames.last,
            47_983,
            "660 froze both waveform lanes on the pre-drag committed frame"
        )

        // The lanes stay exactly synchronized with a subtitle lane that only
        // ever saw the live publish.
        let lanes = [
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: waveformPanelFrames.last ?? -1,
                contentOffsetX: 0,
                clockInstanceID: clock.instanceID
            ),
            TimelineRetainedLaneFrameSample(
                role: "waveform_clip_overlay",
                projectFrame: clipOverlayFrames.last ?? -1,
                contentOffsetX: 0,
                clockInstanceID: clock.instanceID
            ),
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 29_449,
                contentOffsetX: 0,
                clockInstanceID: clock.instanceID &+ 1
            )
        ]
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.frameSpan(lanes),
            0
        )
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(lanes)
        )
    }

    // MARK: - 662: video preview lane +2 at the extended timeline tail

    /// Build 662 root cause. The live position bus carries a `(media time,
    /// project frame)` pair and past the media end those are two different
    /// positions: `TimelinePlayerSync.synchronizedTimelineState` clamps the time
    /// to the last decodable frame and keeps the dragged timeline frame. Every
    /// retained lane re-derived its frame from that clamped time, so the drag
    /// tail presented `media_total_frames` while the video-preview lane recorded
    /// the frame actually handed to the seek queue.
    ///
    /// 662 device numbers: `media_total_frames=101555`,
    /// `timeline_total_frames=101557`, drag target 101557, recorded
    /// `subtitle_frame_track=101555;video_preview=101557;
    /// waveform_clip_overlay=101555;waveform_panel=101555` (`lane_frame_span=2`).
    func testExtendedTailAnchorPresentsTheExactInputFrameOnEveryRetainedLane() {
        let mediaTotalFrames = 101_555
        let timelineTotalFrames = 101_557
        let mediaClampedTime = FrameClockSync.time(for: mediaTotalFrames, fps: 60)

        let clock = TimelineRenderClock()
        var subtitleLaneFrames: [Int] = []
        var waveformLaneFrames: [Int] = []
        var laneOffsets: [CGFloat] = []
        let subtitleOwner = NSObject()
        let waveformOwner = NSObject()
        clock.setContentTranslationConsumer(owner: subtitleOwner) { _, input in
            subtitleLaneFrames.append(input.playheadFrame)
            laneOffsets.append(input.contentOffsetX)
        }
        clock.setContentTranslationConsumer(owner: waveformOwner) { _, input in
            waveformLaneFrames.append(input.playheadFrame)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: timelineTotalFrames,
                fps: 60,
                segments: [],
                clips: []
            )
        )

        // Pre-fix behavior, still the fail-closed path for a caller with no
        // exact frame: the clamped time re-derives the media end.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 94_639.26,
            viewportWidth: 1_366,
            fallbackTime: mediaClampedTime,
            isPlaying: false
        )
        XCTAssertEqual(
            subtitleLaneFrames.last,
            mediaTotalFrames,
            "a time-only anchor cannot express the two frames past the media"
        )

        // The drag publishes the same clamped time with its exact input frame.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 94_639.26,
            viewportWidth: 1_366,
            fallbackTime: mediaClampedTime,
            fallbackFrame: timelineTotalFrames,
            isPlaying: false
        )
        XCTAssertEqual(subtitleLaneFrames.last, timelineTotalFrames)
        XCTAssertEqual(waveformLaneFrames.last, timelineTotalFrames)
        XCTAssertNotEqual(
            subtitleLaneFrames.last,
            mediaTotalFrames,
            "662 left every retained lane two frames behind the input frame"
        )

        // Frame and translation must come from that same one position, so the
        // fixed-center offset matches a pure anchor at the input frame's time.
        let exactAnchorOffset = laneOffsets.last
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 94_639.26,
            viewportWidth: 1_366,
            fallbackTime: FrameClockSync.time(for: timelineTotalFrames, fps: 60),
            isPlaying: false
        )
        XCTAssertEqual(
            exactAnchorOffset ?? .nan,
            laneOffsets.last ?? .nan,
            accuracy: 0.000_1,
            "the lane translation must follow the same frame it presents"
        )
    }

    /// The four-lane drag comparison itself: the three retained lanes and the
    /// video-preview seek request must agree on the drag's input frame at the
    /// extended tail, with the exact span still 0. The mutation arm re-runs the
    /// same comparison with the pre-fix lane frames and must fail, so this pin
    /// can never be satisfied by relaxing the span.
    @MainActor
    func testDragTailFourLaneComparisonMatchesTheVideoPreviewRequestedFrame() {
        let mediaTotalFrames = 101_555
        let timelineTotalFrames = 101_557
        let mediaClampedTime = FrameClockSync.time(for: mediaTotalFrames, fps: 60)
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: timelineTotalFrames,
            fps: 60,
            segments: [],
            clips: []
        )

        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }

        let clock = TimelineRenderClock()
        let clockInstanceID = clock.instanceID
        let owner = NSObject()
        clock.setContentTranslationConsumer(owner: owner) { _, input in
            for role in [
                "subtitle_frame_track",
                "waveform_panel",
                TimelineLiveSurfacePresentationPolicy.clipLaneRole
            ] {
                ledger.record(
                    role: role,
                    projectFrame: input.playheadFrame,
                    contentOffsetX: input.contentOffsetX,
                    isPlaying: input.isPlaying,
                    clockInstanceID: clockInstanceID
                )
            }
        }
        clock.updateSnapshot(snapshot)

        // One drag input frame: retained lanes through the clock, video preview
        // through the seek request the same tick issues.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 94_639.26,
            viewportWidth: 1_366,
            fallbackTime: mediaClampedTime,
            fallbackFrame: timelineTotalFrames,
            isPlaying: false
        )
        ledger.recordVideoPreviewSeekRequest(
            frame: timelineTotalFrames,
            isPlaying: false
        )

        #if DEBUG
        let samples = ledger.laneSamplesForTesting
        XCTAssertEqual(samples.count, 4, "all four lanes must be compared")
        XCTAssertTrue(
            samples.contains {
                $0.role == TimelineLiveSurfacePresentationPolicy
                    .videoPreviewLaneRole
                    && $0.projectFrame == timelineTotalFrames
            }
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.frameSpan(samples),
            0,
            "the drag tail must present one project frame on every surface"
        )
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples)
        )

        // Mutation: the pre-fix retained lane frames against the same request.
        let regressedSamples = samples.map { sample in
            sample.role == TimelineLiveSurfacePresentationPolicy
                .videoPreviewLaneRole
                ? sample
                : TimelineRetainedLaneFrameSample(
                    role: sample.role,
                    projectFrame: mediaTotalFrames,
                    contentOffsetX: sample.contentOffsetX,
                    clockInstanceID: sample.clockInstanceID
                )
        }
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.frameSpan(regressedSamples),
            2,
            "662's shape is exactly timeline_total_frames - media_total_frames"
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(regressedSamples),
            "the exact span must stay 0; this must never be tolerated"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedFrameSpan(isPlaying: false),
            0
        )
        ledger.evaluateForTesting()
        #endif
    }

    /// A playing anchor is the base of a per-vsync extrapolation, so it must
    /// keep its sub-frame time; only paused anchors quantize to the exact frame.
    func testAnchorPolicyQuantizesPausedInputOnlyAndFailsClosed() {
        XCTAssertEqual(
            TimelineRetainedLaneFrameAnchorPolicy.anchorTime(
                fallbackTime: 2.004,
                fallbackFrame: 60,
                fps: 30,
                isPlaying: true
            ),
            2.004,
            accuracy: 0.000_000_1,
            "quantizing a playback anchor injects half-frame extrapolation jitter"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameAnchorPolicy.anchorTime(
                fallbackTime: 2.004,
                fallbackFrame: 60,
                fps: 30,
                isPlaying: false
            ),
            2,
            accuracy: 0.000_000_1
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameAnchorPolicy.anchorTime(
                fallbackTime: 7.5,
                fallbackFrame: nil,
                fps: 30,
                isPlaying: false
            ),
            7.5,
            accuracy: 0.000_000_1,
            "a caller with no exact frame keeps the time-derived behavior"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameAnchorPolicy.anchorTime(
                fallbackTime: 7.5,
                fallbackFrame: -3,
                fps: 30,
                isPlaying: false
            ),
            7.5,
            accuracy: 0.000_000_1
        )
    }

    // MARK: - 663: playback-edge lane state and lane record age

    /// Build 663 field record 23:25:12.426Z: `subtitle_frame_track=50923`
    /// (clock 1, still wall-clock extrapolating 808 ms past the stop toggle,
    /// `idle_state=stale_playback_anchor`, `status=stall_gap_exceeded`) against
    /// `waveform_panel=50892;waveform_clip_overlay=50892` (clock 2, already
    /// stopped at the true stop frame). The ledger labelled it `paused_exact`
    /// from whichever lane recorded last, so the record could not say that the
    /// two lanes disagreed about playback itself.
    ///
    /// The arm is now derived from the compared samples and requires EVERY lane
    /// to have been sampled while playing. That is strictly stricter: it can
    /// only move a record from the tolerant arm to the exact one.
    func testMixedPlaybackStateStaysOnTheExactArmAndIsNamed() {
        let stillExtrapolating = TimelineRetainedLaneFrameSample(
            role: "subtitle_frame_track",
            projectFrame: 50_923,
            contentOffsetX: -1_000,
            clockInstanceID: 1,
            isPlaying: true
        )
        let alreadyStopped = [
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 50_892,
                contentOffsetX: -1_000,
                clockInstanceID: 2,
                isPlaying: false
            ),
            TimelineRetainedLaneFrameSample(
                role: TimelineLiveSurfacePresentationPolicy.clipLaneRole,
                projectFrame: 50_892,
                contentOffsetX: -1_000,
                clockInstanceID: 2,
                isPlaying: false
            )
        ]
        let mixed = [stillExtrapolating] + alreadyStopped

        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.hasMixedPlaybackState(mixed)
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.usesPlaybackTolerance(mixed),
            "one lane still claiming playback must not buy playback tolerance"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.frameSpan(mixed),
            31,
            "663's stop-edge span"
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                mixed,
                isPlaying: TimelineRetainedLaneFrameSyncPolicy
                    .usesPlaybackTolerance(mixed)
            )
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.playbackStateFieldValue(mixed),
            "subtitle_frame_track=1;waveform_clip_overlay=0;waveform_panel=0"
        )

        // Genuine playback on every lane keeps the documented tolerant arm.
        let allPlaying = mixed.map {
            TimelineRetainedLaneFrameSample(
                role: $0.role,
                projectFrame: $0.projectFrame,
                contentOffsetX: $0.contentOffsetX,
                clockInstanceID: $0.clockInstanceID,
                isPlaying: true
            )
        }
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.usesPlaybackTolerance(allPlaying)
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.hasMixedPlaybackState(allPlaying)
        )
        // Even then 31 frames is far outside the one-frame quantization arm.
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(
                allPlaying,
                isPlaying: true
            )
        )
        // A paused drag is unchanged by any of this.
        let pausedDrag = mixed.map {
            TimelineRetainedLaneFrameSample(
                role: $0.role,
                projectFrame: 50_892,
                contentOffsetX: $0.contentOffsetX,
                clockInstanceID: $0.clockInstanceID,
                isPlaying: false
            )
        }
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.usesPlaybackTolerance(pausedDrag)
        )
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(pausedDrag)
        )
    }

    /// Build 663 record 23:24:56.086Z compared `subtitle_frame_track=0`
    /// (age 29817.59 ms, record count 3) against `waveform_panel=48083`
    /// (age 24.96 ms). The span was real — the subtitle page was genuinely still
    /// at 0 on screen — but nothing in the record named the age that explains
    /// it. Naming the stale lane must not excuse it.
    func testStaleLaneRolesAreNamedWithoutBeingExcusedFromTheComparison() {
        let ages = [
            "subtitle_frame_track": 29_817.59,
            "waveform_clip_overlay": 24.95,
            "waveform_panel": 24.96
        ]
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.staleLaneRoles(
                ageMillisecondsByRole: ages
            ),
            ["subtitle_frame_track"]
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.staleLaneReportingWindow,
            0.25,
            accuracy: 0.000_1
        )
        // Same-tick ages (663 record 23:25:11.851Z) name nothing.
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.staleLaneRoles(
                ageMillisecondsByRole: [
                    "subtitle_frame_track": 148.76,
                    "waveform_clip_overlay": 147.46,
                    "waveform_panel": 147.46,
                    "video_preview": 4.72
                ]
            ).isEmpty
        )
        // The stale lane still fails the comparison it is named in.
        let staleSubtitleLane = [
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 0,
                contentOffsetX: 0,
                clockInstanceID: 1
            ),
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 48_083,
                contentOffsetX: 0,
                clockInstanceID: 2
            )
        ]
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(staleSubtitleLane),
            "an aged lane record is still the frame that lane is displaying"
        )
    }

    /// The four new 663 fields must actually reach the field log, and the exact
    /// arm must stay exact.
    func testLaneRecordEmitsPlaybackStateAndAgeAttributionFields() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let ledger = try XCTUnwrap(
            source.range(of: "final class TimelineRetainedLaneFrameSyncLedger")
        )
        let body = String(source[ledger.lowerBound ..< source.endIndex])
        XCTAssertTrue(body.contains("\"lane_playing_states\": .string("))
        XCTAssertTrue(
            body.contains("\"lane_playback_state_mixed\": .bool(lanePlaybackStateMixed)")
        )
        XCTAssertTrue(body.contains("\"stale_lane_roles\": .string("))
        XCTAssertTrue(body.contains("\"lane_max_age_ms\": .double("))
        XCTAssertTrue(
            body.contains(".usesPlaybackTolerance(samples)"),
            "the arm must come from the compared samples, not the last recorder"
        )
        XCTAssertTrue(
            body.contains("isPlaying: isPlaying"),
            "every lane sample carries its own playback state"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedFrameSpan,
            0,
            "attribution fields must never move the exact span"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedPlaybackFrameSpan,
            1
        )
    }

    /// Structural pin: the live position publisher and the idle settle must both
    /// hand the clock the exact project frame. Dropping either argument silently
    /// restores the 662 tail divergence with no failing unit test.
    func testLivePositionAndIdleSettleCarryTheExactFrameToTheSharedAnchor() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )
        let sync = try XCTUnwrap(
            source.range(of: "    private func syncSpineIdleState(")
        )
        let bodyStart = try XCTUnwrap(
            source.range(
                of: "    var body: some View {",
                range: sync.upperBound ..< source.endIndex
            )
        )
        let syncBody = String(source[sync.upperBound ..< bodyStart.lowerBound])
        XCTAssertTrue(
            syncBody.contains("fallbackTime: currentTime"),
            "outside a gesture the committed time is still the correct anchor"
        )
        XCTAssertTrue(
            syncBody.contains("fallbackFrame: videoState.currentFrame"),
            "the committed frame is not clamped to the media, so it must lead"
        )

        let receive = try XCTUnwrap(
            source.range(of: "            .onReceive(playTimePublisher")
        )
        let invalidating = try XCTUnwrap(
            source.range(
                of: "    private func invalidatingContent(",
                range: receive.upperBound ..< source.endIndex
            )
        )
        let receiveBody = String(
            source[receive.upperBound ..< invalidating.lowerBound]
        )
        XCTAssertTrue(
            receiveBody.contains("fallbackTime: timeInfo.currentTime"),
            "playback still anchors on the published sub-frame time"
        )
        XCTAssertTrue(
            receiveBody.contains("fallbackFrame: timeInfo.currentFrame"),
            "every retained lane must consume the published input frame"
        )
    }

    /// The 0-reset half of 660: after the first drag committed to frame 0, the
    /// waveform lanes sat on 0 for the whole *next* drag. Both halves are the
    /// same mechanism — the lane presenting the committed frame — so the pin
    /// walks a second gesture that starts from a committed 0.
    func testCommittedZeroCannotPinTheWaveformLanesThroughTheNextDrag() {
        let clock = TimelineRenderClock()
        var presentedFrames: [Int] = []
        let owner = NSObject()
        clock.setContentTranslationConsumer(owner: owner) { _, input in
            presentedFrames.append(input.playheadFrame)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 101_419,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        // Release of the previous drag committed frame 0.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 0,
            isPlaying: false
        )
        XCTAssertEqual(presentedFrames.last, 0)

        // Second gesture: 639 -> 57731, each input followed by the surface
        // reconfiguration that used to rewind the clock.
        var lastLiveFrame = 0
        for frame in stride(from: 639, through: 57_731, by: 5_326) {
            clock.updateViewport(
                contentOffsetX: 0,
                contentWidth: 1_366,
                viewportWidth: 1_366,
                fallbackTime: Double(frame) / 30.0,
                isPlaying: false
            )
            clock.updateViewportGeometry(
                contentOffsetX: 0,
                contentWidth: 1_366,
                viewportWidth: 1_366,
                isPlaying: false
            )
            lastLiveFrame = frame
            XCTAssertEqual(
                presentedFrames.last,
                frame,
                "every input frame must reach the waveform lane"
            )
            XCTAssertNotEqual(
                presentedFrames.last,
                0,
                "a lane pinned to the committed 0 is the 660 regression"
            )
        }
        XCTAssertEqual(presentedFrames.last, lastLiveFrame)
    }

    /// Structural pin: the waveform GPU surface may own geometry, never the
    /// shared time anchor. If this assertion is ever relaxed the lanes go
    /// release-only again with no failing unit test.
    func testWaveformGPUSceneHostNeverWritesTheSharedTimeAnchorOnUpdate() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        let updateUIView = try XCTUnwrap(
            source.range(of: "    func updateUIView(\n        _ view: TimelineWaveformGPUSceneUIView,")
        )
        let dismantle = try XCTUnwrap(
            source.range(
                of: "    static func dismantleUIView(",
                range: updateUIView.upperBound ..< source.endIndex
            )
        )
        let body = String(source[updateUIView.upperBound ..< dismantle.lowerBound])
        XCTAssertTrue(
            body.contains("renderClock.updateViewportGeometry("),
            "reconfiguration updates geometry only"
        )
        XCTAssertFalse(
            body.contains("fallbackTime:"),
            "the committed model time must never become the shared live anchor"
        )
        XCTAssertFalse(
            body.contains("renderClock.updateViewport(\n"),
            "only the live position publisher owns the time anchor"
        )

        // Attach-time seeding stays allowed, but only for a clock that has no
        // anchor at all, so a mid-gesture remount cannot rewind its siblings.
        let makeUIView = try XCTUnwrap(source.range(of: "    func makeUIView(context: Context)"))
        let makeBody = String(source[makeUIView.upperBound ..< updateUIView.lowerBound])
        XCTAssertTrue(makeBody.contains("renderClock.seedViewport("))
        XCTAssertFalse(makeBody.contains("renderClock.updateViewport("))
    }

    /// The idle re-sync on the ruler/subtitle canvases carries the same
    /// committed time, so it takes the same geometry-only path while a physical
    /// gesture is in flight.
    func testIdleSpineSyncKeepsGeometryButNotTheCommittedTimeDuringAGesture() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )
        let sync = try XCTUnwrap(
            source.range(of: "    private func syncSpineIdleState(")
        )
        let body = try XCTUnwrap(
            source.range(
                of: "    var body: some View {",
                range: sync.upperBound ..< source.endIndex
            )
        )
        let syncBody = String(source[sync.upperBound ..< body.lowerBound])
        XCTAssertTrue(
            syncBody.contains(
                "guard !BackgroundAnalysisInteractionGate.shared.isInteractionActive else {"
            )
        )
        XCTAssertTrue(
            syncBody.contains("spineRenderClock.updateViewportGeometry(")
        )
        XCTAssertTrue(
            syncBody.contains("fallbackTime: currentTime"),
            "outside a gesture the committed time is still the correct anchor"
        )
    }

    /// A clock keeps its own anchor once installed; the second surface to
    /// mount seeds geometry only.
    func testSeedViewportInstallsTheTimeAnchorExactlyOnce() {
        let clock = TimelineRenderClock()
        var frames: [Int] = []
        let owner = NSObject()
        clock.setContentTranslationConsumer(owner: owner) { _, input in
            frames.append(input.playheadFrame)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 3_000,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        XCTAssertFalse(clock.hasTimeAnchor)
        XCTAssertTrue(
            clock.seedViewport(
                contentOffsetX: 0,
                contentWidth: 900,
                viewportWidth: 300,
                fallbackTime: 10,
                isPlaying: false
            ),
            "a clock with no time at all accepts the first seed"
        )
        XCTAssertTrue(clock.hasTimeAnchor)
        XCTAssertEqual(frames.last, 300)

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 300,
            fallbackTime: 20,
            isPlaying: false
        )
        XCTAssertEqual(frames.last, 600)

        XCTAssertFalse(
            clock.seedViewport(
                contentOffsetX: 0,
                contentWidth: 900,
                viewportWidth: 300,
                fallbackTime: 10,
                isPlaying: false
            ),
            "a remount must not reinstall an older anchor"
        )
        XCTAssertEqual(
            frames.last,
            600,
            "the remount refreshed geometry and kept the live frame"
        )
    }

    /// Lane forensics only: naming the clock behind each lane must not change
    /// what counts as synchronized.
    func testLaneRecordsCarryTheirRenderClockIdentityWithoutRelaxingTheCheck() {
        let clockA = TimelineRenderClock()
        let clockB = TimelineRenderClock()
        XCTAssertNotEqual(
            clockA.instanceID,
            clockB.instanceID,
            "each canvas clock needs its own identity for the field log"
        )

        let samples = [
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5,
                clockInstanceID: clockB.instanceID
            ),
            TimelineRetainedLaneFrameSample(
                role: "waveform_clip_overlay",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5,
                clockInstanceID: clockB.instanceID
            ),
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 13_440,
                contentOffsetX: -38_179.5,
                clockInstanceID: clockA.instanceID
            )
        ]
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.clockFieldValue(samples),
            "subtitle_frame_track=\(clockA.instanceID);"
                + "waveform_clip_overlay=\(clockB.instanceID);"
                + "waveform_panel=\(clockB.instanceID)"
        )
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples),
            "two clocks presenting one frame is still synchronized"
        )

        // The verifier stays exactly as strict: one frame of divergence fails
        // even when every lane shares a clock.
        let diverged = [
            samples[0],
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 13_441,
                contentOffsetX: -38_179.5,
                clockInstanceID: clockB.instanceID
            )
        ]
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(diverged)
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedFrameSpan,
            0
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.allowedPlaybackFrameSpan,
            1
        )
    }

    /// 664 failed drag sync on records where every lane agreed on the frame and
    /// the verdict came entirely from the translation span, with no way to name
    /// the outlier lane. The per-lane offsets must be readable on their own.
    func testLaneRecordsPublishEachLaneTranslationBesideTheSpan() {
        let samples = [
            TimelineRetainedLaneFrameSample(
                role: "waveform_panel",
                projectFrame: 50_709,
                contentOffsetX: 46_636.17
            ),
            TimelineRetainedLaneFrameSample(
                role: "subtitle_frame_track",
                projectFrame: 50_709,
                contentOffsetX: 0
            ),
            TimelineRetainedLaneFrameSample(
                role: "video_preview",
                projectFrame: 50_709,
                contentOffsetX: 0,
                participatesInTranslationComparison: false
            )
        ]

        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.contentOffsetFieldValue(samples),
            "subtitle_frame_track=0.00;video_preview=0.00*;waveform_panel=46636.17"
        )
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.frameSpan(samples),
            0,
            "the frames agree — the failure is translation only"
        )
        XCTAssertFalse(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples),
            "an agreeing frame does not excuse a diverged translation"
        )

        // A lane outside the comparison stays visible in the field but never
        // reaches the span, so `*` and "equal" can never be confused.
        XCTAssertEqual(
            TimelineRetainedLaneFrameSyncPolicy.contentOffsetSpan(samples),
            46_636.17,
            accuracy: 0.01
        )
    }

    /// End-to-end through the ledger: the real 660 topology is two clocks —
    /// one for the subtitle canvas, one for the waveform canvas that also
    /// reconfigures its Metal surface every update.
    @MainActor
    func testDragTickKeepsBothWaveformLanesOnTheSubtitleLaneFrame() {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }

        let subtitleClock = TimelineRenderClock()
        let waveformClock = TimelineRenderClock()
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 101_419,
            fps: 30,
            segments: [],
            clips: []
        )
        subtitleClock.updateSnapshot(snapshot)
        waveformClock.updateSnapshot(snapshot)

        let subtitleOwner = NSObject()
        let panelOwner = NSObject()
        let overlayOwner = NSObject()
        let subtitleClockID = subtitleClock.instanceID
        let waveformClockID = waveformClock.instanceID
        subtitleClock.setContentTranslationConsumer(owner: subtitleOwner) { _, input in
            ledger.record(
                role: "subtitle_frame_track",
                projectFrame: input.playheadFrame,
                contentOffsetX: input.contentOffsetX,
                isPlaying: input.isPlaying,
                clockInstanceID: subtitleClockID
            )
        }
        waveformClock.setContentTranslationConsumer(owner: panelOwner) { _, input in
            ledger.record(
                role: "waveform_panel",
                projectFrame: input.playheadFrame,
                contentOffsetX: input.contentOffsetX,
                isPlaying: input.isPlaying,
                clockInstanceID: waveformClockID
            )
        }
        waveformClock.setContentTranslationConsumer(owner: overlayOwner) { _, input in
            ledger.record(
                role: "waveform_clip_overlay",
                projectFrame: input.playheadFrame,
                contentOffsetX: input.contentOffsetX,
                isPlaying: input.isPlaying,
                clockInstanceID: waveformClockID
            )
        }
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.registerMountedLane(role: "waveform_panel")
        ledger.registerMountedLane(role: "waveform_clip_overlay")

        for frame in stride(from: 47_983, through: 193, by: -5_226) {
            let time = Double(frame) / 30.0
            // One live publish reaches every canvas.
            for clock in [subtitleClock, waveformClock] {
                clock.updateViewport(
                    contentOffsetX: 0,
                    contentWidth: 1_366,
                    viewportWidth: 1_366,
                    fallbackTime: time,
                    isPlaying: false
                )
            }
            // The waveform canvas then reconfigures its Metal surface inside
            // the same update pass, exactly where 660 lost the frame.
            waveformClock.updateViewportGeometry(
                contentOffsetX: 0,
                contentWidth: 1_366,
                viewportWidth: 1_366,
                isPlaying: false
            )

            #if DEBUG
            let samples = ledger.laneSamplesForTesting
            XCTAssertEqual(samples.count, 3)
            XCTAssertEqual(
                TimelineRetainedLaneFrameSyncPolicy.frameSpan(samples),
                0,
                "lane frames diverged at input frame \(frame)"
            )
            XCTAssertTrue(
                TimelineRetainedLaneFrameSyncPolicy.isSynchronized(samples)
            )
            XCTAssertEqual(
                Set(samples.map(\.projectFrame)),
                [frame]
            )
            #endif
        }
        #if DEBUG
        ledger.evaluateForTesting()
        #endif
    }

    func testRetainedContentUsesLayerOnlyForLiveTranslation() {
        XCTAssertEqual(
            TimelineLiveSurfacePresentationPolicy.transformRoute(
                isLiveTranslationActive: false
            ),
            .settledUIView
        )
        XCTAssertEqual(
            TimelineLiveSurfacePresentationPolicy.transformRoute(
                isLiveTranslationActive: true
            ),
            .liveCALayer
        )
    }

    func testPinchLayerTransformKeepsTheSharedCenterFrameFixed() {
        let residentWidth: CGFloat = 4_000
        let viewportWidth: CGFloat = 1_000
        let baseTranslationX: CGFloat = -1_200
        let scaleX: CGFloat = 1.75
        let translationX = TimelinePinchLayerTransformPolicy.layerTranslationX(
            baseTranslationX: baseTranslationX,
            residentWidth: residentWidth,
            viewportWidth: viewportWidth,
            scaleX: scaleX
        )

        for localX: CGFloat in [0, 800, 2_000, 3_800] {
            let layerProjectedX = residentWidth / 2
                + scaleX * (localX - residentWidth / 2)
                + translationX
            let expectedX = TimelinePinchLayerTransformPolicy.projectedScreenX(
                baseScreenX: localX + baseTranslationX,
                viewportWidth: viewportWidth,
                scaleX: scaleX
            )
            XCTAssertEqual(layerProjectedX, expectedX, accuracy: 0.000_1)
        }

        XCTAssertEqual(
            TimelinePinchLayerTransformPolicy.projectedScreenX(
                baseScreenX: viewportWidth / 2,
                viewportWidth: viewportWidth,
                scaleX: scaleX
            ),
            viewportWidth / 2,
            accuracy: 0.000_1
        )
        XCTAssertEqual(
            TimelinePinchLayerTransformPolicy.inverseOverlayScaleX(
                parentScaleX: 1.75
            ) * 1.75,
            1,
            accuracy: 0.000_1
        )
    }

    func testPinchCommitMaterializesOnlyAtTheFinalScaledWidth() {
        let expectedWidth =
            TimelinePinchCommitMaterializationPolicy.expectedContentWidth(
                baseContentWidth: 12_000,
                scaleX: 1.25
            )
        XCTAssertEqual(expectedWidth, 15_000)
        XCTAssertTrue(
            TimelinePinchCommitMaterializationPolicy.matchesCommittedWidth(
                expectedContentWidth: expectedWidth,
                candidateContentWidth: 15_000.25,
                displayScale: 2
            )
        )
        XCTAssertFalse(
            TimelinePinchCommitMaterializationPolicy.matchesCommittedWidth(
                expectedContentWidth: expectedWidth,
                candidateContentWidth: 14_900,
                displayScale: 2
            )
        )
        XCTAssertEqual(
            TimelinePinchLayerTransformPolicy.frameBudgetMilliseconds,
            1_000.0 / 240.0,
            accuracy: 0.000_001
        )
    }

    func testGlobalViewportChromeUsesTheSamePinchScaleAroundProjectFrame() {
        let projected =
            TimelinePinchGlobalViewportProjectionPolicy.projectedRange(
                baseStart: 0.20,
                baseEnd: 0.60,
                anchor: 0.40,
                scaleX: 2
            )
        XCTAssertEqual(projected.start, 0.30, accuracy: 0.000_001)
        XCTAssertEqual(projected.end, 0.50, accuracy: 0.000_001)

        let projectStart =
            TimelinePinchGlobalViewportProjectionPolicy.projectedRange(
                baseStart: 0,
                baseEnd: 0.40,
                anchor: 0,
                scaleX: 2
            )
        XCTAssertEqual(projectStart.start, 0, accuracy: 0.000_001)
        XCTAssertEqual(projectStart.end, 0.20, accuracy: 0.000_001)
    }

    func testPhysicalTouchGateKeepsRetainedTranslationLiveWithoutHandleMode() {
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.isLive(
                declaredLive: false,
                physicalInteractionGateActive: true
            )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy.isLive(
                declaredLive: true,
                physicalInteractionGateActive: false
            )
        )
        XCTAssertFalse(
            TimelineLiveSurfacePresentationPolicy.isLive(
                declaredLive: false,
                physicalInteractionGateActive: false
            )
        )
    }

    func testEveryDistinctInputFrameCanReachLatestOnlyVideoPreviewQueue() {
        XCTAssertEqual(
            TimelineLiveSurfacePresentationPolicy
                .videoPreviewInputDispatchInterval,
            0
        )
        XCTAssertEqual(
            TimelineLiveSurfacePresentationPolicy.videoPreviewInputFrameDelta,
            1
        )
    }

    func testRetainedContentFreezesUnchangedIdentityDuringLiveTranslation() {
        let identity = TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 500,
            committedFrame: 480,
            totalFrames: 1_000,
            ownerIdentity: AnyHashable("subtitle-a"),
            contentInvalidationID: nil,
            activeSubtitleText: "A",
            documentVersion: 1
        )

        XCTAssertFalse(
            TimelineLiveSurfacePresentationPolicy
                .shouldRefreshMaterializedContent(
                    isLiveTranslationActive: true,
                    currentIdentity: identity,
                    materializedIdentity: identity
                )
        )
    }

    func testRetainedContentRefreshesChangedIdentityDuringLiveTranslation() {
        let previous = TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 500,
            committedFrame: 480,
            totalFrames: 1_000,
            ownerIdentity: AnyHashable("subtitle-a"),
            contentInvalidationID: nil,
            activeSubtitleText: "A",
            documentVersion: 1
        )
        let committedRelease = TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 620,
            committedFrame: 620,
            totalFrames: 1_000,
            ownerIdentity: AnyHashable("subtitle-b"),
            contentInvalidationID: nil,
            activeSubtitleText: "B",
            documentVersion: 1
        )

        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy
                .shouldRefreshMaterializedContent(
                    isLiveTranslationActive: true,
                    currentIdentity: committedRelease,
                    materializedIdentity: previous
                )
        )
        XCTAssertTrue(
            TimelineLiveSurfacePresentationPolicy
                .shouldRefreshMaterializedContent(
                    isLiveTranslationActive: false,
                    currentIdentity: previous,
                    materializedIdentity: previous
                )
        )
    }

    func testCommittedIdleFrameReanchorsBeforeFirstChangedInput() {
        XCTAssertTrue(
            TimelinePlaybackContentWindowRefreshPolicy
                .shouldAdoptCommittedFrameAsAnchor(isInteractionActive: false)
        )
        XCTAssertFalse(
            TimelinePlaybackContentWindowRefreshPolicy
                .shouldAdoptCommittedFrameAsAnchor(isInteractionActive: true)
        )
    }

    func testRetainedLayerGeometryKeepsFixedCenterEdgesAndExactOffset() {
        XCTAssertEqual(
            TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: 683,
                contentWidth: 96_000,
                viewportWidth: 1_366
            ),
            683
        )
        XCTAssertEqual(
            TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: -47_317,
                contentWidth: 96_000,
                viewportWidth: 1_366
            ),
            -47_317
        )
        XCTAssertEqual(
            TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: -95_317,
                contentWidth: 96_000,
                viewportWidth: 1_366
            ),
            -95_317
        )
        XCTAssertEqual(
            TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: 900,
                contentWidth: 96_000,
                viewportWidth: 1_366
            ),
            683
        )
        XCTAssertEqual(
            TimelineRetainedContentLayerGeometry.visualOffsetX(
                contentOffsetX: -96_000,
                contentWidth: 96_000,
                viewportWidth: 1_366
            ),
            -95_317
        )

        let residentWindow =
            TimelineRetainedContentLayerGeometry.residentWindow(
                contentOffsetX: -47_317,
                contentWidth: 96_000,
                viewportWidth: 1_366,
                residentViewportCount: AdaptiveRetainedPageCapacityPolicy
                    .minimumResidentViewportCount
            )
        XCTAssertEqual(residentWindow.originX, 45_268)
        XCTAssertEqual(residentWindow.width, 5_464)
        let hostTranslationX =
            TimelineRetainedContentLayerGeometry.hostTranslationX(
                contentOffsetX: -47_317,
                contentWidth: 96_000,
                viewportWidth: 1_366,
                residentWindow: residentWindow
            )
        XCTAssertEqual(hostTranslationX, -2_049)
        XCTAssertEqual(
            TimelineRetainedContentLayerGeometry.logicalContentOffsetX(
                hostTranslationX: hostTranslationX,
                residentWindow: residentWindow
            ),
            -47_317
        )
    }

    // MARK: - Directional retained content layer geometry

    private static let directionalContentWidth: CGFloat = 96_000
    private static let directionalViewportWidth: CGFloat = 1_366
    private static let directionalCapacities: [CGFloat] = [4, 5, 6, 7, 8, 9, 10]

    private static func directionalWindow(
        contentOffsetX: CGFloat,
        capacity: CGFloat,
        direction: SubtitleSegmentMaterializationDirection?
    ) -> TimelineRetainedContentLayerWindow {
        TimelineRetainedContentLayerGeometry.residentWindow(
            contentOffsetX: contentOffsetX,
            contentWidth: directionalContentWidth,
            viewportWidth: directionalViewportWidth,
            residentViewportCount: capacity,
            direction: direction
        )
    }

    /// The one containment predicate every case below is judged by: the visible
    /// viewport must lie completely inside the retained layer's clip.
    private static func containsVisibleViewport(
        _ window: TimelineRetainedContentLayerWindow,
        contentOffsetX: CGFloat,
        contentWidth: CGFloat = directionalContentWidth,
        viewportWidth: CGFloat = directionalViewportWidth
    ) -> Bool {
        let visibleOriginX = min(
            max(0, -contentOffsetX),
            max(0, contentWidth - viewportWidth)
        )
        return window.originX <= visibleOriginX + 0.000_1
            && window.originX + window.width
                >= visibleOriginX + viewportWidth - 0.000_1
    }

    /// Idle/unknown must stay byte-identical to the shipping symmetric
    /// geometry: no caller that supplies no direction may move by one point.
    func testRetainedLayerWindowIsByteIdenticalToTheSymmetricPageWhenIdle() {
        for capacity in Self.directionalCapacities {
            let symmetricPad = AdaptiveRetainedPageCapacityPolicy
                .trailingPaddingViewportCount(residentViewportCount: capacity)
            for contentOffsetX in stride(
                from: CGFloat(0), through: -95_000, by: -4_750
            ) {
                let expectedWidth = min(
                    Self.directionalContentWidth,
                    Self.directionalViewportWidth * capacity
                )
                let visibleOriginX = min(
                    max(0, -contentOffsetX),
                    Self.directionalContentWidth - Self.directionalViewportWidth
                )
                let expectedOriginX = min(
                    max(
                        0,
                        visibleOriginX
                            - Self.directionalViewportWidth * symmetricPad
                    ),
                    Self.directionalContentWidth - expectedWidth
                )

                let idleDirections: [SubtitleSegmentMaterializationDirection?] =
                    [nil, .stationary]
                for direction in idleDirections {
                    let window = Self.directionalWindow(
                        contentOffsetX: contentOffsetX,
                        capacity: capacity,
                        direction: direction
                    )
                    XCTAssertEqual(window.originX, expectedOriginX)
                    XCTAssertEqual(window.width, expectedWidth)
                }
            }
        }
    }

    /// The placement/clip now moves with the travel direction, and it reads the
    /// SAME split the waveform pixel window rasterises with. A divergence here
    /// is exactly the "rasterised then clipped away" defect.
    func testRetainedLayerWindowMatchesTheWaveformRefillWindowInEveryDirection()
        throws {
        for capacity in Self.directionalCapacities {
            for direction: SubtitleSegmentMaterializationDirection in [
                .towardLaterFrames, .towardEarlierFrames, .stationary
            ] {
                for contentOffsetX in stride(
                    from: CGFloat(-2_000), through: -93_000, by: -4_550
                ) {
                    let window = Self.directionalWindow(
                        contentOffsetX: contentOffsetX,
                        capacity: capacity,
                        direction: direction
                    )
                    let pixelWindow = try XCTUnwrap(
                        WaveformRetainedRenderWindowPolicy
                            .centeredResidentPixelWindow(
                                contentOffsetX: contentOffsetX,
                                viewportWidth: Self.directionalViewportWidth,
                                contentWidth: Self.directionalContentWidth,
                                residentViewportCount: capacity,
                                direction: direction
                            )
                    )
                    XCTAssertEqual(window.originX, pixelWindow.startX)
                    XCTAssertEqual(window.width, pixelWindow.width)
                }
            }
        }
    }

    /// Forward spends the budget ahead, backward spends it behind, and neither
    /// changes how many bytes the page costs.
    func testRetainedLayerWindowSpendsTheBudgetInTheTravelDirection() {
        let contentOffsetX: CGFloat = -47_317
        for capacity in Self.directionalCapacities {
            let forward = Self.directionalWindow(
                contentOffsetX: contentOffsetX,
                capacity: capacity,
                direction: .towardLaterFrames
            )
            let backward = Self.directionalWindow(
                contentOffsetX: contentOffsetX,
                capacity: capacity,
                direction: .towardEarlierFrames
            )
            let symmetric = Self.directionalWindow(
                contentOffsetX: contentOffsetX,
                capacity: capacity,
                direction: .stationary
            )

            XCTAssertEqual(forward.width, symmetric.width)
            XCTAssertEqual(backward.width, symmetric.width)
            XCTAssertGreaterThanOrEqual(forward.originX, symmetric.originX)
            XCTAssertLessThanOrEqual(backward.originX, symmetric.originX)
            if capacity > AdaptiveRetainedPageCapacityPolicy
                .minimumResidentViewportCount {
                XCTAssertGreaterThan(forward.originX, symmetric.originX)
                XCTAssertLessThan(backward.originX, symmetric.originX)
            }
        }
        // The exact baseline numbers: 1.5 symmetric viewports become 1 trailing
        // forward viewport and 2 trailing backward viewports.
        XCTAssertEqual(
            Self.directionalWindow(
                contentOffsetX: contentOffsetX,
                capacity: 4,
                direction: .towardLaterFrames
            ).originX,
            45_951
        )
        XCTAssertEqual(
            Self.directionalWindow(
                contentOffsetX: contentOffsetX,
                capacity: 4,
                direction: .stationary
            ).originX,
            45_268
        )
        XCTAssertEqual(
            Self.directionalWindow(
                contentOffsetX: contentOffsetX,
                capacity: 4,
                direction: .towardEarlierFrames
            ).originX,
            44_585
        )
    }

    /// Nothing may blank: every direction × capacity × offset combination keeps
    /// the visible viewport inside the clip, including at both content edges.
    func testRetainedLayerWindowNeverExcludesTheVisibleViewport() {
        var checkedCombinationCount = 0
        let allDirections: [SubtitleSegmentMaterializationDirection?] = [
            nil, .stationary, .towardLaterFrames, .towardEarlierFrames
        ]
        for capacity in Self.directionalCapacities {
            for direction in allDirections {
                for contentOffsetX in stride(
                    from: CGFloat(1_000), through: -97_000, by: -700
                ) {
                    let window = Self.directionalWindow(
                        contentOffsetX: contentOffsetX,
                        capacity: capacity,
                        direction: direction
                    )
                    checkedCombinationCount += 1
                    XCTAssertTrue(
                        Self.containsVisibleViewport(
                            window,
                            contentOffsetX: contentOffsetX
                        ),
                        "capacity=\(capacity) direction=\(String(describing: direction)) offset=\(contentOffsetX)"
                    )
                }
            }
        }
        XCTAssertGreaterThan(checkedCombinationCount, 3_000)
    }

    /// A page narrower than the whole content, and a content narrower than one
    /// page, are the two clamp edges the bias must not break.
    func testRetainedLayerWindowClampsAtBothContentEdgesForEveryDirection() {
        for direction: SubtitleSegmentMaterializationDirection in [
            .towardLaterFrames, .towardEarlierFrames, .stationary
        ] {
            // Content shorter than one resident page: one window, origin 0.
            let shortWindow = TimelineRetainedContentLayerGeometry.residentWindow(
                contentOffsetX: -100,
                contentWidth: 2_000,
                viewportWidth: 1_366,
                residentViewportCount: 10,
                direction: direction
            )
            XCTAssertEqual(shortWindow.originX, 0)
            XCTAssertEqual(shortWindow.width, 2_000)
            XCTAssertTrue(
                Self.containsVisibleViewport(
                    shortWindow,
                    contentOffsetX: -100,
                    contentWidth: 2_000,
                    viewportWidth: 1_366
                )
            )

            // Both content extremes of the long timeline.
            for contentOffsetX: CGFloat in [0, -Self.directionalContentWidth] {
                let window = Self.directionalWindow(
                    contentOffsetX: contentOffsetX,
                    capacity: 10,
                    direction: direction
                )
                XCTAssertTrue(
                    Self.containsVisibleViewport(
                        window,
                        contentOffsetX: contentOffsetX
                    )
                )
            }
            XCTAssertEqual(
                Self.directionalWindow(
                    contentOffsetX: 0,
                    capacity: 10,
                    direction: direction
                ).originX,
                0
            )
            XCTAssertEqual(
                Self.directionalWindow(
                    contentOffsetX: -Self.directionalContentWidth,
                    capacity: 10,
                    direction: direction
                ).originX,
                Self.directionalContentWidth - (Self.directionalViewportWidth * 10)
            )
        }
    }

    /// Instant reversal, driven through the real tracker rather than by naming
    /// a direction: pan forward until the window commits forward, then reverse
    /// on the very next sample. The viewport stays inside the clip on every
    /// sample of both legs.
    func testRetainedLayerWindowSurvivesAnInstantReversalThroughTheTracker() {
        for capacity in Self.directionalCapacities {
            let tracker = WaveformRetainedPageRefillDirectionTracker()
            var contentOffsetX: CGFloat = -40_000
            var committedForward = false
            var committedBackward = false

            func step() {
                let direction = tracker.direction(
                    contentOffsetX: contentOffsetX,
                    viewportWidth: Self.directionalViewportWidth,
                    contentWidth: Self.directionalContentWidth
                )
                if direction == .towardLaterFrames { committedForward = true }
                if direction == .towardEarlierFrames { committedBackward = true }
                let window = Self.directionalWindow(
                    contentOffsetX: contentOffsetX,
                    capacity: capacity,
                    direction: direction
                )
                XCTAssertTrue(
                    Self.containsVisibleViewport(
                        window,
                        contentOffsetX: contentOffsetX
                    ),
                    "capacity=\(capacity) direction=\(direction) offset=\(contentOffsetX)"
                )
            }

            for _ in 0..<24 {
                step()
                contentOffsetX -= 200
            }
            XCTAssertTrue(committedForward, "capacity=\(capacity)")
            // Instant reversal: no idle samples in between.
            for _ in 0..<24 {
                step()
                contentOffsetX += 200
            }
            XCTAssertTrue(committedBackward, "capacity=\(capacity)")
        }
    }

    /// The window is only re-placed when the retained page re-materializes, so
    /// a forward-biased page must also survive a reversal it has not yet been
    /// told about. The one-viewport trailing safety strip is that budget, and
    /// it holds for every capacity.
    func testForwardBiasedWindowKeepsAFullViewportOfStaleReversalRunway() {
        for capacity in Self.directionalCapacities {
            let anchorOffsetX: CGFloat = -47_317
            let staleWindow = Self.directionalWindow(
                contentOffsetX: anchorOffsetX,
                capacity: capacity,
                direction: .towardLaterFrames
            )
            let trailingPad = AdaptiveRetainedPageCapacityPolicy
                .trailingPaddingViewportCount(
                    residentViewportCount: capacity,
                    direction: .towardLaterFrames
                )
            XCTAssertGreaterThanOrEqual(trailingPad, 1)

            // Reverse a full viewport without re-placing the page.
            for step in stride(from: CGFloat(0), through: 1, by: 0.05) {
                let reversedOffsetX = anchorOffsetX
                    + Self.directionalViewportWidth * step
                XCTAssertTrue(
                    Self.containsVisibleViewport(
                        staleWindow,
                        contentOffsetX: reversedOffsetX
                    ),
                    "capacity=\(capacity) step=\(step)"
                )
            }
            // And a full viewport further forward, which is what the bias buys.
            for step in stride(from: CGFloat(0), through: 1, by: 0.05) {
                let advancedOffsetX = anchorOffsetX
                    - Self.directionalViewportWidth * step
                XCTAssertTrue(
                    Self.containsVisibleViewport(
                        staleWindow,
                        contentOffsetX: advancedOffsetX
                    ),
                    "capacity=\(capacity) step=\(step)"
                )
            }
        }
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

    // MARK: - TimelineRenderClockHealthGatePolicy

    func testHealthGatePolicyReportsOkBelowTheStallThreshold() {
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: 12.5,
                hadBackgroundTransition: false
            ),
            "ok"
        )
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: TimelineRenderClockHealthGatePolicy.stallGapThresholdMs - 0.1,
                hadBackgroundTransition: false
            ),
            "ok"
        )
    }

    func testHealthGatePolicyFailsTheExactBuild654RegressionGap() {
        // Known-stall reverse-verification: this exact max_tick_gap_ms
        // (1292x the 120Hz 8.333ms expected interval) was logged as "ok"
        // 995/995 times before this gate existed.
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: 10_765.3,
                hadBackgroundTransition: false
            ),
            "stall_gap_exceeded"
        )
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: TimelineRenderClockHealthGatePolicy.stallGapThresholdMs + 0.1,
                hadBackgroundTransition: false
            ),
            "stall_gap_exceeded"
        )
    }

    func testHealthGatePolicyClassifiesBackgroundTransitionsSeparately() {
        // A background/foreground cycle is reported distinctly, not
        // silently folded into "ok".
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: 5,
                hadBackgroundTransition: true
            ),
            "backgrounded"
        )
        // A genuine stall still wins over the background label if it somehow
        // survives the exclusion below — never silently swallowed.
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: 10_765.3,
                hadBackgroundTransition: true
            ),
            "stall_gap_exceeded"
        )
    }

    func testBackgroundTransitionExcludesGapFromStallCountersButCountsSeparately() {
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

        // Simulate the OS suspending CADisplayLink across a real background/
        // foreground cycle: a large wall-clock jump with no app pause() in
        // between (backgrounding stops the display link on its own, without
        // this clock ever hearing about it except through the notification).
        clock.simulateBackgroundTransitionForTesting()
        now += 12.0
        clock.tickForTesting()

        XCTAssertEqual(clock.backgroundTransitionCount, 1)
        XCTAssertEqual(clock.lateTickCount, 0, "the background gap must not be misreported as a late tick")
        XCTAssertEqual(
            clock.maxTickGapMs,
            0,
            "the background gap must be excluded from the stall gate, not merely tolerated by its threshold"
        )

        // A subsequent genuine foreground stall (no further backgrounding)
        // must still be caught by the same counters.
        now += 0.15
        clock.tickForTesting()

        XCTAssertGreaterThan(clock.maxTickGapMs, TimelineRenderClockHealthGatePolicy.stallGapThresholdMs)
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: clock.maxTickGapMs,
                hadBackgroundTransition: false
            ),
            "stall_gap_exceeded"
        )
    }

    func testClockHealthLogPolicyAllowsIdleCadenceTicks() {
        XCTAssertTrue(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 1,
                isRenderSpineEnabled: true,
                isInteractionActive: false
            )
        )
        XCTAssertTrue(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 60,
                isRenderSpineEnabled: true,
                isInteractionActive: false
            )
        )
        XCTAssertFalse(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 59,
                isRenderSpineEnabled: true,
                isInteractionActive: false
            )
        )
    }

    func testRetainedContentDoesNotRehostForFrameOnlyLiveTranslation() {
        let materialized = TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 500,
            committedFrame: 480,
            totalFrames: 1_000,
            ownerIdentity: AnyHashable("waveform"),
            contentInvalidationID: AnyHashable("peaks-v1"),
            activeSubtitleText: "A",
            documentVersion: 1
        )
        let nextInputFrame = TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 620,
            committedFrame: 480,
            totalFrames: 1_000,
            ownerIdentity: AnyHashable("waveform"),
            contentInvalidationID: AnyHashable("peaks-v1"),
            activeSubtitleText: "A",
            documentVersion: 1
        )

        // The host must keep the same rasterized page and move its layer from
        // the shared clock. Replacing the page here is the source of the
        // trackpad waveform wobble.
        XCTAssertFalse(
            TimelineLiveSurfacePresentationPolicy
                .shouldRefreshMaterializedContent(
                    isLiveTranslationActive: true,
                    currentIdentity: nextInputFrame,
                    materializedIdentity: materialized
                )
        )
    }

    func testClockHealthLogPolicySuppressesActiveInteractionTicks() {
        XCTAssertFalse(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 1,
                isRenderSpineEnabled: true,
                isInteractionActive: true
            )
        )
        XCTAssertFalse(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 60,
                isRenderSpineEnabled: true,
                isInteractionActive: true
            )
        )
    }

    func testClockHealthLogPolicyRequiresRenderSpine() {
        XCTAssertFalse(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 1,
                isRenderSpineEnabled: false,
                isInteractionActive: false
            )
        )
    }

    // MARK: - Stale playback claim (658 idle 120Hz burn)

    /// Contract 1: playback stop turns the clock idle.
    ///
    /// 658 device evidence (`handoff/01.06.26-658-*/reports/stt-baseline-full/
    /// automation-latest.jsonl`): after `video_playback_toggled(is_playing=
    /// false)` at 17:31:26.939, `timeline_render_clock_health` kept reporting
    /// `is_playing=true` with `tick_count` +60 every 500ms — a 120Hz display
    /// link running on an idle editor because nobody ever handed the clock
    /// `isPlaying: false`.
    func testStalePlaybackClaimIdlesTheDisplayLinkAfterTheLeaseExpires() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        var deliveredFrames: [Int] = []
        var deliveredPlayingFlags: [Bool] = []
        clock.setConsumer { _, input in
            deliveredFrames.append(input.playheadFrame)
            deliveredPlayingFlags.append(input.isPlaying)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 50_760,
                fps: 30,
                segments: [],
                clips: []
            )
        )

        // Last live publish before the stop: frame 3000 at 30fps.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 100,
            isPlaying: true
        )
        XCTAssertTrue(clock.isDisplayLinkActive)
        XCTAssertEqual(clock.idleState, .playing)

        // A tick inside the lease is ordinary playback and must be untouched.
        now += 0.1
        clock.displayLinkTickForTesting()
        XCTAssertTrue(clock.isDisplayLinkActive)
        XCTAssertEqual(clock.idleState, .playing)
        XCTAssertEqual(deliveredFrames.last, 3_003)
        XCTAssertEqual(deliveredPlayingFlags.last, true)

        // Playback stopped: the publisher stops renewing the claim while the
        // link keeps firing at the display cadence, exactly as on device.
        let latencyMs = driveDisplayLinkUntilIdle(
            clock,
            now: { now },
            advance: { now += $0 }
        )

        XCTAssertFalse(
            clock.isDisplayLinkActive,
            "the display link must be parked once the playing claim goes stale"
        )
        XCTAssertEqual(clock.idleState, .stalePlaybackAnchor)
        XCTAssertEqual(
            deliveredPlayingFlags.last,
            false,
            "consumers must end on a non-playing frame"
        )
        XCTAssertEqual(
            deliveredFrames.last,
            3_000,
            "the settle tick presents the last model anchor, not the wall-clock extrapolation"
        )
        XCTAssertNotEqual(
            deliveredFrames.last,
            3_021,
            "a stale playing claim also ran the project frame past the real stop position"
        )

        // 663 gate: stop -> parked link inside 500ms on a free main actor.
        XCTAssertNotNil(latencyMs, "the clock must park itself, not run forever")
        XCTAssertLessThan(latencyMs ?? .infinity, 500)
        XCTAssertLessThanOrEqual(
            latencyMs ?? .infinity,
            TimelineRenderClockPlaybackLeasePolicy
                .worstCaseIdleLatencyMs(fps: 30, displayFPS: 120)
        )
    }

    /// Drives the clock at a real display cadence and returns the elapsed ms
    /// from `since` to the parked link, or nil if it never parks. Stepping at
    /// the display rate matters: a single coarse jump would look like a
    /// main-actor stall, which the watchdog deliberately refuses to act on.
    @discardableResult
    private func driveDisplayLinkUntilIdle(
        _ clock: TimelineRenderClock,
        displayFPS: Double = 120,
        limitMs: Double = 5_000,
        now: () -> TimeInterval,
        advance: (TimeInterval) -> Void
    ) -> Double? {
        let step = 1.0 / displayFPS
        let since = now()
        while (now() - since) * 1_000.0 <= limitMs {
            advance(step)
            clock.displayLinkTickForTesting()
            if !clock.isDisplayLinkActive {
                return (now() - since) * 1_000.0
            }
        }
        return nil
    }

    /// Contract 2: resuming playback re-arms the clock on the same turn.
    func testPlaybackResumeImmediatelyRemountsTheIdledClock() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        var deliveredFrames: [Int] = []
        var deliveredPlayingFlags: [Bool] = []
        clock.setConsumer { _, input in
            deliveredFrames.append(input.playheadFrame)
            deliveredPlayingFlags.append(input.isPlaying)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 50_760,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 100,
            isPlaying: true
        )
        driveDisplayLinkUntilIdle(clock, now: { now }, advance: { now += $0 })
        XCTAssertFalse(clock.isDisplayLinkActive)

        // Resume.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 100,
            isPlaying: true
        )
        XCTAssertTrue(
            clock.isDisplayLinkActive,
            "resume must remount the link immediately, not after another lease"
        )
        XCTAssertEqual(clock.idleState, .playing)

        now += 0.1
        clock.displayLinkTickForTesting()
        XCTAssertTrue(clock.isDisplayLinkActive)
        XCTAssertEqual(deliveredPlayingFlags.last, true)
        XCTAssertEqual(deliveredFrames.last, 3_003)
    }

    /// Contract 3: a scrub never claims playback, so the watchdog can never
    /// gate it — every scrub input still delivers its exact frame while the
    /// clock is idle, no matter how long the editor sat still first.
    func testScrubTicksStillReachConsumersWhileTheClockIsIdle() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        var deliveredFrames: [Int] = []
        clock.setConsumer { _, input in
            deliveredFrames.append(input.playheadFrame)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 50_760,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 100,
            isPlaying: true
        )
        driveDisplayLinkUntilIdle(clock, now: { now }, advance: { now += $0 })
        XCTAssertEqual(clock.idleState, .stalePlaybackAnchor)

        // The stale-playback idle already withdrew the playing claim and
        // settled one tick exactly at the fallback anchor (time 100 -> frame
        // 3000). A scrub input that repeats that identical paused state is
        // deliberately deduplicated — "repeating an identical paused state
        // does no work and keeps the link parked" — while still ending on the
        // caller-settled idle label.
        let ticksBeforeIdenticalRepeat = clock.tickCount
        now += 20
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 100,
            isPlaying: false
        )
        XCTAssertEqual(
            clock.tickCount,
            ticksBeforeIdenticalRepeat,
            "an identical paused repeat manufactures no tick"
        )
        XCTAssertEqual(deliveredFrames.last, 3_000)
        XCTAssertFalse(clock.isDisplayLinkActive)
        XCTAssertEqual(clock.idleState, .settled)

        // Scrub from the idled clock: one exact frame per changed input, and
        // a long idle gap between inputs must not suppress any of them.
        for frame in stride(from: 3_030, through: 3_120, by: 30) {
            now += 20
            let ticksBefore = clock.tickCount
            clock.updateViewport(
                contentOffsetX: 0,
                contentWidth: 1_366,
                viewportWidth: 1_366,
                fallbackTime: Double(frame) / 30.0,
                isPlaying: false
            )
            XCTAssertEqual(
                clock.tickCount,
                ticksBefore + 1,
                "every scrub input that moves the frame still ticks the clock"
            )
            XCTAssertEqual(deliveredFrames.last, frame)
            XCTAssertFalse(clock.isDisplayLinkActive)
            XCTAssertEqual(
                clock.idleState,
                .settled,
                "an explicit caller settle owns the idle label"
            )
        }

        // The on-demand settling tick a reconfiguring surface asks for is
        // likewise never gated by the watchdog.
        let ticksBeforeSettle = clock.tickCount
        now += 45
        clock.requestSettlingTick()
        XCTAssertEqual(clock.tickCount, ticksBeforeSettle + 1)
        XCTAssertEqual(deliveredFrames.last, 3_120)
    }

    /// The background exclusion stays intact: the OS suspends the link and the
    /// position publisher together, so a background/foreground cycle must not
    /// look like a stale playing claim.
    func testBackgroundTransitionDoesNotIdleAGenuinelyPlayingClock() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 50_760,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 100,
            isPlaying: true
        )
        clock.simulateBackgroundTransitionForTesting()
        now += 12
        clock.displayLinkTickForTesting()

        XCTAssertTrue(
            clock.isDisplayLinkActive,
            "the background gap must not be charged to the playback lease"
        )
        XCTAssertEqual(clock.idleState, .playing)
        XCTAssertEqual(clock.maxTickGapMs, 0)
        XCTAssertEqual(clock.lateTickCount, 0)

        // The exclusion is one tick wide, not a permanent bypass: playback
        // that really did end while backgrounded still idles afterwards.
        driveDisplayLinkUntilIdle(clock, now: { now }, advance: { now += $0 })
        XCTAssertFalse(clock.isDisplayLinkActive)
        XCTAssertEqual(clock.idleState, .stalePlaybackAnchor)
    }

    // MARK: - TimelineRenderClockPlaybackLeasePolicy

    func testPlaybackLeasePolicyKeepsAFreshPlayingClaimRunning() {
        let lease = TimelineRenderClockPlaybackLeasePolicy.leaseMs(fps: 30)
        XCTAssertEqual(lease, 1_000.0 / 30.0 * 8, accuracy: 0.0001)
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 33.4,
                msSinceLastTick: 8.3,
                fps: 30
            ),
            "one ordinary missed publish is not a stale claim"
        )
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: lease,
                msSinceLastTick: 8.3,
                fps: 30
            ),
            "the lease boundary itself still belongs to playback"
        )
        XCTAssertTrue(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: lease + 0.1,
                msSinceLastTick: 8.3,
                fps: 30
            )
        )
    }

    /// 663 gate: the watchdog is the backstop, so on a free main actor it must
    /// still reach the parked link inside the 500ms stop-to-idle budget. The
    /// old 500ms floor could not, by construction.
    func testWatchdogWorstCaseIdleLatencyFitsTheStopBudget() {
        XCTAssertEqual(TimelineRenderClockPlaybackLeasePolicy.minimumLeaseMs, 250)
        for fps in [24.0, 25.0, 30.0, 50.0, 60.0, 120.0] {
            let latency = TimelineRenderClockPlaybackLeasePolicy
                .worstCaseIdleLatencyMs(fps: fps, displayFPS: 120)
            XCTAssertLessThan(
                latency,
                500,
                "stop -> parked link must fit the 500ms budget at \(fps)fps"
            )
        }
        // Exact decomposition at the 663 project rate (60fps source, 120Hz
        // display): a 250ms lease plus one 8.333ms display tick.
        XCTAssertEqual(
            TimelineRenderClockPlaybackLeasePolicy
                .worstCaseIdleLatencyMs(fps: 60, displayFPS: 120),
            250 + 1_000.0 / 120.0,
            accuracy: 0.0001
        )
    }

    /// A main-actor stall starves the publisher and the display link together,
    /// so the tick that finally runs cannot prove playback stopped. 663 field
    /// data: `max_tick_gap_ms` 171.3 during real playback, and a ~770ms silent
    /// window after the stop.
    func testStarvedTickDefersIdlingInsteadOfKillingLivePlayback() {
        // The starved tick itself never idles, however stale the claim looks.
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 770,
                msSinceLastTick: 770,
                fps: 60
            ),
            "a starved tick cannot distinguish a stop from a stalled publisher"
        )
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 300,
                msSinceLastTick: 171.3,
                fps: 60
            ),
            "the exact 663 playback hitch must never idle a playing clock"
        )
        // The very next tick runs on a free main actor and does idle.
        XCTAssertTrue(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 778,
                msSinceLastTick: 8.3,
                fps: 60
            )
        )
        // The boundary is the already-derived freeze bar, not a new number.
        XCTAssertEqual(
            TimelineRenderClockPlaybackLeasePolicy.starvedTickGapThresholdMs,
            TimelineRenderClockHealthGatePolicy.stallGapThresholdMs
        )
        XCTAssertTrue(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 400,
                msSinceLastTick: TimelineRenderClockPlaybackLeasePolicy
                    .starvedTickGapThresholdMs,
                fps: 60
            )
        )
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 400,
                msSinceLastTick: TimelineRenderClockPlaybackLeasePolicy
                    .starvedTickGapThresholdMs + 0.1,
                fps: 60
            )
        )
    }

    func testPlaybackLeasePolicyNeverIdlesANonPlayingClock() {
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: false,
                msSincePlaybackAnchor: 10_765.3,
                msSinceLastTick: 8.3,
                fps: 30
            )
        )
    }

    func testPlaybackLeaseExpandsForSlowSourceFPSInsteadOfIdlingPlayback() {
        // publishLivePlaybackPosition sends once per changed project frame, so
        // a 1fps source renews the claim once a second; the high-FPS floor
        // would idle a genuinely playing clock.
        XCTAssertEqual(
            TimelineRenderClockPlaybackLeasePolicy.leaseMs(fps: 1),
            8_000
        )
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 5_000,
                msSinceLastTick: 8.3,
                fps: 1
            )
        )
        XCTAssertTrue(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 5_000,
                msSinceLastTick: 8.3,
                fps: 30
            )
        )
    }

    func testPlaybackLeasePolicyFailsClosedOnUnusableMeasurements() {
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: .nan,
                msSinceLastTick: 8.3,
                fps: 30
            )
        )
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: -1,
                msSinceLastTick: 8.3,
                fps: 30
            )
        )
        // No previous tick to measure against defers exactly like starvation.
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 5_000,
                msSinceLastTick: .infinity,
                fps: 30
            )
        )
        XCTAssertFalse(
            TimelineRenderClockPlaybackLeasePolicy.shouldIdleStalePlayback(
                isPlaying: true,
                msSincePlaybackAnchor: 5_000,
                msSinceLastTick: -1,
                fps: 30
            )
        )
        // An unusable snapshot FPS falls back to the 30fps lease rather than
        // dividing by zero into an instant idle.
        XCTAssertEqual(
            TimelineRenderClockPlaybackLeasePolicy.leaseMs(fps: 0),
            1_000.0 / 30.0 * 8,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            TimelineRenderClockPlaybackLeasePolicy.leaseMs(fps: .nan),
            1_000.0 / 30.0 * 8,
            accuracy: 0.0001
        )
    }

    func testClockHealthLogPolicyForcesTheIdleTransitionRecord() {
        // Without this the idle transition would only be visible when it
        // happened to land on the 60-tick cadence, which is exactly what made
        // 658 unreadable.
        XCTAssertTrue(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 7,
                isRenderSpineEnabled: true,
                isInteractionActive: false,
                isIdleTransition: true
            )
        )
        XCTAssertFalse(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 7,
                isRenderSpineEnabled: true,
                isInteractionActive: false
            )
        )
        XCTAssertFalse(
            TimelineRenderClockHealthLogPolicy.shouldLog(
                tickCount: 7,
                isRenderSpineEnabled: true,
                isInteractionActive: true,
                isIdleTransition: true
            ),
            "the interaction gate still outranks the idle record"
        )
    }

    // MARK: - 663 stop-edge latency

    /// Root-cause pin. 663 FAIL: the stop hook was attached to
    /// `spinePlayheadHost`, which is mounted only when `showsPlayheadLine` is
    /// true — and BOTH production canvases pass `false`, so it never ran once.
    /// The withdrawal has to live in the same always-mounted chain that hands
    /// the clock `isPlaying: true`.
    func testSpineStopEdgeLivesWhereTheClockIsActuallyDriven() throws {
        let waveform = try sourceText("Taption/UI/Release/WaveformPanelView.swift")
        XCTAssertTrue(
            waveform.contains("showsPlayheadLine: false"),
            "the waveform canvas never mounts the spine playhead host"
        )
        let frameTrack = try sourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        XCTAssertTrue(
            frameTrack.contains("showsPlayheadLine: false"),
            "the subtitle frame track never mounts it either"
        )

        let canvas = try sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )
        // The always-mounted chain is identified by the legacy clock re-anchor
        // that has always lived there.
        let hook = try XCTUnwrap(
            canvas.range(of: ".onChange(of: isActuallyPlaying) { _, _ in")
        )
        let end = try XCTUnwrap(
            canvas.range(
                of: ".onChange(of: selectionFocusToken)",
                range: hook.upperBound ..< canvas.endIndex
            )
        )
        let body = String(canvas[hook.upperBound ..< end.lowerBound])
        XCTAssertTrue(
            body.contains("syncLegacyPlaybackRenderClock("),
            "anchor: this is the always-mounted playback-state chain"
        )
        XCTAssertTrue(
            body.contains("syncSpinePlaybackStop("),
            "the spine clock's stop edge must be withdrawn from here"
        )
    }

    /// The caller-driven stop must be *visible*: 663's two working clocks
    /// parked silently, so the only post-stop record in the session came from
    /// the slow watchdog and the measured latency was 808ms.
    func testCallerDrivenStopEmitsItsIdleRecordOnTheSameCall() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 50_760,
                fps: 60,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 100,
            isPlaying: true
        )
        now += 0.05
        clock.displayLinkTickForTesting()
        XCTAssertEqual(clock.idleTransitionRecordCount, 0)

        // The stop edge, delivered by the always-mounted canvas hook.
        let recordsBefore = clock.idleTransitionRecordCount
        clock.updateViewportGeometry(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            isPlaying: false
        )
        XCTAssertFalse(clock.isDisplayLinkActive)
        XCTAssertEqual(
            clock.idleTransitionRecordCount,
            recordsBefore + 1,
            "the stop edge must emit its own record instead of waiting for the 60-tick cadence"
        )

        // Scrubbing afterwards is already not-playing, so it must never turn
        // the forced record into per-input logging.
        for frame in stride(from: 3_000, through: 3_120, by: 30) {
            now += 0.016
            clock.updateViewport(
                contentOffsetX: 0,
                contentWidth: 1_366,
                viewportWidth: 1_366,
                fallbackTime: Double(frame) / 60.0,
                isPlaying: false
            )
        }
        XCTAssertEqual(
            clock.idleTransitionRecordCount,
            recordsBefore + 1,
            "only the playing -> not-playing edge is forced"
        )
    }

    /// The watchdog path emits exactly one record too, and does it inside the
    /// stop budget on a free main actor.
    func testWatchdogIdleEmitsOneRecordInsideTheStopBudget() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 101_555,
                fps: 60,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 846.3,
            isPlaying: true
        )
        let latencyMs = driveDisplayLinkUntilIdle(
            clock,
            now: { now },
            advance: { now += $0 }
        )

        XCTAssertEqual(clock.idleState, .stalePlaybackAnchor)
        XCTAssertEqual(clock.idleTransitionRecordCount, 1)
        XCTAssertNotNil(latencyMs)
        XCTAssertLessThan(
            latencyMs ?? .infinity,
            500,
            "663 measured 808ms; the backstop alone must fit the budget"
        )
    }

    /// A main-actor stall must not be mistaken for a stop. This walks the exact
    /// 663 shape: a 171.3ms playback hitch, then a ~770ms silent window, then a
    /// freed main actor.
    func testMainActorStallDoesNotIdleAClockWhosePlaybackContinues() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 101_555,
                fps: 60,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 846.3,
            isPlaying: true
        )
        now += 1.0 / 120.0
        clock.displayLinkTickForTesting()

        // The 663 playback hitch: longer than the 250ms lease floor, and
        // playback is still running.
        now += 0.1713
        clock.displayLinkTickForTesting()
        XCTAssertTrue(
            clock.isDisplayLinkActive,
            "a 171.3ms hitch must never idle a genuinely playing clock"
        )
        // The publisher gets its turn back as soon as the main actor frees.
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 846.5,
            isPlaying: true
        )
        XCTAssertTrue(clock.isDisplayLinkActive)
        XCTAssertEqual(clock.idleState, .playing)

        // Now the 663 post-stop shape: a long starved window with no publish.
        now += 0.77
        clock.displayLinkTickForTesting()
        XCTAssertTrue(
            clock.isDisplayLinkActive,
            "the starved tick defers instead of guessing"
        )
        // The next tick runs on a free main actor and withdraws the claim.
        now += 1.0 / 120.0
        clock.displayLinkTickForTesting()
        XCTAssertFalse(clock.isDisplayLinkActive)
        XCTAssertEqual(clock.idleState, .stalePlaybackAnchor)
    }

    /// The idle transition must contribute nothing to the stall counters, so
    /// `status` can never be a misclassified idle span. 663's
    /// `stall_gap_exceeded` on the idle record came from a real 171.3ms
    /// playback gap recorded before the stop.
    func testIdleTransitionIsNeverChargedToTheStallGate() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 101_555,
                fps: 60,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 846.3,
            isPlaying: true
        )
        now += 1.0 / 120.0
        clock.displayLinkTickForTesting()
        now += 0.1713
        clock.displayLinkTickForTesting()
        let playbackMaxGap = clock.maxTickGapMs
        let playbackLateTicks = clock.lateTickCount
        XCTAssertEqual(playbackMaxGap, 171.3, accuracy: 0.01)
        XCTAssertEqual(
            TimelineRenderClockHealthGatePolicy.status(
                maxTickGapMs: playbackMaxGap,
                hadBackgroundTransition: false
            ),
            "stall_gap_exceeded",
            "the 663 status came from this real playback gap"
        )

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_366,
            viewportWidth: 1_366,
            fallbackTime: 846.5,
            isPlaying: true
        )
        driveDisplayLinkUntilIdle(clock, now: { now }, advance: { now += $0 })

        XCTAssertEqual(clock.idleState, .stalePlaybackAnchor)
        XCTAssertEqual(
            clock.maxTickGapMs,
            playbackMaxGap,
            accuracy: 0.0001,
            "the idle span must not inflate the stall gate"
        )
        XCTAssertEqual(
            clock.lateTickCount,
            playbackLateTicks,
            "the idle span must not be counted as late ticks"
        )
    }

    func testIdleStateLabelsStayStableForFieldLogReads() {
        XCTAssertEqual(TimelineRenderClockIdleState.playing.rawValue, "playing")
        XCTAssertEqual(TimelineRenderClockIdleState.settled.rawValue, "settled")
        XCTAssertEqual(
            TimelineRenderClockIdleState.stalePlaybackAnchor.rawValue,
            "stale_playback_anchor"
        )
    }

    /// Instrumentation pin: the next device log has to be able to answer
    /// "which clock, and did it park its link" from the health record alone.
    func testClockHealthRecordCarriesIdleStateAndInstanceIdentity() throws {
        let source = try sourceText(
            "Taption/UX/Release/TimelineRenderClock.swift"
        )
        let log = try XCTUnwrap(
            source.range(of: "\"timeline_render_clock_health\",")
        )
        let end = try XCTUnwrap(
            source.range(of: "backgroundTransitionSinceLastLog = false", range: log.upperBound ..< source.endIndex)
        )
        let fields = String(source[log.upperBound ..< end.lowerBound])
        XCTAssertTrue(fields.contains("\"idle_state\""))
        XCTAssertTrue(fields.contains("\"instance_id\""))
        XCTAssertTrue(fields.contains("\"is_playing\""))
    }

    /// Structural pin: the canvas withdraws the playing claim on the stop
    /// edge, and does it without ever writing the committed model time as the
    /// shared anchor (the 661 rewind).
    func testCanvasWithdrawsThePlayingClaimOnPlaybackStopWithoutRewinding() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )
        XCTAssertTrue(
            source.contains(".onChange(of: isActuallyPlaying) { _, isPlayingNow in"),
            "playback stop is the only signal that withdraws the playing claim"
        )
        let stop = try XCTUnwrap(
            source.range(of: "    private func syncSpinePlaybackStop(")
        )
        let next = try XCTUnwrap(
            source.range(
                of: "    private func syncSpineIdleState(",
                range: stop.upperBound ..< source.endIndex
            )
        )
        let body = String(source[stop.upperBound ..< next.lowerBound])
        XCTAssertTrue(body.contains("spineRenderClock.updateViewportGeometry("))
        XCTAssertTrue(body.contains("isPlaying: false"))
        XCTAssertFalse(
            body.contains("fallbackTime:"),
            "the committed model time must never become the shared live anchor"
        )
    }

    func testEngineProfileLogPolicyNeverRunsOnActiveInteraction() {
        XCTAssertTrue(
            TimelineEngineProfileLogPolicy.shouldLog(
                sampleCount: 1,
                isInteractionActive: false
            )
        )
        XCTAssertTrue(
            TimelineEngineProfileLogPolicy.shouldLog(
                sampleCount: 60,
                isInteractionActive: false
            )
        )
        XCTAssertFalse(
            TimelineEngineProfileLogPolicy.shouldLog(
                sampleCount: 60,
                isInteractionActive: true
            )
        )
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

        // The retained tail stays at the same center X at every media frame.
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
        XCTAssertTrue(playhead?.position.x.isFinite ?? false)
    }

    func testHostViewCommitsTailGeometryWithoutWaitingForAnotherFrameTick() {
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
                isPlaying: false
            )
        )

        let playhead = view.layer.sublayers?.first
        XCTAssertEqual(playhead?.position, CGPoint(x: 400, y: 12))
        XCTAssertEqual(playhead?.bounds.height, 100)

        // Resizing/restoring the ㄴ handle does not necessarily publish a new
        // media frame. The retained tail must still move and resize now.
        view.configurePlayhead(color: .green, topY: 64, height: 220)

        XCTAssertEqual(playhead?.position, CGPoint(x: 400, y: 64))
        XCTAssertEqual(playhead?.bounds.height, 220)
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
        // Fixed-center geometry does not consume the corrupted requested
        // offset, so the retained playhead remains safely centered.
        XCTAssertEqual(playhead?.isHidden, false)
        XCTAssertEqual(playhead?.position.x, 400)
        XCTAssertTrue(playhead?.position.x.isFinite ?? false, "layer position never becomes non-finite")
    }

    func testWaveformGPUScenePlanKeepsDrawWorkViewportBounded() {
        let peaks = (0..<32_768).map {
            Float($0 % 101) / 100
        }
        let cache = WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 600,
            fps: 60,
            sourceID: "gpu-plan"
        )

        let fitPlan = TimelineWaveformGPUScenePlan.drawPlan(
            cache: cache,
            contentOffsetX: 0,
            contentWidth: 1_024,
            viewportWidth: 1_024,
            displayScale: 2
        )
        let zoomedPlan = TimelineWaveformGPUScenePlan.drawPlan(
            cache: cache,
            contentOffsetX: -31_744,
            contentWidth: 65_536,
            viewportWidth: 1_024,
            displayScale: 2
        )

        XCTAssertNotNil(fitPlan)
        XCTAssertNotNil(zoomedPlan)
        XCTAssertGreaterThan(
            fitPlan?.decimation ?? 0,
            zoomedPlan?.decimation ?? Int.max
        )
        XCTAssertLessThan(
            zoomedPlan?.peakCount ?? Int.max,
            2_100,
            "zoom draws only the visible resident peak window"
        )
        XCTAssertGreaterThan(
            zoomedPlan?.firstPeakIndex ?? 0,
            0,
            "zoomed viewport starts inside the resident buffer"
        )
    }

    func testWaveformGPUScenePlanUsesExactProjectFrameForClipHighlight() {
        let clips = [
            TimelineSnapshot.Clip(
                id: "a",
                startFrame: 0,
                endFrame: 100
            ),
            TimelineSnapshot.Clip(
                id: "b",
                startFrame: 100,
                endFrame: 250
            )
        ]

        XCTAssertEqual(
            TimelineWaveformGPUScenePlan.activeClipNormalizedRange(
                clips: clips,
                projectFrame: 100,
                totalFrames: 500
            ),
            0.2...0.5
        )
        XCTAssertNil(
            TimelineWaveformGPUScenePlan.activeClipNormalizedRange(
                clips: clips,
                projectFrame: 300,
                totalFrames: 500
            )
        )
    }

    func testLegacyWaveformStaysUntilPersistentGPUSceneIsReady() {
        XCTAssertTrue(
            TimelineWaveformGPUScenePlan.shouldUseLegacyWaveform(
                isGPUSceneEnabled: true,
                isGPUSceneReady: false,
                cacheIsEmpty: false
            )
        )
        XCTAssertFalse(
            TimelineWaveformGPUScenePlan.shouldUseLegacyWaveform(
                isGPUSceneEnabled: true,
                isGPUSceneReady: true,
                cacheIsEmpty: false
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUScenePlan.shouldUseLegacyWaveform(
                isGPUSceneEnabled: true,
                isGPUSceneReady: true,
                cacheIsEmpty: true
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUScenePlan
                .shouldKeepLegacyWaveformResident(
                    isGPUSceneEnabled: true,
                    isGPUSceneReady: true,
                    cacheIsEmpty: false
                )
        )
    }

    /// Behavior test (`CUTSYN1225`): all three production timeline canvases
    /// pass `showsPlayheadLine: false`, so `spinePlayheadHost` never mounts.
    /// Progressive cut analysis advances `videoState.currentFrame` while paused
    /// without sending on `playTimePublisher`. Every lane (`waveform_panel`,
    /// `waveform_clip_overlay`, `clip_segment_vector_geometry`,
    /// `subtitle_frame_track`, `emoticon_segment_row`) must still move to each
    /// new split frame and share one fixed-center `contentOffsetX`.
    @MainActor
    func testHiddenPlayheadLineCanvasesSyncAllFourLanesOnIdleCurrentFrameAdvance() throws {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }

        let totalFrames = 9_000
        let fps = 30.0
        let duration = Double(totalFrames) / fps
        let viewportWidth: CGFloat = 1_366
        let zoomScale = 16.0
        let contentWidth = viewportWidth * zoomScale
        let expectedOffset: (Int) -> CGFloat = { frame in
            viewportWidth / 2 - (CGFloat(frame) / CGFloat(totalFrames)) * contentWidth
        }

        let harness = ProgressiveCutSyncTestModel(
            videoState: VideoPresentationState(
                currentTime: 0,
                duration: duration,
                currentFrame: 0,
                totalFrames: totalFrames,
                fps: fps,
                resolution: CGSize(width: 1_920, height: 1_080),
                sourceName: "cut_sync_fixture.mov"
            ),
            zoomState: TimelineZoomState(scale: zoomScale),
            clips: [
                TimelineSnapshot.Clip(
                    id: "clip_0",
                    startFrame: 0,
                    endFrame: totalFrames,
                    title: "clip_0"
                )
            ],
            segments: [
                TimelineSnapshot.Segment(
                    id: UUID(),
                    startFrame: 0,
                    endFrame: 300,
                    isGap: false,
                    text: "Intro"
                ),
                TimelineSnapshot.Segment(
                    id: UUID(),
                    startFrame: 1_500,
                    endFrame: 1_800,
                    isGap: false,
                    text: "Cut 1"
                ),
                TimelineSnapshot.Segment(
                    id: UUID(),
                    startFrame: 3_600,
                    endFrame: 3_900,
                    isGap: false,
                    text: "Cut 2"
                )
            ]
        )

        let rootView = ProgressiveCutSyncTestContainer(model: harness)
        let host = UIHostingController(rootView: rootView)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: viewportWidth, height: 420))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        func pumpRunLoop(seconds: TimeInterval = 0.15) {
            let deadline = Date().addingTimeInterval(seconds)
            repeat {
                host.view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            } while Date() < deadline
        }

        pumpRunLoop(seconds: 0.15)
        // Match production: all three clocks already hold a time anchor at frame 0.
        harness.playTimePublisher.send((currentTime: 0, currentFrame: 0))
        pumpRunLoop(seconds: 0.15)

        let trackedRoles = [
            "waveform_panel",
            "waveform_clip_overlay",
            TimelineClipSurfaceHostUIView.laneRole,
            "subtitle_frame_track",
            "emoticon_segment_row"
        ]

        #if DEBUG
        let initialSamples = Dictionary(
            uniqueKeysWithValues: ledger.laneSamplesForTesting.map { ($0.role, $0) }
        )
        for role in trackedRoles {
            let sample = try XCTUnwrap(
                initialSamples[role],
                "expected lane \(role) to be mounted and recorded at frame 0"
            )
            XCTAssertEqual(sample.projectFrame, 0, "lane \(role) should start at frame 0")
            XCTAssertEqual(
                sample.contentOffsetX,
                expectedOffset(0),
                accuracy: 1.0,
                "lane \(role) should start at frame 0 offset"
            )
        }

        // First progressive cut at frame 1500 — NO playTimePublisher.send.
        harness.applyCut(atFrame: 1_500, fps: fps, totalFrames: totalFrames)
        pumpRunLoop(seconds: 0.2)

        let afterCut1 = Dictionary(
            uniqueKeysWithValues: ledger.laneSamplesForTesting.map { ($0.role, $0) }
        )
        for role in trackedRoles {
            let sample = try XCTUnwrap(afterCut1[role], "missing sample for \(role) after cut 1")
            XCTAssertEqual(
                sample.projectFrame,
                1_500,
                "lane \(role) must follow progressive cut frame 1500"
            )
            XCTAssertEqual(
                sample.contentOffsetX,
                expectedOffset(1_500),
                accuracy: 1.0,
                "lane \(role) must match fixed-center offset for frame 1500"
            )
        }
        let cut1Tracked = trackedRoles.compactMap { afterCut1[$0] }
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(cut1Tracked),
            "all lanes must remain synchronized after cut 1"
        )

        // Second progressive cut at frame 3600 — NO playTimePublisher.send.
        harness.applyCut(atFrame: 3_600, fps: fps, totalFrames: totalFrames)
        pumpRunLoop(seconds: 0.2)

        let afterCut2 = Dictionary(
            uniqueKeysWithValues: ledger.laneSamplesForTesting.map { ($0.role, $0) }
        )
        for role in trackedRoles {
            let sample = try XCTUnwrap(afterCut2[role], "missing sample for \(role) after cut 2")
            XCTAssertEqual(
                sample.projectFrame,
                3_600,
                "lane \(role) must follow progressive cut frame 3600"
            )
            XCTAssertEqual(
                sample.contentOffsetX,
                expectedOffset(3_600),
                accuracy: 1.0,
                "lane \(role) must match fixed-center offset for frame 3600"
            )
        }
        let cut2Tracked = trackedRoles.compactMap { afterCut2[$0] }
        XCTAssertTrue(
            TimelineRetainedLaneFrameSyncPolicy.isSynchronized(cut2Tracked),
            "all lanes must remain synchronized after cut 2"
        )
        #endif
    }

    /// Regression guard (`CUTSYN1225` / Build 660): syncing idle snapshots on
    /// `showsPlayheadLine: false` canvases must never rewind the live time
    /// anchor to a stale committed `videoState.currentFrame` while an active
    /// interaction gesture owns the viewport.
    @MainActor
    func testHiddenPlayheadLineCanvasIdleDocumentSyncDoesNotRewindDuringActiveInteraction() throws {
        let ledger = TimelineRetainedLaneFrameSyncLedger.shared
        ledger.reset()
        defer { ledger.reset() }

        let totalFrames = 9_000
        let fps = 30.0
        let duration = Double(totalFrames) / fps
        let viewportWidth: CGFloat = 1_366
        let zoomScale = 16.0
        let interactionSource = "cutsyn1225_active_gesture_test"

        let harness = ProgressiveCutSyncTestModel(
            videoState: VideoPresentationState(
                currentTime: 0,
                duration: duration,
                currentFrame: 0,
                totalFrames: totalFrames,
                fps: fps,
                resolution: CGSize(width: 1_920, height: 1_080),
                sourceName: "cut_sync_interaction_fixture.mov"
            ),
            zoomState: TimelineZoomState(scale: zoomScale),
            clips: [
                TimelineSnapshot.Clip(
                    id: "clip_0",
                    startFrame: 0,
                    endFrame: totalFrames,
                    title: "clip_0"
                )
            ],
            segments: [
                TimelineSnapshot.Segment(
                    id: UUID(),
                    startFrame: 0,
                    endFrame: 300,
                    isGap: false,
                    text: "Intro"
                ),
                TimelineSnapshot.Segment(
                    id: UUID(),
                    startFrame: 2_300,
                    endFrame: 2_600,
                    isGap: false,
                    text: "Mid"
                )
            ]
        )

        let rootView = ProgressiveCutSyncTestContainer(model: harness)
        let host = UIHostingController(rootView: rootView)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: viewportWidth, height: 420))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            BackgroundAnalysisInteractionGate.shared.setActive(
                false,
                for: .scrub,
                source: interactionSource
            )
            window.isHidden = true
            window.rootViewController = nil
        }

        func pumpRunLoop(seconds: TimeInterval = 0.15) {
            let deadline = Date().addingTimeInterval(seconds)
            repeat {
                host.view.layoutIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            } while Date() < deadline
        }

        pumpRunLoop(seconds: 0.15)
        BackgroundAnalysisInteractionGate.shared.setActive(
            true,
            for: .scrub,
            source: interactionSource
        )
        // Preview-only drag moves the live bus to frame 2400 while committed
        // videoState.currentFrame stays at 0.
        harness.playTimePublisher.send((currentTime: 2_400.0 / fps, currentFrame: 2_400))
        pumpRunLoop(seconds: 0.15)

        // Mutate document version while gesture is active; clocks must keep 2400.
        harness.spineDocumentVersion &+= 1
        harness.videoState.currentFrame = 0
        harness.videoState.currentTime = 0
        pumpRunLoop(seconds: 0.15)

        #if DEBUG
        let samples = Dictionary(
            uniqueKeysWithValues: ledger.laneSamplesForTesting.map { ($0.role, $0) }
        )
        for role in [
            "waveform_panel",
            "waveform_clip_overlay",
            TimelineClipSurfaceHostUIView.laneRole,
            "subtitle_frame_track",
            "emoticon_segment_row"
        ] {
            let sample = try XCTUnwrap(samples[role], "missing sample for \(role)")
            XCTAssertEqual(
                sample.projectFrame,
                2_400,
                "lane \(role) must stay on live drag frame 2400 instead of rewinding to 0"
            )
        }
        #endif
    }

    private func sourceText(_ path: String) throws -> String {
        try EditorSourceContractReader.read(path)
    }
}

@MainActor
private final class ProgressiveCutSyncTestModel: ObservableObject {
    @Published var videoState: VideoPresentationState
    @Published var zoomState: TimelineZoomState
    @Published var viewportState = TimelineViewportState()
    @Published var clips: [TimelineSnapshot.Clip]
    @Published var segments: [TimelineSnapshot.Segment]
    @Published var spineDocumentVersion: UInt64 = 1
    let playTimePublisher = PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>()

    init(
        videoState: VideoPresentationState,
        zoomState: TimelineZoomState,
        clips: [TimelineSnapshot.Clip],
        segments: [TimelineSnapshot.Segment]
    ) {
        self.videoState = videoState
        self.zoomState = zoomState
        self.clips = clips
        self.segments = segments
    }

    func applyCut(atFrame frame: Int, fps: Double, totalFrames: Int) {
        if let index = clips.firstIndex(where: { $0.startFrame < frame && frame < $0.endFrame }) {
            let existing = clips[index]
            let left = TimelineSnapshot.Clip(
                id: "\(existing.id)_L",
                startFrame: existing.startFrame,
                endFrame: frame,
                title: existing.title
            )
            let right = TimelineSnapshot.Clip(
                id: "\(existing.id)_R",
                startFrame: frame,
                endFrame: existing.endFrame,
                title: existing.title
            )
            clips.replaceSubrange(index...index, with: [left, right])
        }
        spineDocumentVersion &+= 1
        var updated = videoState
        updated.currentFrame = frame
        updated.currentTime = Double(frame) / fps
        updated.totalFrames = totalFrames
        videoState = updated
    }
}

private struct ProgressiveCutSyncTestContainer: View {
    @ObservedObject var model: ProgressiveCutSyncTestModel

    private var clipSurfaceConfig: TimelineClipSurfaceLayerConfig {
        TimelineClipSurfaceLayerConfig(
            topY: 10,
            height: 60,
            regularFillColor: .darkGray,
            selectedFillColor: .systemYellow,
            regularStrokeColor: .gray,
            selectedStrokeColor: .yellow,
            textColor: .white,
            arrowFillColor: .white,
            arrowStrokeColor: .black,
            deleteFillColor: .systemRed,
            deleteStrokeColor: .white,
            fontSize: 9,
            arrowWidth: 24,
            arrowHeight: 18,
            arrowInset: 3,
            displayScale: 2,
            isPlaying: false,
            hidesTrimArrowsDuringPreview: false,
            suppressedClipID: nil,
            protectedLeadingClipIDs: [],
            protectedTrailingClipIDs: [],
            midlineMarkers: []
        )
    }

    private var segmentSurfaceConfig: TimelineSegmentSurfaceLayerConfig {
        TimelineSegmentSurfaceLayerConfig(
            topY: 10,
            height: 44,
            gapFillColor: .darkGray,
            subtitleFillColor: .gray,
            selectedFillColor: .systemBlue,
            selectedGapFillColor: .systemPurple,
            inactiveStrokeColor: .gray,
            gapInactiveStrokeColor: .black,
            selectedStrokeColor: .cyan,
            textColor: .white,
            warningTextColor: .systemYellow,
            recognizedVoiceTextColor: .systemGreen,
            arrowFillColor: .systemYellow,
            arrowIdleFillColor: .lightGray,
            arrowStrokeColor: .black,
            fontSize: 13,
            arrowWidth: 24,
            arrowHeight: 18,
            arrowInset: 3,
            displayScale: 2,
            sourceName: model.videoState.sourceName
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            TimelineViewportCanvas(
                videoState: model.videoState,
                totalFrames: model.videoState.totalFrames,
                zoomState: $model.zoomState,
                viewportState: $model.viewportState,
                followsPlaybackCentered: false,
                isActuallyPlaying: false,
                allowsPan: false,
                allowsPinch: false,
                showsPlayheadMarker: false,
                showsPlayheadLine: false,
                diagnosticSurfaceRole: "waveform_panel",
                canonicalLaneViewportWidth: 1_366,
                retainedOverlaySurfaceRole: "waveform_clip_overlay",
                retainedOverlayContentInvalidationID: AnyHashable(model.spineDocumentVersion),
                retainedOverlayContent: { _, _ in AnyView(Color.clear) },
                playTimePublisher: model.playTimePublisher,
                spineClips: model.clips,
                spineDocumentVersion: model.spineDocumentVersion,
                spineClipSurface: clipSurfaceConfig
            ) { _, _ in
                Color.clear
            }
            .frame(height: 120)

            TimelineViewportCanvas(
                videoState: model.videoState,
                totalFrames: model.videoState.totalFrames,
                zoomState: $model.zoomState,
                viewportState: $model.viewportState,
                followsPlaybackCentered: false,
                isActuallyPlaying: false,
                allowsPan: false,
                allowsPinch: false,
                showsPlayheadMarker: false,
                showsPlayheadLine: false,
                diagnosticSurfaceRole: "subtitle_frame_track",
                canonicalLaneViewportWidth: 1_366,
                playTimePublisher: model.playTimePublisher,
                spineSegments: model.segments,
                spineDocumentVersion: model.spineDocumentVersion,
                spineSegmentSurface: segmentSurfaceConfig
            ) { _, _ in
                Color.clear
            }
            .frame(height: 120)

            TimelineViewportCanvas(
                videoState: model.videoState,
                totalFrames: model.videoState.totalFrames,
                zoomState: $model.zoomState,
                viewportState: $model.viewportState,
                followsPlaybackCentered: false,
                isActuallyPlaying: false,
                allowsPan: false,
                allowsPinch: false,
                showsPlayheadMarker: false,
                showsPlayheadLine: false,
                diagnosticSurfaceRole: "emoticon_segment_row",
                canonicalLaneViewportWidth: 1_366,
                playTimePublisher: model.playTimePublisher
            ) { _, _ in
                Color.clear
            }
            .frame(height: 80)
        }
        .frame(width: 1_366, height: 320)
    }
}
