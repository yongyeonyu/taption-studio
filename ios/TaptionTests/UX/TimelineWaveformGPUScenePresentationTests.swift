import Foundation
import XCTest
import UIKit
@testable import Taption

/// Presentation contract, drawable-lifetime accounting and diagnostics gating
/// for the retained Metal waveform scene.
///
/// Physical evidence (build 655, session 3576A885) showed one and only one
/// `timeline_gpu_waveform_budget` record per session while the app froze for
/// 1-3 s at a time right after the legacy -> GPU surface swap. That combination
/// can only happen when submissions stop, which is what `nextDrawable()` does on
/// the main actor once the drawable pool stops recycling.
final class TimelineWaveformGPUScenePresentationTests: XCTestCase {
    @MainActor
    func testVADDisplayChangeRefreshesSpeechBufferAtSameWaveformRevision() async throws {
        let cache = WaveformLowResolutionCache.build(
            peaks: Array(repeating: 0.5, count: 60),
            duration: 2, fps: 30, sourceID: "vad-display", maxLevels: 4
        )
        func configuration(
            _ ranges: [WaveformSpeechRange],
            showsSpeechRanges: Bool = true
        )
            -> TimelineWaveformGPUSceneConfiguration {
            TimelineWaveformGPUSceneConfiguration(
                waveformRevision: 17, styleRevision: 1,
                cache: cache, speechRanges: ranges,
                showsSpeechRanges: showsSpeechRanges,
                topY: 0, height: 80, displayScale: 2,
                waveformFloor: 0, waveformHeightScale: 1,
                waveformColumnWidthMultiplier: 1,
                backgroundColor: .black,
                inactiveWaveformColor: .cyan,
                activeWaveformColor: .blue,
                speechFillColor: .red,
                speechStrokeColor: .red,
                whiteModeEnabled: false,
                followsPlayheadClipHighlightDuringPlayback: false
            )
        }
        let host = TimelineWaveformGPUSceneUIView(
            frame: CGRect(x: 0, y: 0, width: 600, height: 80)
        )
        guard host.canPrepareSpeechRangesForTests else {
            throw XCTSkip("Metal speech pipeline unavailable on this simulator")
        }

        host.configure(configuration([.init(start: 0.4, end: 0.9)]))
        for _ in 0..<100 where host.preparedSpeechRangeCountForTests != 1 {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(host.preparedSpeechRangeCountForTests, 1)
        XCTAssertTrue(host.isSpeechOverlayVisibleForTests)

        let preparationGeneration = host.speechBufferPreparationGenerationForTests
        let sameRanges = [WaveformSpeechRange(start: 0.4, end: 0.9)]
        host.configure(configuration(sameRanges, showsSpeechRanges: false))
        XCTAssertFalse(host.isSpeechOverlayVisibleForTests)
        XCTAssertEqual(host.preparedSpeechRangeCountForTests, 1)
        XCTAssertEqual(host.speechBufferPreparationGenerationForTests, preparationGeneration)
        host.configure(configuration(sameRanges, showsSpeechRanges: true))
        XCTAssertTrue(host.isSpeechOverlayVisibleForTests)
        XCTAssertEqual(host.speechBufferPreparationGenerationForTests, preparationGeneration)

        host.configure(configuration([]))
        for _ in 0..<100 where host.preparedSpeechRangeCountForTests != 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(host.preparedSpeechRangeCountForTests, 0)

        host.configure(configuration([.init(start: 0.4, end: 0.9)]))
        for _ in 0..<100 where host.preparedSpeechRangeCountForTests != 1 {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(host.preparedSpeechRangeCountForTests, 1)
    }

    @MainActor
    func testRetainedClipWaveformMovesInlineWithoutPreparingPathsAgainAndCancels() throws {
        let source = [TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 60),
                      TimelineSnapshot.Clip(id: "b", startFrame: 60, endFrame: 90)]
        let baseline = try XCTUnwrap(TimelineClipEditFrameMap(sourceClips: source, clips: source,
            sourceTotalFrames: 90, totalFrames: 90, sourceWaveformID: "clip-edit-waveform", sourceWaveformRevision: 1))
        let swapped = try XCTUnwrap(TimelineClipEditFrameMap(sourceClips: source,
            clips: [.init(id: "b", startFrame: 0, endFrame: 30),
                    .init(id: "a", startFrame: 30, endFrame: 90)],
            sourceTotalFrames: 90, totalFrames: 90, sourceWaveformID: "clip-edit-waveform", sourceWaveformRevision: 1))
        let cache = WaveformLowResolutionCache.build(peaks: Array(repeating: 0.5, count: 90),
            duration: 3, fps: 30, sourceID: "clip-edit-waveform", maxLevels: 4)
        let config = TimelineWaveformGPUSceneConfiguration(waveformRevision: 1, styleRevision: 1,
            cache: cache, speechRanges: [], showsSpeechRanges: false,
            topY: 0, height: 80, displayScale: 2,
            waveformFloor: 0, waveformHeightScale: 1, waveformColumnWidthMultiplier: 1,
            backgroundColor: .black, inactiveWaveformColor: .cyan, activeWaveformColor: .blue,
            speechFillColor: .red, speechStrokeColor: .red, whiteModeEnabled: false,
            followsPlayheadClipHighlightDuringPlayback: true)
        let host = TimelineClipEditWaveformUIView(frame: CGRect(x: 0, y: 0, width: 900, height: 80))
        host.configure(config, settings: EditorInterfaceSettings())
        host.applyFrame(TimelineFrameInput(playheadTime: 0, playheadFrame: 0,
            contentOffsetX: 0, contentWidth: 900, viewportWidth: 900, isPlaying: false))
        let broker = SubtitleTimelineCommittedPresentationCoordinator()
        host.bind(broker)
        XCTAssertTrue(broker.publishLive(phase: .changed, frameRanges: [:],
                                         clipEditFrameMap: baseline).allMountedConsumersApplied)
        XCTAssertFalse(host.isHidden)
        let paths = host.pathPreparationCount
        let firstLayer = try XCTUnwrap(host.layer.sublayers?.first)
        XCTAssertEqual(firstLayer.frame.minX, 0)
        let wrongCache = try XCTUnwrap(TimelineClipEditFrameMap(sourceClips: source, clips: source,
            sourceTotalFrames: 90, totalFrames: 90, sourceWaveformID: "different-project", sourceWaveformRevision: 1))
        XCTAssertFalse(broker.publishLive(phase: .changed, frameRanges: [:],
                                          clipEditFrameMap: wrongCache).allMountedConsumersApplied)
        XCTAssertEqual(firstLayer.frame.minX, 0)
        XCTAssertEqual(host.pathPreparationCount, paths)
        let staleRevision = try XCTUnwrap(TimelineClipEditFrameMap(sourceClips: source, clips: source,
            sourceTotalFrames: 90, totalFrames: 90, sourceWaveformID: "clip-edit-waveform", sourceWaveformRevision: 2))
        XCTAssertFalse(broker.publishLive(phase: .changed, frameRanges: [:],
            clipEditFrameMap: staleRevision).allMountedConsumersApplied)
        XCTAssertEqual(firstLayer.frame.minX, 0)
        XCTAssertEqual(host.pathPreparationCount, paths)
        for _ in 0..<240 {
            XCTAssertTrue(broker.publishLive(phase: .changed, frameRanges: [:],
                                             clipEditFrameMap: swapped).allMountedConsumersApplied)
            XCTAssertEqual(firstLayer.frame.minX, 300)
            XCTAssertEqual(host.pathPreparationCount, paths)
        }
        host.applyFrame(TimelineFrameInput(playheadTime: 0, playheadFrame: 0,
            contentOffsetX: -150, contentWidth: 900, viewportWidth: 300, isPlaying: false))
        XCTAssertEqual(firstLayer.frame.minX, 150)
        XCTAssertEqual(firstLayer.frame.width, 600, "A partial viewport clips; it never compresses the full source path")
        XCTAssertEqual(host.pathPreparationCount, paths)
        _ = broker.publishLive(phase: .cancelled, frameRanges: [:])
        XCTAssertTrue(host.isHidden)
        XCTAssertTrue(host.layer.sublayers?.isEmpty ?? true)
        host.bind(nil)
    }

    @MainActor
    func testEntryWaveformWinsReplacementBeforeFirstMapAndCancelReleasesIt() throws {
        let source = [TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 60),
                      TimelineSnapshot.Clip(id: "b", startFrame: 60, endFrame: 90)]
        let entryCache = Self.makePresentationCache(
            sourceID: "entry-waveform",
            peaks: Array(repeating: 0.2, count: 60) + Array(repeating: 1, count: 30)
        )
        let replacementCache = Self.makePresentationCache(
            sourceID: "replacement-waveform",
            peaks: Array(repeating: 1, count: 60) + Array(repeating: 0.2, count: 30)
        )
        let entryMap = try XCTUnwrap(TimelineClipEditFrameMap(
            sourceClips: source,
            clips: source,
            sourceTotalFrames: 90,
            totalFrames: 90,
            sourceWaveformID: entryCache.descriptor.sourceID,
            sourceWaveformRevision: WaveformPanelRenderIdentity.contentFingerprint(for: entryCache),
            retainedWaveformCache: entryCache,
            retainedWaveformSpeechRanges: [WaveformSpeechRange(start: 0.5, end: 1)],
            retainedTimelineFPS: 30
        ))
        let replacementMap = try XCTUnwrap(TimelineClipEditFrameMap(
            sourceClips: source,
            clips: source,
            sourceTotalFrames: 90,
            totalFrames: 90,
            sourceWaveformID: replacementCache.descriptor.sourceID,
            sourceWaveformRevision: WaveformPanelRenderIdentity.contentFingerprint(for: replacementCache)
        ))
        let host = Self.makePresentationHost(configurationCache: replacementCache,
                                             waveformRevision: replacementMap.sourceWaveformRevision!)
        let broker = SubtitleTimelineCommittedPresentationCoordinator()
        host.bind(broker)
        XCTAssertTrue(broker.publishLive(
            phase: .changed,
            frameRanges: [:],
            clipEditFrameMap: entryMap
        ).allMountedConsumersApplied)
        let frozenBounds = try Self.firstWaveformBounds(in: host)

        let control = Self.makePresentationHost(configurationCache: entryCache,
                                                 waveformRevision: entryMap.sourceWaveformRevision!)
        let controlBroker = SubtitleTimelineCommittedPresentationCoordinator()
        control.bind(controlBroker)
        XCTAssertTrue(controlBroker.publishLive(
            phase: .changed,
            frameRanges: [:],
            clipEditFrameMap: entryMap
        ).allMountedConsumersApplied)
        let entryBounds = try Self.firstWaveformBounds(in: control)
        XCTAssertEqual(frozenBounds.height, entryBounds.height, accuracy: 0.001)
        XCTAssertEqual(host.pathPreparationCount, 2)

        XCTAssertTrue(broker.publishLive(
            phase: .cancelled,
            frameRanges: [:]
        ).allMountedConsumersApplied)
        XCTAssertTrue(host.isHidden)
        host.configure(Self.makePresentationConfiguration(
            cache: replacementCache,
            waveformRevision: replacementMap.sourceWaveformRevision!
        ), settings: EditorInterfaceSettings())
        XCTAssertTrue(broker.publishLive(
            phase: .changed,
            frameRanges: [:],
            clipEditFrameMap: replacementMap
        ).allMountedConsumersApplied)
        let replacementBounds = try Self.firstWaveformBounds(in: host)
        XCTAssertGreaterThan(abs(replacementBounds.height - frozenBounds.height), 0.001)
        host.bind(nil)
        control.bind(nil)
    }

    @MainActor
    func testLateMountedWaveformReplaysEntryCacheBeforeReplacementConfig() throws {
        let source = [TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 60),
                      TimelineSnapshot.Clip(id: "b", startFrame: 60, endFrame: 90)]
        let entryCache = Self.makePresentationCache(
            sourceID: "late-entry-waveform",
            peaks: Array(repeating: 0.2, count: 60) + Array(repeating: 1, count: 30)
        )
        let replacementCache = Self.makePresentationCache(
            sourceID: "late-replacement-waveform",
            peaks: Array(repeating: 1, count: 60) + Array(repeating: 0.2, count: 30)
        )
        let entryRevision = WaveformPanelRenderIdentity.contentFingerprint(for: entryCache)
        let entryMap = try XCTUnwrap(TimelineClipEditFrameMap(
            sourceClips: source,
            clips: source,
            sourceTotalFrames: 90,
            totalFrames: 90,
            sourceWaveformID: entryCache.descriptor.sourceID,
            sourceWaveformRevision: entryRevision,
            retainedWaveformCache: entryCache,
            retainedWaveformSpeechRanges: [],
            retainedTimelineFPS: 30
        ))
        let broker = SubtitleTimelineCommittedPresentationCoordinator()
        XCTAssertTrue(broker.publishLive(
            phase: .changed,
            frameRanges: [:],
            clipEditFrameMap: entryMap
        ).allMountedConsumersApplied)

        let host = Self.makePresentationHost(configurationCache: replacementCache,
                                             waveformRevision: WaveformPanelRenderIdentity.contentFingerprint(for: replacementCache))
        host.bind(broker)
        let replayedBounds = try Self.firstWaveformBounds(in: host)
        let control = Self.makePresentationHost(configurationCache: entryCache,
                                                 waveformRevision: entryRevision)
        let controlBroker = SubtitleTimelineCommittedPresentationCoordinator()
        control.bind(controlBroker)
        XCTAssertTrue(controlBroker.publishLive(
            phase: .changed,
            frameRanges: [:],
            clipEditFrameMap: entryMap
        ).allMountedConsumersApplied)
        let entryBounds = try Self.firstWaveformBounds(in: control)
        XCTAssertEqual(replayedBounds.height, entryBounds.height, accuracy: 0.001)
        XCTAssertNotEqual(host.pathPreparationCount, 0)
        host.bind(nil)
        control.bind(nil)
    }

    private static func makePresentationCache(
        sourceID: String,
        peaks: [Float]
    ) -> WaveformLowResolutionCache {
        WaveformLowResolutionCache.build(
            peaks: peaks,
            duration: 3,
            fps: 30,
            sourceID: sourceID,
            maxLevels: 4
        )
    }

    @MainActor
    private static func makePresentationHost(
        configurationCache cache: WaveformLowResolutionCache,
        waveformRevision: UInt64
    ) -> TimelineClipEditWaveformUIView {
        let host = TimelineClipEditWaveformUIView(
            frame: CGRect(x: 0, y: 0, width: 900, height: 80)
        )
        host.configure(
            makePresentationConfiguration(cache: cache, waveformRevision: waveformRevision),
            settings: EditorInterfaceSettings()
        )
        host.applyFrame(TimelineFrameInput(
            playheadTime: 0,
            playheadFrame: 0,
            contentOffsetX: 0,
            contentWidth: 900,
            viewportWidth: 900,
            isPlaying: false
        ))
        return host
    }

    private static func makePresentationConfiguration(
        cache: WaveformLowResolutionCache,
        waveformRevision: UInt64
    ) -> TimelineWaveformGPUSceneConfiguration {
        TimelineWaveformGPUSceneConfiguration(
            waveformRevision: waveformRevision,
            styleRevision: 1,
            cache: cache,
            speechRanges: [],
            showsSpeechRanges: false,
            topY: 0,
            height: 80,
            displayScale: 2,
            waveformFloor: 0,
            waveformHeightScale: 1,
            waveformColumnWidthMultiplier: 1,
            backgroundColor: .black,
            inactiveWaveformColor: .cyan,
            activeWaveformColor: .blue,
            speechFillColor: .red,
            speechStrokeColor: .red,
            whiteModeEnabled: false,
            followsPlayheadClipHighlightDuringPlayback: true
        )
    }

    @MainActor
    private static func firstWaveformBounds(
        in host: TimelineClipEditWaveformUIView
    ) throws -> CGRect {
        let container = try XCTUnwrap(host.layer.sublayers?.first)
        let waveform = try XCTUnwrap(
            container.sublayers?.compactMap { $0 as? CAShapeLayer }.last
        )
        return waveform.path?.boundingBoxOfPath ?? .null
    }

    func testClipPermutationUsesCanonicalCacheFramesAndOwnsSeamsOnce() throws {
        let source = [TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 60),
                      TimelineSnapshot.Clip(id: "b", startFrame: 60, endFrame: 90)]
        let destination = [TimelineSnapshot.Clip(id: "b", startFrame: 0, endFrame: 30),
                           TimelineSnapshot.Clip(id: "a", startFrame: 30, endFrame: 90)]
        let map = try XCTUnwrap(TimelineClipEditFrameMap(
            sourceClips: source, clips: destination, sourceTotalFrames: 90, totalFrames: 90))
        XCTAssertEqual(map.sourceFrame(at: 0), 60)
        XCTAssertEqual(map.sourceFrame(at: 29), 89)
        XCTAssertEqual(map.sourceFrame(at: 30), 0)
        XCTAssertEqual(map.sourceFrame(at: 89), 59)
        XCTAssertNil(map.sourceFrame(at: 90))
        let slices = map.visibleSlices(contentOffsetX: -150, contentWidth: 900, viewportWidth: 300)
        XCTAssertEqual(slices.map(\.clipID), ["b", "a"])
        XCTAssertEqual(slices.map(\.sourceFrames), [75.0..<90.0, 0.0..<15.0])
        XCTAssertEqual(slices.map(\.destinationX), [CGFloat(0)..<150, CGFloat(150)..<300])
        for slice in slices {
            XCTAssertEqual(slice.sourceContentOffsetX
                + CGFloat(slice.sourceFrames.lowerBound) / 90 * slice.sourceContentWidth,
                slice.destinationX.lowerBound, accuracy: 0.000001)
        }
    }

    func testClipFrameMapRejectsRetimeDuplicateAndOverlappingDestinations() {
        let source = [TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 60),
                      TimelineSnapshot.Clip(id: "b", startFrame: 60, endFrame: 90)]
        for clips in [
            [TimelineSnapshot.Clip(id: "a", startFrame: 0, endFrame: 59)],
            [source[0], source[0]],
            [source[0], TimelineSnapshot.Clip(id: "b", startFrame: 59, endFrame: 89)],
            [TimelineSnapshot.Clip(id: "unknown", startFrame: 0, endFrame: 60)]
        ] {
            XCTAssertNil(TimelineClipEditFrameMap(sourceClips: source, clips: clips,
                                                  sourceTotalFrames: 90, totalFrames: 90))
        }
    }

    func testClipFrameMapLeavesGapsSilentAndSupportsDeletedClipWithoutStretching() throws {
        let source = [TimelineSnapshot.Clip(id: "a", startFrame: 10, endFrame: 60),
                      TimelineSnapshot.Clip(id: "b", startFrame: 60, endFrame: 90)]
        let map = try XCTUnwrap(TimelineClipEditFrameMap(
            sourceClips: source,
            clips: [.init(id: "b", startFrame: 10, endFrame: 40)],
            sourceTotalFrames: 90, totalFrames: 50))
        XCTAssertNil(map.sourceFrame(at: 9))
        XCTAssertEqual(map.sourceFrame(at: 10), 60)
        XCTAssertNil(map.sourceFrame(at: 40))
        let slice = try XCTUnwrap(map.visibleSlices(
            contentOffsetX: 0, contentWidth: 500, viewportWidth: 500).first)
        XCTAssertEqual(slice.sourceFrames, 60.0..<90.0)
        XCTAssertEqual(slice.destinationX, CGFloat(100)..<400)
        XCTAssertEqual(slice.sourceContentWidth, 900)
    }

    // MARK: - Present mode A/B switch

    func testPresentModeDefaultsToImmediateAfterModeAFailedItsDrawableGate() {
        // Build 656 field measurement, 177 drawable-stall records in one
        // session: drawable_wait_ms p50 5.94 / p95 11.42 / max 14.78 against
        // the 4.167 ms synchronous budget, with schedule_wait_ms 0,
        // drawable_nil_count 0 and in_flight_frames 0 throughout. The published
        // fallback criterion for the A/B was drawable_wait_max_ms < 4.167, so
        // mode A is out of the default position and mode B takes it.
        XCTAssertGreaterThan(
            5.94,
            TimelineWaveformGPUSceneRenderSampling.interactionBudgetMilliseconds,
            "the measured p50 wait alone exceeds the synchronous input budget"
        )
        XCTAssertEqual(
            TimelineWaveformGPUScenePresentModePolicy.defaultMode,
            .immediate
        )
        XCTAssertEqual(
            TimelineWaveformGPUScenePresentModePolicy.mode(forRawValue: nil),
            .immediate,
            "an unset AISS_METAL_PRESENT_MODE takes the measured-faster arm"
        )
        XCTAssertEqual(
            TimelineWaveformGPUScenePresentModePolicy.mode(
                forRawValue: "unrecognized"
            ),
            .immediate,
            "an unparseable override must not silently pick the other arm"
        )
        XCTAssertEqual(
            TimelineWaveformGPUScenePresentModePolicy.mode(forRawValue: "a"),
            .transaction,
            "mode A stays selectable for re-measurement"
        )
    }

    func testPresentModeParsesBothArmsCaseAndWhitespaceInsensitively() {
        for rawValue in ["a", "A", " transaction ", "CA", "sync"] {
            XCTAssertEqual(
                TimelineWaveformGPUScenePresentModePolicy.mode(
                    forRawValue: rawValue
                ),
                .transaction,
                "\(rawValue) selects mode A"
            )
        }
        for rawValue in ["b", "B", " immediate", "async", "command_buffer"] {
            XCTAssertEqual(
                TimelineWaveformGPUScenePresentModePolicy.mode(
                    forRawValue: rawValue
                ),
                .immediate,
                "\(rawValue) selects mode B"
            )
        }
    }

    func testPresentModeBindsLayerFlagToPresentCallSite() {
        // The layer flag and the present call site are one decision; mixing them
        // is what Apple documents as bypassing the transaction handshake.
        XCTAssertTrue(
            TimelineWaveformGPUScenePresentMode.transaction
                .presentsWithTransaction
        )
        XCTAssertFalse(
            TimelineWaveformGPUScenePresentMode.immediate
                .presentsWithTransaction
        )
    }

    // MARK: - Non-blocking drawable backpressure

    func testSubmissionPolicyKeepsOneDrawableFreeSoMainActorNeverWaits() {
        XCTAssertEqual(
            TimelineWaveformGPUSceneSubmissionPolicy.maximumInFlightFrameCount,
            TimelineWaveformGPUSceneSubmissionPolicy.maximumDrawableCount - 1,
            "one drawable stays free so nextDrawable() has no reason to block"
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 0
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 1
            )
        )
        XCTAssertFalse(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 2
            )
        )
        XCTAssertFalse(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 3
            )
        )
    }

    // MARK: - Drawable lifetime accounting

    func testTelemetryBalancesAcquiredPresentedAndDiscardedDrawables() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()

        telemetry.recordDrawableWait(milliseconds: 0.2, acquired: true)
        _ = telemetry.recordSubmission()
        telemetry.recordScheduled(latencyMilliseconds: 0.3)
        telemetry.recordPresentRequested()
        telemetry.recordPresented(latencyMilliseconds: 1.1)
        _ = telemetry.recordCompleted(
            latencyMilliseconds: 2.4,
            didComplete: true
        )

        var snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.drawableAcquiredCount, 1)
        XCTAssertEqual(snapshot.drawablePresentRequestedCount, 1)
        XCTAssertEqual(snapshot.drawablePresentAcknowledgedCount, 1)
        XCTAssertEqual(snapshot.inFlightFrameCount, 0)
        XCTAssertEqual(
            snapshot.unreturnedDrawableCount,
            0,
            "a fully presented frame leaves nothing checked out of the pool"
        )

        // Encoder-creation failure path: the drawable is discarded explicitly,
        // so it still balances instead of counting as a permanent pool loss.
        telemetry.recordDrawableWait(milliseconds: 0.1, acquired: true)
        telemetry.recordDrawableDiscarded()
        telemetry.recordExit(.encoderUnavailable)

        snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.drawableAcquiredCount, 2)
        XCTAssertEqual(snapshot.drawableDiscardedCount, 1)
        XCTAssertEqual(snapshot.unreturnedDrawableCount, 0)
        XCTAssertEqual(snapshot.exitCount(.encoderUnavailable), 1)

        // The failure the old code could not see: a drawable acquired and then
        // dropped without a present or an explicit discard permanently shrinks
        // the pool, and three of those exhaust it.
        telemetry.recordDrawableWait(milliseconds: 0.1, acquired: true)
        snapshot = telemetry.snapshot()
        XCTAssertEqual(
            snapshot.unreturnedDrawableCount,
            1,
            "a stranded drawable is now countable instead of invisible"
        )
    }

    func testTelemetryCountsNilDrawablesAndSeparatesEntriesFromSubmissions() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()

        for _ in 0..<3 {
            _ = telemetry.beginRender()
            telemetry.recordDrawableWait(
                milliseconds: 1_004.0,
                acquired: false
            )
            telemetry.recordExit(.drawableUnavailable)
        }

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.renderEntryCount, 3)
        XCTAssertEqual(
            snapshot.submittedFrameCount,
            0,
            "render entries and submissions must be separately visible; the "
                + "shipped scene only counted submissions, so a blocked "
                + "renderer looked identical to an idle one"
        )
        XCTAssertEqual(snapshot.drawableNilCount, 3)
        XCTAssertEqual(snapshot.exitCount(.drawableUnavailable), 3)
        XCTAssertGreaterThan(snapshot.drawableWaitMaximumMilliseconds, 1_000)
    }

    func testTelemetryReplaysExactlyOneCoalescedFrameAfterBackpressure() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()

        _ = telemetry.recordSubmission()
        _ = telemetry.recordSubmission()
        XCTAssertFalse(
            telemetry.admitsSubmission(),
            "the pool limit denies a third in-flight frame"
        )
        telemetry.recordExit(.inFlightBackpressure)

        XCTAssertTrue(
            telemetry.recordCompleted(
                latencyMilliseconds: 1.0,
                didComplete: true
            ),
            "a denied input frame is replayed as soon as a slot frees"
        )
        XCTAssertFalse(
            telemetry.recordCompleted(
                latencyMilliseconds: 1.0,
                didComplete: true
            ),
            "the replay is requested once, so completions cannot loop"
        )

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.inFlightFrameCount, 0)
        XCTAssertEqual(snapshot.maximumObservedInFlightFrameCount, 2)
        XCTAssertEqual(snapshot.coalescedRenderRequestCount, 1)
        XCTAssertEqual(snapshot.exitCount(.inFlightBackpressure), 1)
    }

    // MARK: - Build 665: drawable-pool backpressure (presentation, not GPU)

    /// One full acquire -> submit -> present-request -> presented -> completed
    /// cycle, in the order the physical device produces them.
    private func recordSettledDrawableCycle(
        _ telemetry: TimelineWaveformGPUSceneRenderTelemetry
    ) {
        telemetry.recordDrawableWait(milliseconds: 0.01, acquired: true)
        _ = telemetry.recordSubmission()
        telemetry.recordPresentRequested()
        telemetry.recordPresented(latencyMilliseconds: 16.0)
        _ = telemetry.recordCompleted(
            latencyMilliseconds: 1.0,
            didComplete: true
        )
    }

    /// The GPU finishes in ~1 ms and the display acknowledges ~25 ms later, so
    /// the drawable is still checked out long after the completion handler ran.
    private func recordCompletedButUnpresentedDrawable(
        _ telemetry: TimelineWaveformGPUSceneRenderTelemetry
    ) {
        telemetry.recordDrawableWait(milliseconds: 0.01, acquired: true)
        _ = telemetry.recordSubmission()
        telemetry.recordPresentRequested()
        _ = telemetry.recordCompleted(
            latencyMilliseconds: 1.0,
            didComplete: true
        )
    }

    func testSubmissionPolicyCountsDrawablesCheckedOutOfThePool() {
        let usable = TimelineWaveformGPUSceneSubmissionPolicy
            .usableDrawableCount
        let poolSize = TimelineWaveformGPUSceneSubmissionPolicy
            .maximumDrawableCount
        // Admitted while the pool still has a drawable the layer can actually
        // hand back — one below the pool size, because the frame on screen is
        // not recyclable yet.
        for checkedOut in 0..<usable {
            XCTAssertTrue(
                TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                    inFlightFrameCount: 0,
                    checkedOutDrawableCount: checkedOut,
                    isPresentAcknowledgementObserved: true
                ),
                "\(checkedOut) checked out still leaves a usable drawable"
            )
        }
        // Denied from the usable bound upwards, including the pool size itself.
        for checkedOut in usable...poolSize {
            XCTAssertFalse(
                TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                    inFlightFrameCount: 0,
                    checkedOutDrawableCount: checkedOut,
                    isPresentAcknowledgementObserved: true
                ),
                "\(checkedOut) checked out is where nextDrawable() blocks"
            )
        }
        // The GPU-queue gate still applies on its own.
        XCTAssertFalse(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 2,
                checkedOutDrawableCount: 0,
                isPresentAcknowledgementObserved: true
            )
        )
        // Fail open where presentation is never acknowledged (Simulator SDK
        // has no addPresentedHandler): the surface must keep submitting.
        XCTAssertTrue(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 0,
                checkedOutDrawableCount: 9,
                isPresentAcknowledgementObserved: false
            )
        )
    }

    func testBackpressureExitIsCountableAndNameableSoAZeroMeansZero() {
        // Build 666 logged no `exit_presented_drawable_backpressure_count` at
        // all, which leaves two readings: the gate never denied, or the counter
        // cannot reach the log. This closes the second reading, so a future
        // absence can only ever mean the count is 0.
        //
        // The emitter walks `allCases` and writes `exit_<logName>_count` for
        // every count above 0, which is why the same records do carry
        // `exit_duplicate_submission_count` and
        // `exit_waveform_not_resident_count`.
        let reason = TimelineWaveformGPUSceneRenderExitReason
            .presentedDrawableBackpressure
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderExitReason.allCases.contains(reason),
            "a case outside allCases can never be emitted"
        )
        XCTAssertEqual(reason.logName, "presented_drawable_backpressure")
        XCTAssertLessThan(
            reason.rawValue,
            TimelineWaveformGPUSceneRenderExitReason.allCases.count,
            "the counter array is sized by allCases and indexed by rawValue"
        )

        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        XCTAssertEqual(telemetry.snapshot().exitCount(reason), 0)
        telemetry.recordExit(reason)
        XCTAssertEqual(
            telemetry.snapshot().exitCount(reason),
            1,
            "recordExit must land in the slot the emitter reads"
        )
    }

    func testUsableDrawableCountIsOneBelowThePoolTheLayerIsGiven() {
        // Build 666 measured the previous bound and refuted it. Sessions
        // D0A78DE5 and 66E3B566, 22 records with `drawable_wait_ms`, split with
        // no exceptions on the count read after acquisition:
        //
        //   after acquire 1 (gate saw 0): n=2,  wait 0.293 - 0.315 ms
        //   after acquire 2 (gate saw 1): n=3,  wait 0.006 - 0.015 ms
        //   after acquire 3 (gate saw 2): n=17, wait 1.586 - 7.009 ms
        //
        // So the acquisition the gate admitted at a checked-out count of 2 is
        // exactly the one that blocked the main actor.
        XCTAssertEqual(
            TimelineWaveformGPUSceneSubmissionPolicy.usableDrawableCount,
            TimelineWaveformGPUSceneSubmissionPolicy.maximumDrawableCount - 1
        )
        XCTAssertFalse(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 0,
                checkedOutDrawableCount: 2,
                isPresentAcknowledgementObserved: true
            ),
            "a gate that admits here is the 1.6-7.0 ms main-actor block"
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 0,
                checkedOutDrawableCount: 1,
                isPresentAcknowledgementObserved: true
            ),
            "one checked out measured 0.006-0.015 ms, so it must stay admitted"
        )
        // Fail open where presentation is never acknowledged: an unbounded
        // count must not be able to starve a target that has no
        // addPresentedHandler at all.
        XCTAssertTrue(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: 0,
                checkedOutDrawableCount: 99,
                isPresentAcknowledgementObserved: false
            )
        )
    }

    func testTelemetryDeniesSubmissionWhileCompletedFramesStayUnpresented() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        // Establish that this target acknowledges presentation at all.
        recordSettledDrawableCycle(telemetry)
        XCTAssertTrue(telemetry.admitsSubmission())
        XCTAssertNil(telemetry.submissionDenialReason())

        // Build 665 field shape, session DCAC50D2 /
        // interaction_project_drag_100_waveform_settled: completed_latency_ms
        // 0.45-1.47 with presented_latency_ms 21.6-26.4 and in_flight_frames 0
        // on the same stall records.
        for _ in 0..<TimelineWaveformGPUSceneSubmissionPolicy
            .maximumDrawableCount {
            recordCompletedButUnpresentedDrawable(telemetry)
        }

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(
            snapshot.inFlightFrameCount,
            0,
            "the GPU queue is empty, which is why the shipped gate opened"
        )
        XCTAssertEqual(
            snapshot.checkedOutDrawableCount,
            TimelineWaveformGPUSceneSubmissionPolicy.maximumDrawableCount
        )
        XCTAssertTrue(snapshot.isPresentAcknowledgementObserved)
        // Mutation detector: the shipped completion-only gate admits here, and
        // that admission is what blocked the main actor for 5.06-6.46 ms
        // (max 14.13) inside the synchronous drag input frame.
        XCTAssertTrue(
            TimelineWaveformGPUSceneSubmissionPolicy.admitsSubmission(
                inFlightFrameCount: snapshot.inFlightFrameCount
            ),
            "the regression this pins is that the GPU-queue gate says yes"
        )
        XCTAssertFalse(
            telemetry.admitsSubmission(),
            "no drawable is free, so this input frame must not acquire one"
        )
        XCTAssertEqual(
            telemetry.submissionDenialReason(),
            .presentedDrawableBackpressure,
            "the denial reason separates a full pool from a busy GPU queue"
        )
    }

    func testPresentationAcknowledgementReplaysExactlyOneCoalescedFrame() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        recordSettledDrawableCycle(telemetry)
        for _ in 0..<TimelineWaveformGPUSceneSubmissionPolicy
            .maximumDrawableCount {
            recordCompletedButUnpresentedDrawable(telemetry)
        }
        XCTAssertFalse(telemetry.admitsSubmission())
        telemetry.recordExit(.presentedDrawableBackpressure)

        // The GPU completion can no longer be what reopens the gate: both
        // frames already completed. Only the presentation acknowledgement
        // returns a drawable to the pool, so it owns the replay.
        //
        // The first acknowledgement is not enough. It drops the checked-out
        // count to the pool size minus one, which is the state build 666
        // measured `nextDrawable()` blocking in for 1.6-7.0 ms. Replaying there
        // would walk straight back into that block, so the pending replay is
        // held — not dropped — until the count is genuinely admissible.
        XCTAssertFalse(
            telemetry.recordPresented(latencyMilliseconds: 25.0),
            "one returned drawable still leaves the acquisition blocking"
        )
        XCTAssertTrue(
            telemetry.recordPresented(latencyMilliseconds: 25.0),
            "the denied packet is replayed as soon as a drawable comes back"
        )
        XCTAssertFalse(
            telemetry.recordPresented(latencyMilliseconds: 25.0),
            "the replay is requested once, so acknowledgements cannot loop"
        )

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(
            snapshot.checkedOutDrawableCount,
            TimelineWaveformGPUSceneSubmissionPolicy.maximumDrawableCount - 3,
            "three acknowledgements returned three drawables to the pool"
        )
        XCTAssertEqual(snapshot.coalescedRenderRequestCount, 1)
        XCTAssertEqual(
            snapshot.exitCount(.presentedDrawableBackpressure),
            1
        )
        XCTAssertTrue(telemetry.admitsSubmission())
    }

    func testDrawableBackpressureStaysDisarmedWithoutPresentedHandler() {
        // Simulator/unacknowledged target: acquired drawables never come back
        // through addPresentedHandler. Failing closed here would freeze the
        // waveform, so the gate must stay on the completion-only behavior.
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        for _ in 0..<5 {
            recordCompletedButUnpresentedDrawable(telemetry)
        }

        let snapshot = telemetry.snapshot()
        XCTAssertFalse(snapshot.isPresentAcknowledgementObserved)
        XCTAssertEqual(snapshot.checkedOutDrawableCount, 5)
        XCTAssertTrue(
            telemetry.admitsSubmission(),
            "an unacknowledged target keeps submitting instead of starving"
        )
        XCTAssertNil(telemetry.submissionDenialReason())
    }

    func testPresentedHandlerOwnsTheDrawablePoolReplay() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        let presentedHandler = try XCTUnwrap(
            source.range(of: "drawable.addPresentedHandler")
        )
        // The scheduled handler is the next statement after the presented
        // handler closes, so this bounds the search to that closure alone: the
        // replay inside `addCompletedHandler` further down must not satisfy it.
        let nextStatement = try XCTUnwrap(
            source.range(
                of: "commandBuffer.addScheduledHandler",
                range: presentedHandler.upperBound..<source.endIndex
            )
        )
        let replay = try XCTUnwrap(
            source.range(
                of: "renderLastPresentation()",
                range: presentedHandler.upperBound..<nextStatement.lowerBound
            ),
            "the drawable pool slot returns in the presented handler, so the "
                + "coalesced replay has to be requested there"
        )
        XCTAssertLessThan(presentedHandler.lowerBound, replay.lowerBound)
        XCTAssertTrue(
            source.contains(
                "telemetry.recordExit(.presentedDrawableBackpressure)"
            ),
            "a full drawable pool must be a named exit, not a silent wait"
        )
    }

    // MARK: - Display-grid readings

    func testDisplayGridReadingsStayEmptyUntilTwoAcknowledgementsExist() {
        // One acknowledgement cannot describe a grid. Reporting a step or a
        // phase from it would invent a refresh period, so the readings stay 0
        // and the analysis can tell "not measured" from "measured as zero".
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        telemetry.recordPresented(
            latencyMilliseconds: 16.0,
            generation: 1,
            presentedHostTime: 1_000.0,
            encodeEndedHostTime: 999.984
        )

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.lastPresentedStepMilliseconds, 0)
        XCTAssertEqual(snapshot.minimumPresentedStepMilliseconds, 0)
        XCTAssertEqual(snapshot.lastPresentedSubmitPhaseMilliseconds, 0)
        XCTAssertEqual(snapshot.lastPresentedLatencyMilliseconds, 16.0)
    }

    func testSubmitPhaseIsMeasuredAgainstThePreviousAcknowledgement() {
        // The 665 question restated as arithmetic. A 120 Hz grid, one
        // acknowledgement per refresh, and the only thing that moves between
        // the two cases below is how deep into the refresh period the encode
        // finished: 0.1 ms in the settled case, 6.1 ms after a 6 ms
        // main-thread drawable wait. If the second case's latency is one whole
        // period longer, the frame missed a deadline it could still have made.
        let period = 8.338 / 1_000
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        var presentedHostTime = 1_000.0
        telemetry.recordPresented(
            latencyMilliseconds: 0,
            generation: 1,
            presentedHostTime: presentedHostTime,
            encodeEndedHostTime: 0
        )

        presentedHostTime += period
        telemetry.recordPresented(
            latencyMilliseconds: 16.676,
            generation: 2,
            presentedHostTime: presentedHostTime,
            encodeEndedHostTime: presentedHostTime - period + 0.1 / 1_000
        )
        var snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.lastPresentedStepMilliseconds, 8.338, accuracy: 0.001)
        XCTAssertEqual(snapshot.minimumPresentedStepMilliseconds, 8.338, accuracy: 0.001)
        XCTAssertEqual(
            snapshot.lastPresentedSubmitPhaseMilliseconds,
            0.1,
            accuracy: 0.001,
            "phase is the offset from the PREVIOUS acknowledgement, so a "
                + "settled frame reads near zero rather than near one period"
        )

        presentedHostTime += period
        telemetry.recordPresented(
            latencyMilliseconds: 25.014,
            generation: 3,
            presentedHostTime: presentedHostTime,
            encodeEndedHostTime: presentedHostTime - period + 6.1 / 1_000
        )
        snapshot = telemetry.snapshot()
        XCTAssertEqual(
            snapshot.lastPresentedSubmitPhaseMilliseconds,
            6.1,
            accuracy: 0.001
        )
        XCTAssertEqual(
            snapshot.minimumPresentedStepMilliseconds,
            8.338,
            accuracy: 0.001,
            "the minimum step is the refresh period, so it must not drift "
                + "with the frame that arrived late"
        )
    }

    func testMinimumPresentedStepIgnoresSkippedRefreshes() {
        // A layer that misses a refresh reports a 2-period step. The refresh
        // period is the SMALLEST step observed, so a skipped frame must not be
        // able to double the divisor the analysis uses.
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        let period = 8.338 / 1_000
        var presentedHostTime = 500.0
        for step in [0.0, 2, 1, 3, 1] {
            presentedHostTime += period * step
            telemetry.recordPresented(
                latencyMilliseconds: 8.338 * step,
                generation: 1,
                presentedHostTime: presentedHostTime,
                encodeEndedHostTime: presentedHostTime - period
            )
        }

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(
            snapshot.minimumPresentedStepMilliseconds,
            8.338,
            accuracy: 0.001
        )
        XCTAssertEqual(
            snapshot.lastPresentedStepMilliseconds,
            8.338,
            accuracy: 0.001
        )
    }

    func testPresentedGenerationLagReportsCurrentVisiblePacketDistance() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        _ = telemetry.recordSubmission(generation: 40)
        telemetry.recordPresented(latencyMilliseconds: 8.3, generation: 38)

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.presentedGenerationLag, 2)
        XCTAssertEqual(snapshot.maximumPresentedGenerationLag, 2)
    }

    func testDisplayGridReadingsAreEmittedOnTheSharedThresholdRecord() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        for field in [
            "presented_step_ms",
            "presented_step_min_ms",
            "presented_submit_phase_ms"
        ] {
            XCTAssertTrue(
                source.contains("\"\(field)\""),
                "\(field) has to reach the field log next to "
                    + "presented_latency_ms, or the stall record still cannot "
                    + "separate a missed deadline from compositor cost"
            )
        }
        XCTAssertTrue(
            source.contains("presented.presentedTime"),
            "the display grid is the drawable's own timestamp; the callback "
                + "wake-up time is not on the grid"
        )
    }

    func testDrawablePresentedTimeWinsAndCallbackTimeIsFallbackOnly() {
        XCTAssertEqual(
            TimelineWaveformGPUScenePresentedTimePolicy.resolvedHostTime(
                drawablePresentedTime: 100,
                callbackHostTime: 999
            ),
            100,
            "callback wake-up can be much later than actual presentation"
        )
        let unusablePresentedTimes: [TimeInterval] = [
            0,
            -1,
            .infinity,
            .nan
        ]
        for unusablePresentedTime in unusablePresentedTimes {
            XCTAssertEqual(
                TimelineWaveformGPUScenePresentedTimePolicy.resolvedHostTime(
                    drawablePresentedTime: unusablePresentedTime,
                    callbackHostTime: 999
                ),
                999
            )
        }
    }

    func testTelemetryCountsFailedCompletionsSeparately() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        _ = telemetry.recordSubmission()
        _ = telemetry.recordCompleted(
            latencyMilliseconds: 3.0,
            didComplete: false
        )

        let snapshot = telemetry.snapshot()
        XCTAssertEqual(snapshot.completedCount, 1)
        XCTAssertEqual(snapshot.failedCompletionCount, 1)
        XCTAssertEqual(snapshot.inFlightFrameCount, 0)
    }

    // MARK: - Threshold-gated diagnostics

    func testRenderSamplingKeepsPeriodicCadenceAndStaysSilentOnNormalFrames() {
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderSampling.isPeriodicSample(
                submittedFrameCount: 1
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderSampling.isPeriodicSample(
                submittedFrameCount: 240
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderSampling.isPeriodicSample(
                submittedFrameCount: 480
            )
        )
        XCTAssertFalse(
            TimelineWaveformGPUSceneRenderSampling.isPeriodicSample(
                submittedFrameCount: 0
            )
        )
        XCTAssertFalse(
            TimelineWaveformGPUSceneRenderSampling.isPeriodicSample(
                submittedFrameCount: 2
            ),
            "normal frames never write a diagnostics record"
        )
    }

    func testRenderSamplingFlagsOnlyOverBudgetStages() {
        XCTAssertEqual(
            TimelineWaveformGPUSceneRenderSampling
                .interactionBudgetMilliseconds,
            1_000.0 / 240.0,
            accuracy: 0.000_1
        )
        XCTAssertEqual(
            TimelineWaveformGPUSceneRenderSampling
                .presentationBudgetMilliseconds,
            1_000.0 / 120.0,
            accuracy: 0.000_1
        )
        XCTAssertFalse(
            TimelineWaveformGPUSceneRenderSampling.exceedsBudget(
                drawableWaitMilliseconds: 0.2,
                scheduleWaitMilliseconds: 0.4,
                renderTotalMilliseconds: 1.1
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderSampling.exceedsBudget(
                drawableWaitMilliseconds: 1_004,
                scheduleWaitMilliseconds: 0,
                renderTotalMilliseconds: 1_004.5
            ),
            "a blocked nextDrawable() is always recorded"
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderSampling.exceedsBudget(
                drawableWaitMilliseconds: 0.1,
                scheduleWaitMilliseconds: 6.2,
                renderTotalMilliseconds: 6.6
            ),
            "mode A's waitUntilScheduled() is measured against 4.167 ms"
        )
    }

    func testThresholdLoggingIsRateLimitedSoDiagnosticsCannotFlood() {
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderSampling.allowsThresholdLog(
                now: 12.0,
                lastThresholdLogTime: 0
            ),
            "the first over-budget frame is always recorded"
        )
        XCTAssertFalse(
            TimelineWaveformGPUSceneRenderSampling.allowsThresholdLog(
                now: 12.1,
                lastThresholdLogTime: 12.0
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUSceneRenderSampling.allowsThresholdLog(
                now: 12.25,
                lastThresholdLogTime: 12.0
            )
        )
    }

    // MARK: - Duplicate submission identity

    func testSubmissionKeyDropsOnlyPixelIdenticalResubmissions() {
        let plan = TimelineWaveformGPUSceneDrawPlan(
            levelIndex: 2,
            firstPeakIndex: 128,
            peakCount: 582,
            decimation: 1
        )
        let base = TimelineWaveformGPUSceneSubmissionKey(
            configurationGeneration: 7,
            waveformRevision: 0xdead_beef_dead_beef,
            documentVersion: 11,
            projectFrame: 588,
            totalFrames: 101_557,
            contentOffsetX: -1_024.5,
            contentWidth: 289_014.3,
            viewportWidth: 1_024,
            drawableWidth: 2_048,
            drawableHeight: 240,
            drawPlan: plan
        )

        XCTAssertEqual(base, base, "an unchanged frame is dropped, not redrawn")

        let variants: [TimelineWaveformGPUSceneSubmissionKey] = [
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: 8,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: 1,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: 12,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: 589,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: 101_558,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: -1_024.6,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: 289_015,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: 1_025,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: 2_049,
                drawableHeight: base.drawableHeight,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: 241,
                drawPlan: base.drawPlan
            ),
            TimelineWaveformGPUSceneSubmissionKey(
                configurationGeneration: base.configurationGeneration,
                waveformRevision: base.waveformRevision,
                documentVersion: base.documentVersion,
                projectFrame: base.projectFrame,
                totalFrames: base.totalFrames,
                contentOffsetX: base.contentOffsetX,
                contentWidth: base.contentWidth,
                viewportWidth: base.viewportWidth,
                drawableWidth: base.drawableWidth,
                drawableHeight: base.drawableHeight,
                drawPlan: TimelineWaveformGPUSceneDrawPlan(
                    levelIndex: 2,
                    firstPeakIndex: 129,
                    peakCount: 582,
                    decimation: 1
                )
            )
        ]

        for (index, variant) in variants.enumerated() {
            XCTAssertNotEqual(
                base,
                variant,
                "variant \(index) changes visible output and must redraw"
            )
        }
    }

    // MARK: - Waveform revision log identity

    func testRevisionTokenKeepsIdentityThatIntClampingDestroyed() {
        // Physical log evidence: presented_waveform_revision was
        // 9223372036854775807 = Int64.max. The waveform revision is a 64-bit
        // FNV-1a fingerprint, so roughly half of all revisions saturated to the
        // same value under Int(clamping:). It was never a sentinel.
        let firstRevision = UInt64.max
        let secondRevision = UInt64.max - 1

        XCTAssertEqual(Int(clamping: firstRevision), Int.max)
        XCTAssertEqual(
            Int(clamping: secondRevision),
            Int.max,
            "two different revisions collapsed onto the same logged value"
        )
        XCTAssertNotEqual(
            TimelineWaveformGPUSceneRevisionToken.text(firstRevision),
            TimelineWaveformGPUSceneRevisionToken.text(secondRevision),
            "hex keeps all 64 bits so surface swaps stay distinguishable"
        )
        XCTAssertEqual(
            TimelineWaveformGPUSceneRevisionToken.text(0),
            "0000000000000000"
        )
        XCTAssertEqual(
            TimelineWaveformGPUSceneRevisionToken.text(nil),
            "none",
            "an absent previous revision is distinct from revision 0"
        )
    }

    // MARK: - Structural invariants of the render path

    func testDrawableAcquisitionCannotBlockTheMainActorRenderPath() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        let acquirerStart = try XCTUnwrap(
            source.range(
                of: "nonisolated final class "
                    + "TimelineWaveformGPUSceneDrawableAcquirer"
            )
        )
        let mainActorViewStart = try XCTUnwrap(
            source.range(
                of: "@MainActor\nfinal class "
                    + "TimelineWaveformGPUSceneUIView"
            )
        )
        let nextDrawable = try XCTUnwrap(
            source.range(of: "let drawable = layer.nextDrawable()")
        )
        XCTAssertGreaterThan(nextDrawable.lowerBound, acquirerStart.lowerBound)
        XCTAssertLessThan(
            nextDrawable.lowerBound,
            mainActorViewStart.lowerBound,
            "nextDrawable must live on the render-thread acquirer, never in "
                + "the main-actor UIView"
        )
        let mainActorView = source[mainActorViewStart.lowerBound...]
        XCTAssertFalse(mainActorView.contains("metalLayer.nextDrawable()"))
        XCTAssertTrue(mainActorView.contains("drawableAcquirer.acquire"))
        XCTAssertTrue(
            mainActorView.contains("isDrawableAcquisitionPending = true"),
            "one pending acquisition coalesces all newer input packets"
        )
        XCTAssertTrue(
            source.contains("fields[\"blocks_main_actor\"] = .bool(false)"),
            "device telemetry must distinguish an off-main display wait from "
                + "an input-thread stall"
        )
    }

    func testDeferredDrawableAcquisitionReplaysLatestPinchGeometry() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        XCTAssertTrue(
            source.contains("private var latestPinchPresentation:"),
            "a deferred drawable needs a retained transient pinch packet"
        )
        let pinchStart = try XCTUnwrap(
            source.range(of: "    func applyTimelinePinchGeometry(")
        )
        let pinchEnd = try XCTUnwrap(
            source.range(
                of: "    func finishTimelinePinchGeometry(",
                range: pinchStart.upperBound..<source.endIndex
            )
        )
        let pinchBody = source[pinchStart.upperBound..<pinchEnd.lowerBound]
        XCTAssertTrue(
            pinchBody.contains("latestPinchPresentation = (scene: scene, packet: pinchPacket)"),
            "each pinch callback must replace the deferred presentation packet"
        )
        let acquisitionStart = try XCTUnwrap(
            source.range(of: "drawableAcquirer.acquire { [weak self] result in")
        )
        let acquisitionEnd = try XCTUnwrap(
            source.range(
                of: "        guard let commandBuffer = commandQueue.makeCommandBuffer()",
                range: acquisitionStart.upperBound..<source.endIndex
            )
        )
        let acquisitionBody = source[acquisitionStart.upperBound..<acquisitionEnd.lowerBound]
        XCTAssertTrue(
            acquisitionBody.contains("latestPresentationForDrawableAcquisition()"),
            "off-main drawable completion must select the newest transient packet"
        )
        XCTAssertFalse(
            acquisitionBody.contains("let latestScene = self.lastScene"),
            "the committed packet freezes pinch geometry until release"
        )
    }

    func testEveryPostAcquisitionExitReturnsTheDrawableAndTimesTheWait() throws
    {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        XCTAssertTrue(
            source.contains("let beganAt = CACurrentMediaTime()"),
            "the off-main nextDrawable() wait remains measured"
        )
        XCTAssertTrue(source.contains("telemetry.recordDrawableWait("))
        XCTAssertTrue(source.contains("telemetry.recordDrawableDiscarded()"))
        XCTAssertTrue(
            source.contains("commandBuffer.waitUntilScheduled()"),
            "mode A follows commit -> waitUntilScheduled -> drawable.present()"
        )
        XCTAssertTrue(source.contains("drawable.present()"))
        XCTAssertTrue(source.contains("commandBuffer.present(drawable)"))
        XCTAssertTrue(
            source.contains(
                "metalLayer.presentsWithTransaction = presentMode"
                    + ".presentsWithTransaction"
            ),
            "the layer flag can never disagree with the present call site"
        )
        XCTAssertFalse(
            source.contains("metalLayer.presentsWithTransaction = true"),
            "the presentation contract is mode-driven, not hard-coded"
        )
    }

    // MARK: - Interaction fallback can never outlive its gesture

    /// Owner report on 00.00.29 (30), edit mode: the waveform lane disappears
    /// while a drag is in flight and returns on release.
    ///
    /// The hand-off that hides `metalLayer` completes ONLY when a new drawable
    /// is acknowledged for the exact pending `(generation, projectFrame)`. Every
    /// render exit that neither submits nor owes a replay therefore strands the
    /// hidden layer with no owner left to un-hide it. Field log
    /// `TaptionLogs-20260804-142436` (build 30) contains exactly that shape:
    /// `timeline_gpu_waveform_interaction_fallback` pairs with
    /// `fallback_duration_ms` 7379.1 (05:20:46.599Z) and 3523.8
    /// (05:21:25.315Z) — seconds, not gestures.
    func testNonReplayableRenderExitsDoNotOwnAPendingPresentation() {
        for reason in TimelineWaveformGPUSceneRenderExitReason.allCases {
            switch reason {
            case .drawableAcquisitionPending,
                 .inFlightBackpressure,
                 .presentedDrawableBackpressure:
                XCTAssertTrue(
                    reason.replaysLatestPresentation,
                    "\(reason.logName) owes a replay from a completion, "
                        + "acquisition or presentation acknowledgement"
                )
            default:
                XCTAssertFalse(
                    reason.replaysLatestPresentation,
                    "\(reason.logName) presents nothing further, so the "
                        + "interaction fallback must not keep waiting on it"
                )
            }
        }
    }

    func testInteractionFallbackEndsWithTheGestureOnEveryExitPath() throws {
        let source = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        // 1. Identical pixels: the hidden layer ALREADY holds this frame, so
        //    the hand-off is complete without any new drawable. This is the
        //    gesture that ends on the packet it started from.
        XCTAssertTrue(
            source.contains(
                "            telemetry.recordExit(.duplicateSubmission)"
            )
        )
        XCTAssertTrue(
            source.contains(
                "            finishInteractionFallbackIfPossible(\n"
                    + "                presentedGeneration: packet.generation,\n"
                    + "                presentedProjectFrame: packet.projectFrame\n"
                    + "            )\n"
                    + "            return .duplicateSubmission"
            ),
            "a duplicate submission must complete an active hand-off"
        )
        // 2. Fail-closed at the exact gesture-end edge, not on a timer.
        XCTAssertTrue(
            source.contains(
                "            let exitReason = self.renderLastPresentation()\n"
                    + "            self.restoreMetalIfInteractionFallbackIsStranded(\n"
                    + "                exitReason: exitReason\n"
                    + "            )"
            )
        )
        XCTAssertTrue(
            source.contains(
                "        guard isInteractionFallbackActive,\n"
                    + "              let exitReason,\n"
                    + "              !exitReason.replaysLatestPresentation,\n"
                    + "              !BackgroundAnalysisInteractionGate.shared.isInteractionActive,\n"
                    + "              !isPinchActive else {"
            ),
            "the stranded restore stays bounded to a finished, non-pinch gesture"
        )
        XCTAssertTrue(
            source.contains(
                #""status": .string("metal_restored_after_stranded_exit")"#
            )
        )
        XCTAssertFalse(
            source.contains("asyncAfter"),
            "no timer may own waveform visibility"
        )
    }

    // MARK: - waveform_surface_state (owner: "웨이브폼의 상태를 로그로 확인하게 추가")

    /// The "사라짐" proof field. `0` while the retained page contains the
    /// visible viewport, and the exact uncovered fraction when it does not.
    func testUncoveredViewportRatioMeasuresTheBlankFractionOfTheViewport() {
        let policy = WaveformSurfaceStatePolicy.self
        // Page [4_400, 8_400) around a 1_000pt viewport at visibleLeft 5_900.
        XCTAssertEqual(
            policy.uncoveredViewportRatio(
                windowOriginX: 4_400,
                windowWidth: 4_000,
                contentOffsetX: -5_900,
                viewportWidth: 1_000,
                contentWidth: 100_000
            ),
            0,
            accuracy: 0.000_1
        )
        // Page ends halfway through the viewport.
        XCTAssertEqual(
            policy.uncoveredViewportRatio(
                windowOriginX: 2_400,
                windowWidth: 4_000,
                contentOffsetX: -5_900,
                viewportWidth: 1_000,
                contentWidth: 100_000
            ),
            0.5,
            accuracy: 0.000_1
        )
        // Page has left the viewport entirely: a blank lane.
        XCTAssertEqual(
            policy.uncoveredViewportRatio(
                windowOriginX: 0,
                windowWidth: 4_000,
                contentOffsetX: -20_000,
                viewportWidth: 1_000,
                contentWidth: 100_000
            ),
            1,
            accuracy: 0.000_1
        )
        // Degenerate geometry never invents a blank.
        XCTAssertEqual(
            policy.uncoveredViewportRatio(
                windowOriginX: .nan,
                windowWidth: 4_000,
                contentOffsetX: -20_000,
                viewportWidth: 1_000,
                contentWidth: 100_000
            ),
            0,
            accuracy: 0.000_1
        )
    }

    /// Bounded volume: every state change is recorded, an unchanged idle sample
    /// is not, and a gesture contributes at most one row per second.
    func testSurfaceStateEmitsOnChangeAndSamplesAtMostOncePerSecondWhileDragging() {
        var idle = WaveformSurfaceStateSnapshot()
        idle.renderer = .metal
        XCTAssertTrue(
            WaveformSurfaceStatePolicy.shouldEmit(
                previous: nil,
                candidate: idle,
                now: 10,
                lastEmittedAt: 0
            )
        )
        XCTAssertFalse(
            WaveformSurfaceStatePolicy.shouldEmit(
                previous: idle,
                candidate: idle,
                now: 10_000,
                lastEmittedAt: 0
            ),
            "an unchanged idle sample must never write a row"
        )

        var handedOff = idle
        handedOff.renderer = .fallbackCanvas
        handedOff.reason = "interaction_gate"
        XCTAssertTrue(
            WaveformSurfaceStatePolicy.shouldEmit(
                previous: idle,
                candidate: handedOff,
                now: 10.001,
                lastEmittedAt: 10
            ),
            "a renderer hand-off is always recorded"
        )

        var dragging = handedOff
        dragging.isInteractionActive = true
        XCTAssertFalse(
            WaveformSurfaceStatePolicy.shouldEmit(
                previous: dragging,
                candidate: dragging,
                now: 10.5,
                lastEmittedAt: 10
            ),
            "a 120 Hz drag must not write 120 rows a second"
        )
        XCTAssertTrue(
            WaveformSurfaceStatePolicy.shouldEmit(
                previous: dragging,
                candidate: dragging,
                now: 11,
                lastEmittedAt: 10
            )
        )
        XCTAssertEqual(
            WaveformSurfaceStatePolicy.interactionSampleInterval,
            1
        )
        XCTAssertEqual(WaveformSurfaceStatePolicy.sessionRecordCap, 400)
    }

    /// `placed_stale` follows the packet the retained host actually accepted,
    /// not an inference from whether an interaction happened to be active.
    func testInstalledHostPacketOwnsPlacedStaleTruth() {
        let ledger = WaveformSurfaceStateLedger()
        ledger.recordRetainedPage(
            originX: 4_400,
            width: 10_000,
            residentViewportCount: 10,
            direction: .stationary,
            retainedPageGeneration: 1,
            retainedFrameRange: 0...399,
            contentOffsetX: -5_900,
            viewportWidth: 1_000,
            contentWidth: 100_000,
            isInteractionActive: false,
            now: 100
        )
        XCTAssertTrue(
            ledger.snapshot.placedStale,
            "a resolved candidate is pending until the host installs it"
        )
        XCTAssertEqual(ledger.snapshot.rasterGeneration, 1)
        XCTAssertEqual(ledger.snapshot.uncoveredViewportRatio, 0)
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "waveform-host-a",
                installationPermitted: true,
                configurationAccepted: false,
                retainedPageGeneration: 1,
                retainedFrameRange: 0...399,
                ledger: ledger,
                now: 100.005
            )
        XCTAssertTrue(ledger.snapshot.placedStale)
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "waveform-host-a",
                installationPermitted: true,
                configurationAccepted: true,
                retainedPageGeneration: 1,
                retainedFrameRange: 0...399,
                ledger: ledger,
                now: 100.01
            )
        XCTAssertFalse(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.placedGeneration, 1)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 1)
        XCTAssertEqual(ledger.snapshot.installedRetainedFrameLower, 0)
        XCTAssertEqual(ledger.snapshot.installedRetainedFrameUpper, 399)

        // Same page, live drag: no new raster, nothing goes stale.
        ledger.recordRetainedPage(
            originX: 4_400,
            width: 10_000,
            residentViewportCount: 10,
            direction: .stationary,
            retainedPageGeneration: 1,
            retainedFrameRange: 0...399,
            contentOffsetX: -6_100,
            viewportWidth: 1_000,
            contentWidth: 100_000,
            isInteractionActive: true,
            now: 100.1
        )
        XCTAssertFalse(ledger.snapshot.placedStale)

        // An ordinary same-capacity pinch candidate is blocked by the host and
        // therefore stays stale with the previously installed packet.
        ledger.recordRetainedPage(
            originX: 5_400,
            width: 10_000,
            residentViewportCount: 10,
            direction: .towardLaterFrames,
            retainedPageGeneration: 2,
            retainedFrameRange: 100...499,
            contentOffsetX: -6_400,
            viewportWidth: 1_000,
            contentWidth: 100_000,
            isInteractionActive: true,
            now: 100.2
        )
        XCTAssertTrue(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.rasterGeneration, 2)
        XCTAssertEqual(ledger.snapshot.placedGeneration, 1)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 1)
        let blockedPinchInstall = TimelineRetainedPageUpdatePolicy
            .permitsInstall(
                pinchInputIsActive: true,
                currentResidentViewportCount: 10,
                candidateResidentViewportCount: 10
            )
        XCTAssertFalse(blockedPinchInstall)
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "waveform-host-a",
                installationPermitted: blockedPinchInstall,
                configurationAccepted: true,
                retainedPageGeneration: 2,
                retainedFrameRange: 100...499,
                ledger: ledger,
                now: 100.205
            )
        XCTAssertTrue(
            ledger.snapshot.placedStale,
            "a policy-blocked host cannot acknowledge the candidate"
        )
        XCTAssertEqual(ledger.snapshot.refillDirection, "later")
        XCTAssertEqual(
            ledger.snapshot.reason,
            "page_resolved_during_interaction"
        )

        // A sibling retained surface must never acknowledge the waveform row.
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "subtitle_frame_track",
                hostID: "subtitle-host",
                installationPermitted: true,
                configurationAccepted: true,
                retainedPageGeneration: 2,
                retainedFrameRange: 100...499,
                ledger: ledger,
                now: 100.21
            )
        XCTAssertTrue(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 1)

        // Release permits the exact pending packet to install.
        XCTAssertTrue(
            TimelineRetainedPageUpdatePolicy.permitsInstall(
                pinchInputIsActive: false,
                currentResidentViewportCount: 10,
                candidateResidentViewportCount: 10
            )
        )
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "waveform-host-a",
                installationPermitted: true,
                configurationAccepted: true,
                retainedPageGeneration: 2,
                retainedFrameRange: 100...499,
                ledger: ledger,
                now: 100.3
            )
        XCTAssertFalse(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 2)
        XCTAssertEqual(ledger.snapshot.installedRetainedFrameLower, 100)
        XCTAssertEqual(ledger.snapshot.installedRetainedFrameUpper, 499)

        // Memory pressure may contract 10 -> 4 while pinch is active. The host
        // explicitly permits and acknowledges that new packet, so successful
        // installation must not be reported as stale.
        ledger.recordRetainedPage(
            originX: 6_400,
            width: 4_000,
            residentViewportCount: 4,
            direction: .towardLaterFrames,
            retainedPageGeneration: 3,
            retainedFrameRange: 200...599,
            contentOffsetX: -7_400,
            viewportWidth: 1_000,
            contentWidth: 100_000,
            isInteractionActive: true,
            now: 100.4
        )
        XCTAssertTrue(ledger.snapshot.placedStale)
        let pressureInstall = TimelineRetainedPageUpdatePolicy.permitsInstall(
            pinchInputIsActive: true,
            currentResidentViewportCount: 10,
            candidateResidentViewportCount: 4
        )
        XCTAssertTrue(pressureInstall)
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "waveform-host-a",
                installationPermitted: pressureInstall,
                configurationAccepted: true,
                retainedPageGeneration: 3,
                retainedFrameRange: 200...599,
                ledger: ledger,
                now: 100.41
            )
        XCTAssertFalse(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 3)
        XCTAssertEqual(ledger.snapshot.installedRetainedFrameLower, 200)
        XCTAssertEqual(ledger.snapshot.installedRetainedFrameUpper, 599)

        // A delayed acknowledgement for an older packet must make the full
        // candidate/installed identity stale even if the synthetic counters
        // happened to match before it arrived.
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "waveform-host-a",
                installationPermitted: true,
                configurationAccepted: true,
                retainedPageGeneration: 2,
                retainedFrameRange: 100...499,
                ledger: ledger,
                now: 100.5
            )
        XCTAssertTrue(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 2)
        XCTAssertEqual(
            ledger.snapshot.reason,
            "retained_page_install_mismatch"
        )
    }

    /// Multiple UIKit hosts share the process ledger, but each live host keeps
    /// ownership of its own accepted immutable packet. Returning to Scene A
    /// after Scene B logs must restore A's installed truth without requiring a
    /// redundant reconfiguration, and dismantling A must revoke that truth.
    func testLiveHostsPreserveInstalledTruthAcrossSceneInterleaving() {
        let ledger = WaveformSurfaceStateLedger()

        ledger.recordRetainedPage(
            originX: 4_000,
            width: 4_000,
            residentViewportCount: 4,
            direction: .stationary,
            retainedPageGeneration: 101,
            retainedFrameRange: 0...399,
            contentOffsetX: -4_500,
            viewportWidth: 1_000,
            contentWidth: 100_000,
            isInteractionActive: false,
            now: 200
        )
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "scene-a-host",
                installationPermitted: true,
                configurationAccepted: true,
                retainedPageGeneration: 101,
                retainedFrameRange: 0...399,
                ledger: ledger,
                now: 200.01
            )
        XCTAssertFalse(ledger.snapshot.placedStale)

        ledger.recordRetainedPage(
            originX: 8_000,
            width: 4_000,
            residentViewportCount: 4,
            direction: .towardLaterFrames,
            retainedPageGeneration: 102,
            retainedFrameRange: 400...799,
            contentOffsetX: -8_500,
            viewportWidth: 1_000,
            contentWidth: 100_000,
            isInteractionActive: false,
            now: 200.1
        )
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "scene-b-host",
                installationPermitted: true,
                configurationAccepted: true,
                retainedPageGeneration: 102,
                retainedFrameRange: 400...799,
                ledger: ledger,
                now: 200.11
            )
        XCTAssertFalse(ledger.snapshot.placedStale)

        // Scene A's host still owns generation 101. Its representable has no
        // reason to reconfigure merely because Scene B emitted in between.
        ledger.recordRetainedPage(
            originX: 4_000,
            width: 4_000,
            residentViewportCount: 4,
            direction: .stationary,
            retainedPageGeneration: 101,
            retainedFrameRange: 0...399,
            contentOffsetX: -4_600,
            viewportWidth: 1_000,
            contentWidth: 100_000,
            isInteractionActive: true,
            now: 200.2
        )
        XCTAssertFalse(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 101)
        XCTAssertEqual(
            ledger.snapshot.placedGeneration,
            ledger.snapshot.rasterGeneration
        )

        // Scene B's representable update may arrive after Scene A's body has
        // already become the current joint row. That delayed ack must not hide
        // the still-live matching Scene A host.
        WaveformRetainedPageInstallationTelemetry
            .acknowledgeIfWaveformSurface(
                surfaceRole: "waveform_panel",
                hostID: "scene-b-host",
                installationPermitted: true,
                configurationAccepted: true,
                retainedPageGeneration: 102,
                retainedFrameRange: 400...799,
                ledger: ledger,
                now: 200.25
            )
        XCTAssertFalse(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 101)

        WaveformRetainedPageInstallationTelemetry.removeIfWaveformSurface(
            surfaceRole: "waveform_panel",
            hostID: "scene-b-host",
            ledger: ledger,
            now: 200.27
        )
        XCTAssertFalse(ledger.snapshot.placedStale)
        XCTAssertEqual(ledger.snapshot.installedRetainedPageGeneration, 101)

        WaveformRetainedPageInstallationTelemetry.removeIfWaveformSurface(
            surfaceRole: "waveform_panel",
            hostID: "scene-a-host",
            ledger: ledger,
            now: 200.3
        )
        XCTAssertTrue(ledger.snapshot.placedStale)
        XCTAssertFalse(ledger.snapshot.hasInstalledRetainedPage)
        XCTAssertEqual(ledger.snapshot.reason, "retained_page_host_removed")
    }

    /// `renderer=none` has to be reachable, otherwise a blank lane stays
    /// invisible to the log.
    func testRendererTransitionsAreRecordedIncludingTheBlankState() {
        let ledger = WaveformSurfaceStateLedger()
        ledger.recordRenderer(.metal, reason: "gpu_scene_ready", projectFrame: 10, now: 1)
        XCTAssertEqual(ledger.snapshot.renderer, .metal)

        ledger.recordRenderer(
            .fallbackCanvas,
            reason: "interaction_gate",
            projectFrame: 11,
            now: 2
        )
        XCTAssertEqual(ledger.snapshot.renderer, .fallbackCanvas)
        XCTAssertEqual(ledger.snapshot.projectFrame, 11)

        ledger.recordRenderer(
            .metal,
            reason: "stranded_exit:"
                + TimelineWaveformGPUSceneRenderExitReason
                .drawableUnavailable.logName,
            projectFrame: 12,
            now: 3
        )
        XCTAssertEqual(
            ledger.snapshot.reason,
            "stranded_exit:drawable_unavailable"
        )

        ledger.recordRenderer(.none, reason: "gpu_scene_not_ready", now: 4)
        XCTAssertEqual(ledger.snapshot.renderer, .none)
        XCTAssertEqual(ledger.snapshot.renderer.rawValue, "none")
        XCTAssertEqual(WaveformSurfaceRenderer.fallbackCanvas.rawValue, "fallback")

        // Four distinct states, four rows: change-gated, not per-call.
        XCTAssertEqual(ledger.loggedRecordCount, 4)
    }

    /// A per-session cap keeps the log uploadable even if both gates regress.
    func testSurfaceStateRecordsAreCappedPerSession() {
        let ledger = WaveformSurfaceStateLedger()
        for index in 0..<(WaveformSurfaceStatePolicy.sessionRecordCap + 50) {
            ledger.recordRetainedPage(
                originX: CGFloat(index) * 10,
                width: 4_000,
                residentViewportCount: 4,
                direction: .stationary,
                contentOffsetX: -CGFloat(index) * 10,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isInteractionActive: false,
                now: TimeInterval(index)
            )
        }
        XCTAssertEqual(
            ledger.loggedRecordCount,
            WaveformSurfaceStatePolicy.sessionRecordCap
        )
    }

    /// The record must answer all three owner questions in one row.
    func testSurfaceStateFieldsCarryTheOwnerQuestions() {
        var snapshot = WaveformSurfaceStateSnapshot()
        snapshot.renderer = .fallbackCanvas
        snapshot.reason = "interaction_gate"
        snapshot.windowOriginX = 5_400
        snapshot.windowWidth = 4_000
        snapshot.residentViewportCount = 8
        snapshot.refillDirection = "earlier"
        snapshot.retainedPageGeneration = 8
        snapshot.retainedFrameLower = 100
        snapshot.retainedFrameUpper = 500
        snapshot.rasterGeneration = 7
        snapshot.placedGeneration = 6
        snapshot.hasInstalledRetainedPage = true
        snapshot.installedRetainedPageGeneration = 7
        snapshot.installedRetainedFrameLower = 0
        snapshot.installedRetainedFrameUpper = 399
        snapshot.uncoveredViewportRatio = 0.25
        snapshot.isInteractionActive = true
        snapshot.projectFrame = 36_905

        let fields = WaveformSurfaceStatePolicy.fields(snapshot)
        XCTAssertEqual(fields["renderer"], .string("fallback"))
        XCTAssertEqual(fields["reason"], .string("interaction_gate"))
        XCTAssertEqual(fields["window_origin_x"], .double(5_400))
        XCTAssertEqual(fields["window_width"], .double(4_000))
        XCTAssertEqual(fields["resident_viewport_count"], .double(8))
        XCTAssertEqual(fields["refill_direction"], .string("earlier"))
        XCTAssertEqual(fields["raster_generation"], .int(7))
        XCTAssertEqual(fields["placed_generation"], .int(6))
        XCTAssertEqual(fields["placed_stale"], .bool(true))
        XCTAssertEqual(fields["installed_retained_page_valid"], .bool(true))
        XCTAssertEqual(
            fields["installed_retained_page_generation"],
            .int(7)
        )
        XCTAssertEqual(fields["installed_retained_frame_lower"], .int(0))
        XCTAssertEqual(fields["installed_retained_frame_upper"], .int(399))
        XCTAssertEqual(fields["uncovered_viewport_ratio"], .double(0.25))
        XCTAssertEqual(fields["interaction_active"], .bool(true))
        XCTAssertEqual(fields["project_frame"], .int(36_905))
        XCTAssertEqual(
            WaveformSurfaceStatePolicy.eventName,
            "waveform_surface_state"
        )
    }

    /// Both owners must actually write into the joint record, otherwise the row
    /// can never contain a renderer and a page from the same instant.
    func testBothWaveformSurfaceOwnersFeedTheJointRecord() throws {
        let sceneSource = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        for reason in [
            #"reason: "interaction_gate""#,
            #"reason: "latest_drawable_presented""#,
            #"reason: "stranded_exit:\(exitReason.logName)""#,
            #"reason: "pinch""#,
            #"reason: ready ? "gpu_scene_ready" : "gpu_scene_not_ready""#
        ] {
            XCTAssertTrue(
                sceneSource.contains(reason),
                "missing renderer transition: \(reason)"
            )
        }

        let panelSource = try sourceText(
            "Taption/UI/Release/WaveformPanelView.swift"
        )
        XCTAssertTrue(
            panelSource.contains(
                "WaveformSurfaceStateLedger.shared.recordRetainedPage("
            )
        )
        XCTAssertTrue(
            panelSource.contains(
                "direction: retainedPageResolution.refillDirection,"
            ),
            "the record must carry the direction the page was placed with"
        )
        let hostSource = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        guard let makeStart = hostSource.range(
            of: "func makeUIViewController("
        ) else {
            return XCTFail("missing retained host make function")
        }
        guard let updateStart = hostSource.range(
            of: "func updateUIViewController("
        ) else {
            return XCTFail("missing retained host update function")
        }
        guard let dismantleStart = hostSource.range(
            of: "static func dismantleUIViewController("
        ) else {
            return XCTFail("missing retained host dismantle function")
        }
        guard let hostedRootStart = hostSource.range(
            of: "private func hostedRoot("
        ) else {
            return XCTFail("missing retained host root factory")
        }
        let makeBody = String(
            hostSource[makeStart.lowerBound..<updateStart.lowerBound]
        )
        let updateBody = String(
            hostSource[updateStart.lowerBound..<dismantleStart.lowerBound]
        )
        let dismantleBody = String(
            hostSource[dismantleStart.lowerBound..<hostedRootStart.lowerBound]
        )
        let initialAckPattern = #"WaveformRetainedPageInstallationTelemetry\s*\.acknowledgeIfWaveformSurface\(\s*surfaceRole: surfaceRole,\s*hostID: controller\.retainedInstallationTelemetryHostID,\s*installationPermitted: true,\s*configurationAccepted: configurationResult\.accepted,\s*retainedPageGeneration: resolution\.generation,\s*retainedFrameRange: resolution\.frameRange\s*\)"#
        let updateAckPattern = #"WaveformRetainedPageInstallationTelemetry\s*\.acknowledgeIfWaveformSurface\(\s*surfaceRole: surfaceRole,\s*hostID: controller\.retainedInstallationTelemetryHostID,\s*installationPermitted: permitsRetainedPageInstall,\s*configurationAccepted: configurationResult\.accepted,\s*retainedPageGeneration: resolution\.generation,\s*retainedFrameRange: resolution\.frameRange\s*\)"#
        let removePattern = #"WaveformRetainedPageInstallationTelemetry\.removeIfWaveformSurface\(\s*surfaceRole: controller\.surfaceRole,\s*hostID: controller\.retainedInstallationTelemetryHostID\s*\)"#
        func matchCount(_ pattern: String, in source: String) throws -> Int {
            try NSRegularExpression(pattern: pattern).numberOfMatches(
                in: source,
                range: NSRange(source.startIndex..., in: source)
            )
        }
        guard let pinchBranchStart = updateBody.range(
            of: "if requiresPinchCommitMaterialization {"
        ),
        let ordinaryBranchStart = updateBody.range(
            of: "\n        CATransaction.commit()\n"
                + "        WaveformRetainedPageInstallationTelemetry",
            range: pinchBranchStart.upperBound..<updateBody.endIndex
        ),
        let ordinaryBranchEnd = updateBody.range(
            of: "// IMPORTANT!! Never overwrite a physical drag's live",
            range: ordinaryBranchStart.upperBound..<updateBody.endIndex
        ) else {
            return XCTFail("missing retained host update acknowledgement branches")
        }
        let pinchBranch = String(
            updateBody[
                pinchBranchStart.lowerBound..<ordinaryBranchStart.lowerBound
            ]
        )
        let ordinaryBranch = String(
            updateBody[
                ordinaryBranchStart.lowerBound..<ordinaryBranchEnd.lowerBound
            ]
        )
        func assertCommitPrecedesAck(
            in source: String,
            branchName: String,
            file: StaticString = #filePath,
            line: UInt = #line
        ) throws {
            guard let commit = source.range(of: "CATransaction.commit()"),
                  let acknowledgement = source.range(
                    of: "WaveformRetainedPageInstallationTelemetry"
                  ) else {
                return XCTFail(
                    "missing \(branchName) commit or acknowledgement",
                    file: file,
                    line: line
                )
            }
            XCTAssertLessThan(
                source.distance(
                    from: source.startIndex,
                    to: commit.lowerBound
                ),
                source.distance(
                    from: source.startIndex,
                    to: acknowledgement.lowerBound
                ),
                "\(branchName) must acknowledge only after transaction commit",
                file: file,
                line: line
            )
        }
        XCTAssertEqual(
            try matchCount(initialAckPattern, in: makeBody),
            1,
            "initial host configuration must acknowledge its exact packet"
        )
        XCTAssertEqual(
            try matchCount(updateAckPattern, in: pinchBranch),
            1,
            "pinch-commit must acknowledge its exact packet once"
        )
        XCTAssertEqual(
            try matchCount(updateAckPattern, in: ordinaryBranch),
            1,
            "ordinary update must acknowledge its exact packet once"
        )
        try assertCommitPrecedesAck(in: pinchBranch, branchName: "pinch commit")
        try assertCommitPrecedesAck(in: ordinaryBranch, branchName: "ordinary update")
        XCTAssertEqual(
            try matchCount(removePattern, in: dismantleBody),
            1,
            "dismantle must remove the exact waveform host lifetime"
        )

        guard let installGuard = updateBody.range(
            of: "guard permitsRetainedPageInstall else"
        ),
        let rootReplacement = updateBody.range(
            of: "controller.updateRootView("
        ) else {
            return XCTFail(
                "missing blocked-install guard or retained root replacement"
            )
        }
        XCTAssertLessThan(
            updateBody.distance(
                from: updateBody.startIndex,
                to: installGuard.lowerBound
            ),
            updateBody.distance(
                from: updateBody.startIndex,
                to: rootReplacement.lowerBound
            ),
            "blocked pinch must return before replacing the retained host root"
        )
    }

    // MARK: - waveform_presented_frame reconstructible telemetry

    func testPresentedFrameSpansReconstructTheCanonicalAndPlacedGeometry() {
        let visible = WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
            contentOffsetX: -9_000,
            contentWidth: 20_000,
            viewportWidth: 1_000,
            totalFrames: 1_000
        )
        let presented = WaveformPresentedFrameTelemetryPolicy
            .presentedFrameSpan(
                pageContentWidth: 10_000,
                pageOriginX: 4_000,
                pageWidth: 2_000,
                totalFrames: 1_000,
                viewportWidth: 1_000,
                resolvedScaleX: 2,
                effectiveContentTranslationX: -1_000
            )

        XCTAssertEqual(visible, WaveformPresentedFrameSpan(start: 450, end: 500))
        XCTAssertEqual(presented, visible)
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                contentOffsetX: 688,
                contentWidth: 15_673.5,
                viewportWidth: 1_376,
                totalFrames: 893
            ),
            WaveformPresentedFrameSpan(start: 0, end: 40),
            "fixed-center padding before frame zero is not project content"
        )
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy.visibleFrameSpan(
                contentOffsetX: 688 - 15_673.5,
                contentWidth: 15_673.5,
                viewportWidth: 1_376,
                totalFrames: 893
            ),
            WaveformPresentedFrameSpan(start: 853, end: 893),
            "fixed-center padding after the final frame is not project content"
        )
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy.pointsPerFrame(
                contentWidth: 10_000,
                totalFrames: 1_000
            ),
            10,
            accuracy: 0.000_1
        )
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy
                .pageViewportCoverageRatio(
                    pageWidth: 2_000,
                    viewportWidth: 1_000,
                    resolvedScaleX: 2,
                    effectiveContentTranslationX: -1_000,
                    liveContentOffsetX: -9_000,
                    liveContentWidth: 20_000
                ),
            1,
            accuracy: 0.000_1
        )
        // Frame zero is centered, so only the right half of the physical
        // viewport belongs to the timeline. Covering that entire interval is
        // 100%, not a false 50% blank.
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy
                .pageViewportCoverageRatio(
                    pageWidth: 2_000,
                    viewportWidth: 1_000,
                    resolvedScaleX: 1,
                    effectiveContentTranslationX: 500,
                    liveContentOffsetX: 500,
                    liveContentWidth: 10_000
                ),
            1,
            accuracy: 0.000_1
        )
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy
                .pageViewportCoverageRatio(
                    pageWidth: 250,
                    viewportWidth: 1_000,
                    resolvedScaleX: 1,
                    effectiveContentTranslationX: 500,
                    liveContentOffsetX: 500,
                    liveContentWidth: 10_000
                ),
            0.5,
            accuracy: 0.000_1
        )
    }

    func testMetalTelemetryComparesCanonicalAndActuallyPresentedOffsets() {
        let ledger = WaveformPresentedFrameTelemetryLedger()
        ledger.recordPixelSurface(
            .metalScene,
            reason: "diagnostic_metal",
            now: 1
        )
        ledger.recordMetalPresented(
            WaveformMetalPresentationTrace(
                projectFrame: 450,
                presentationGeneration: 7,
                totalFrames: 1_000,
                logicalContentOffsetX: -9_000,
                contentOffsetX: -9_050,
                contentWidth: 20_000,
                viewportWidth: 1_000
            ),
            presentationPhase: "test",
            visibleAtSubmission: true,
            now: 2
        )

        XCTAssertEqual(
            ledger.snapshot?.visibleFrameSpan,
            WaveformPresentedFrameSpan(start: 450, end: 500)
        )
        XCTAssertEqual(
            ledger.snapshot?.presentedFrameSpan,
            WaveformPresentedFrameSpan(start: 452, end: 503)
        )
        XCTAssertEqual(
            ledger.snapshot?.metalPresentationCorrectionX,
            -50
        )
    }

    func testPresentedFrameTelemetryEmitsOnStateChangeAndAtFiveHertz() {
        var gesture = WaveformPresentedFrameSnapshot()
        gesture.pixelSurface = .metalScene
        gesture.surfaceReason = "pinch"
        gesture.isGestureActive = true
        gesture.isPinchActive = true
        gesture.metalDrawPlanLevelIndex = 2
        gesture.metalDrawPlanDecimation = 8
        let identity = WaveformPresentedFrameTelemetryPolicy
            .stateIdentity(gesture)

        XCTAssertFalse(
            WaveformPresentedFrameTelemetryPolicy.shouldEmit(
                previousIdentity: identity,
                candidate: gesture,
                now: 10.199,
                lastEmittedAt: 10
            )
        )
        XCTAssertTrue(
            WaveformPresentedFrameTelemetryPolicy.shouldEmit(
                previousIdentity: identity,
                candidate: gesture,
                now: 10.201,
                lastEmittedAt: 10
            )
        )
        XCTAssertFalse(
            WaveformPresentedFrameTelemetryPolicy.shouldEmit(
                previousIdentity: identity,
                candidate: gesture,
                now: 10.201,
                lastEmittedAt: 10,
                allowsCadence: false
            ),
            "only the surface that actually owns the pixels drives cadence"
        )
        var changedLOD = gesture
        changedLOD.metalDrawPlanLevelIndex = 3
        XCTAssertTrue(
            WaveformPresentedFrameTelemetryPolicy.shouldEmit(
                previousIdentity: identity,
                candidate: changedLOD,
                now: 10.001,
                lastEmittedAt: 10
            ),
            "a discrete surface/geometry state change must not wait for cadence"
        )
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy.interactionSampleInterval,
            0.2
        )
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy.gestureRecordCap,
            240
        )
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy.sessionRecordCap,
            2_400
        )
    }

    func testRetainedFrameTelemetrySkipsDiagnosticAssemblyInsideInputTransaction() {
        XCTAssertFalse(
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: true,
                isInteractionActive: true
            )
        )
        XCTAssertFalse(
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: false,
                isInteractionActive: false
            )
        )
        XCTAssertTrue(
            WaveformPresentedFrameDiagnosticPolicy.shouldAssemble(
                allowsDiagnosticEmission: true,
                isInteractionActive: false
            )
        )
        let ledger = WaveformPresentedFrameTelemetryLedger()
        ledger.recordPixelSurface(
            .retainedSwiftUIPage,
            reason: "retained_page_shipping_owner",
            now: 1
        )
        let trace = WaveformRetainedHostPresentationTrace(
            projectFrame: 450,
            presentationGeneration: 9,
            totalFrames: 1_000,
            viewportWidth: 1_000,
            pageContentWidth: 10_000,
            pageOriginX: 4_000,
            pageWidth: 2_000,
            pageRasterGeneration: 8,
            liveContentWidth: 10_000,
            liveContentOffsetX: -4_500,
            effectiveContentTranslationX: -500
        )

        ledger.recordRetainedHostPresentation(
            trace,
            presentationHeld: false,
            pinchActive: false,
            allowsDiagnosticEmission: false,
            now: 2
        )
        XCTAssertEqual(ledger.loggedRecordCount, 0)

        ledger.recordRetainedHostPresentation(
            trace,
            presentationHeld: false,
            pinchActive: false,
            now: 3
        )
        XCTAssertEqual(ledger.loggedRecordCount, 1)
        XCTAssertEqual(ledger.snapshot?.projectFrame, 450)
    }

    func testPresentedFrameTelemetryResetsItsBoundedBudgetPerGesture() {
        let ledger = WaveformPresentedFrameTelemetryLedger()
        ledger.recordPixelSurface(.metalScene, reason: "gpu_scene_ready", now: 0)
        ledger.recordGestureState(active: true, pinchActive: false, now: 0)
        for index in 0..<(WaveformPresentedFrameTelemetryPolicy.gestureRecordCap + 20) {
            ledger.recordMetalPresented(
                WaveformMetalPresentationTrace(
                    projectFrame: index,
                    presentationGeneration: UInt64(index + 1),
                    totalFrames: 1_000,
                    contentOffsetX: 0,
                    contentWidth: 1_000,
                    viewportWidth: 100
                ),
                presentationPhase: "test",
                visibleAtSubmission: true,
                now: Double(index + 1)
            )
        }
        XCTAssertEqual(
            ledger.loggedRecordCount,
            WaveformPresentedFrameTelemetryPolicy.gestureRecordCap
        )
        XCTAssertEqual(
            ledger.snapshot?.projectFrame,
            WaveformPresentedFrameTelemetryPolicy.gestureRecordCap - 1
        )

        ledger.recordGestureState(active: false, pinchActive: false, now: 500)
        ledger.recordGestureState(active: true, pinchActive: false, now: 501)
        ledger.recordMetalPresented(
            WaveformMetalPresentationTrace(
                projectFrame: 999,
                presentationGeneration: 999,
                totalFrames: 1_000,
                contentOffsetX: 0,
                contentWidth: 1_000,
                viewportWidth: 100
            ),
            presentationPhase: "next_gesture",
            visibleAtSubmission: true,
            now: 502
        )

        XCTAssertEqual(ledger.snapshot?.projectFrame, 999)
        XCTAssertGreaterThan(
            ledger.loggedRecordCount,
            WaveformPresentedFrameTelemetryPolicy.gestureRecordCap
        )
    }

    func testPresentedFrameTelemetryMakesARefillOwnerMismatchExplicit() {
        let ledger = WaveformPresentedFrameTelemetryLedger()
        ledger.recordContentPage(
            WaveformContentPagePresentationTrace(
                ownerRole: "waveform_panel_content",
                ownerID: "content-tracker",
                refillDirection: "earlier",
                contentWidth: 10_000,
                originX: 4_000,
                width: 2_000,
                rasterGeneration: 7,
                totalFrames: 1_000
            ),
            presentationHeld: false,
            pinchActive: false,
            now: 1
        )
        ledger.recordRetainedHostPresentation(
            WaveformRetainedHostPresentationTrace(
                ownerRole: "waveform_panel",
                ownerID: "retained-host",
                trackerOwnerRole: "timeline_retained_content_host",
                trackerOwnerID: "host-tracker",
                refillDirection: "later",
                projectFrame: 450,
                presentationGeneration: 9,
                totalFrames: 1_000,
                viewportWidth: 1_000,
                pageContentWidth: 10_000,
                pageOriginX: 4_200,
                pageWidth: 1_800,
                pageRasterGeneration: 8,
                liveContentWidth: 20_000,
                liveContentOffsetX: -9_000,
                liveGeometryGeneration: 3,
                resolvedScaleX: 2,
                resolvedTranslationX: 0,
                effectiveContentTranslationX: -1_000,
                route: "live_calayer",
                usesStaleTransform: true
            ),
            presentationHeld: true,
            pinchActive: true,
            now: 2
        )

        let snapshot = try? XCTUnwrap(ledger.snapshot)
        XCTAssertEqual(snapshot?.contentTrackerOwnerID, "content-tracker")
        XCTAssertEqual(snapshot?.hostTrackerOwnerID, "host-tracker")
        XCTAssertEqual(snapshot?.contentRefillDirection, "earlier")
        XCTAssertEqual(snapshot?.hostRefillDirection, "later")
        XCTAssertEqual(snapshot?.trackerComparisonAvailable, true)
        XCTAssertEqual(snapshot?.trackerDirectionMatches, false)
        XCTAssertEqual(snapshot?.trackerOriginDeltaX, -200)
        XCTAssertEqual(snapshot?.trackerWidthDeltaX, 200)
        XCTAssertEqual(snapshot?.liveGeometryGeneration, 3)
    }

    func testPresentedFrameTelemetryComparesThePlacedPageWhileARefillIsPending() {
        let ledger = WaveformPresentedFrameTelemetryLedger()
        let placed = WaveformContentPagePresentationTrace(
            ownerRole: "waveform_panel_content",
            ownerID: "shared-tracker",
            refillDirection: "later",
            contentWidth: 10_000,
            originX: 4_000,
            width: 2_000,
            rasterGeneration: 7,
            totalFrames: 1_000
        )
        ledger.recordContentPage(
            placed,
            presentationHeld: false,
            pinchActive: false,
            now: 1
        )
        ledger.recordRetainedHostPresentation(
            WaveformRetainedHostPresentationTrace(
                ownerRole: "waveform_panel",
                ownerID: "retained-host",
                trackerOwnerID: "shared-tracker",
                refillDirection: "later",
                projectFrame: 450,
                totalFrames: 1_000,
                viewportWidth: 1_000,
                pageContentWidth: 10_000,
                pageOriginX: 4_000,
                pageWidth: 2_000,
                pageRasterGeneration: 7,
                liveContentWidth: 10_000,
                liveContentOffsetX: -4_500,
                effectiveContentTranslationX: -500
            ),
            presentationHeld: false,
            pinchActive: false,
            now: 2
        )
        ledger.recordContentPage(
            WaveformContentPagePresentationTrace(
                ownerRole: "waveform_panel_content",
                ownerID: "shared-tracker",
                refillDirection: "earlier",
                contentWidth: 10_000,
                originX: 4_100,
                width: 1_800,
                rasterGeneration: 8,
                totalFrames: 1_000
            ),
            presentationHeld: true,
            pinchActive: false,
            now: 3
        )

        XCTAssertEqual(ledger.snapshot?.contentPageOriginX, 4_000)
        XCTAssertEqual(ledger.snapshot?.contentPageWidth, 2_000)
        XCTAssertEqual(ledger.snapshot?.contentLiveOriginX, 4_100)
        XCTAssertEqual(ledger.snapshot?.contentLiveWidth, 1_800)
        XCTAssertEqual(ledger.snapshot?.contentRefillDirection, "later")
        XCTAssertEqual(ledger.snapshot?.contentLiveRefillDirection, "earlier")
        XCTAssertEqual(ledger.snapshot?.trackerDirectionMatches, true)
        XCTAssertEqual(ledger.snapshot?.trackerOriginDeltaX, 0)
        XCTAssertEqual(ledger.snapshot?.trackerWidthDeltaX, 0)
    }

    func testPresentedFrameFieldsContainEveryReconstructionInput() {
        var snapshot = WaveformPresentedFrameSnapshot()
        snapshot.pixelSurface = .retainedSwiftUIPage
        snapshot.ownerRole = "waveform_panel"
        snapshot.ownerID = "retained-host"
        snapshot.trackerOwnerRole = "timeline_retained_content_host"
        snapshot.trackerOwnerID = "host-tracker"
        snapshot.pageContentWidth = 10_000
        snapshot.pagePointsPerFrame = 10
        snapshot.pageOriginX = 4_000
        snapshot.pageWidth = 2_000
        snapshot.pageRasterGeneration = 7
        snapshot.liveContentWidth = 20_000
        snapshot.livePointsPerFrame = 20
        snapshot.liveOriginX = 9_000
        snapshot.liveContentOffsetX = -9_000
        snapshot.liveGeometryGeneration = 3
        snapshot.resolvedScaleX = 2
        snapshot.resolvedTranslationX = 0
        snapshot.effectiveContentTranslationX = -1_000
        snapshot.visibleFrameSpan = .init(start: 450, end: 500)
        snapshot.presentedFrameSpan = .init(start: 450, end: 500)
        snapshot.rasterFrameSpan = .init(start: 400, end: 600)
        snapshot.contentTrackerOwnerID = "content-tracker"
        snapshot.hostTrackerOwnerID = "host-tracker"
        snapshot.metalDrawPlanLevelIndex = 2
        snapshot.metalDrawPlanDecimation = 8

        let fields = WaveformPresentedFrameTelemetryPolicy.fields(snapshot)
        for key in [
            "pixel_surface",
            "page_content_width",
            "page_points_per_frame",
            "page_origin_x",
            "page_width",
            "page_raster_generation",
            "live_content_width",
            "live_points_per_frame",
            "live_origin_x",
            "live_content_offset_x",
            "live_geometry_generation",
            "resolved_scale_x",
            "resolved_translation_x",
            "effective_content_translation_x",
            "anchor_point",
            "visible_frame_start",
            "visible_frame_end",
            "presented_frame_start",
            "presented_frame_end",
            "raster_frame_start",
            "raster_frame_end",
            "content_tracker_owner_id",
            "content_live_refill_direction",
            "host_tracker_owner_id",
            "tracker_origin_delta_x",
            "metal_draw_plan_level_index",
            "metal_draw_plan_decimation"
        ] {
            XCTAssertNotNil(fields[key], "missing reconstruction field: \(key)")
        }
        XCTAssertEqual(fields["pixel_surface"], .string("retained_swiftui_page"))
        XCTAssertEqual(fields["page_content_width"], .double(10_000))
        XCTAssertEqual(fields["live_content_width"], .double(20_000))
        XCTAssertEqual(fields["visible_frame_start"], .int(450))
        XCTAssertEqual(fields["presented_frame_end"], .int(500))
        XCTAssertEqual(
            WaveformPresentedFrameTelemetryPolicy.eventName,
            "waveform_presented_frame"
        )

        let unavailable = WaveformPresentedFrameTelemetryPolicy.fields(
            WaveformPresentedFrameSnapshot()
        )
        XCTAssertEqual(unavailable["page_content_width"], .double(-1))
    }

    func testPresentedFrameTelemetryIsFedAtEveryActualPixelOwner() throws {
        let panelSource = try sourceText(
            "Taption/UI/Release/WaveformPanelView.swift"
        )
        XCTAssertTrue(
            panelSource.contains(
                "WaveformPresentedFrameTelemetryLedger.shared.recordContentPage("
            )
        )
        XCTAssertTrue(
            panelSource.contains(
                "ownerID: retainedPageResolution.refillTrackerOwnerID"
            )
        )

        let canvasSource = try sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )
        XCTAssertTrue(
            canvasSource.contains(
                "@State private var retainedPageRefillDirectionTracker"
            )
        )
        XCTAssertTrue(
            canvasSource.contains(
                "let layout = baseLayout.withRetainedPageResolution("
            )
        )

        let hostSource = try sourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        XCTAssertTrue(hostSource.contains(".recordRetainedHostPresentation("))
        XCTAssertTrue(hostSource.contains(#""timeline_retained_content_host""#))
        XCTAssertTrue(hostSource.contains("effectiveContentTranslationX"))

        let sceneSource = try sourceText(
            "Taption/UI/Release/TimelineWaveformGPUScene.swift"
        )
        XCTAssertTrue(sceneSource.contains("drawable.addPresentedHandler"))
        XCTAssertTrue(sceneSource.contains(#"presentationPhase: "drawable_presented_ack""#))
        XCTAssertTrue(sceneSource.contains(#"presentationPhase: "simulator_command_completed""#))
        XCTAssertTrue(sceneSource.contains("WaveformPresentedPixelSurface.resolve("))
    }

    // MARK: - Build-36: hand-off must not read as a blank

    /// Build-36 evidence (session `A028F4BB-…`): every one of the 23
    /// `timeline_gpu_waveform_surface_swap` rows is `legacy_to_gpu`, a mode only
    /// a host that never presented can reach — so the Metal waveform host was
    /// REMOUNTED 23 times, and each remount published `renderer=none` for
    /// 0.5-1.5 s while the retained Canvas was resident underneath the whole
    /// time.
    ///
    /// Losing Metal is a hand-off to the Canvas. `.none` is reserved for the
    /// state where neither owner can paint.
    func testLosingTheMetalSurfaceHandsOffToTheCanvasInsteadOfReportingBlank() throws {
        let source = try sourceText("Taption/UI/Release/TimelineWaveformGPUScene.swift")
        XCTAssertTrue(
            source.contains(
                """
                        let canPresentRetainedCanvas =
                            !(configuration?.cache.isEmpty ?? true)
                """
            ),
            "readiness loss must consult whether a retained Canvas can present"
        )
        XCTAssertTrue(
            source.contains("? .metal")
                && source.contains(": (canPresentRetainedCanvas ? .fallbackCanvas : .none)"),
            "not-ready with resident peaks must report the fallback owner"
        )
        // The Canvas really is unconditionally resident while peaks exist, which
        // is what makes the hand-off truthful rather than optimistic.
        XCTAssertTrue(
            TimelineWaveformGPUScenePlan.shouldKeepLegacyWaveformResident(
                isGPUSceneEnabled: true,
                isGPUSceneReady: false,
                cacheIsEmpty: false
            )
        )
        XCTAssertTrue(
            TimelineWaveformGPUScenePlan.shouldKeepLegacyWaveformResident(
                isGPUSceneEnabled: true,
                isGPUSceneReady: true,
                cacheIsEmpty: false
            )
        )
    }

    /// SwiftUI mounts the replacement representable BEFORE dismantling the
    /// outgoing one, so a dismantle that always published "not ready" demoted a
    /// lane that already had a live successor.
    func testOnlyTheLastWaveformHostLeavingPublishesTheReadinessLoss() throws {
        let source = try sourceText("Taption/UI/Release/TimelineWaveformGPUScene.swift")
        XCTAssertTrue(
            source.contains("TimelineWaveformGPUSceneUIView.noteHostMounted()"),
            "every mounted host must be counted"
        )
        XCTAssertTrue(
            source.contains(
                """
                        if TimelineWaveformGPUSceneUIView.noteHostDismantled() {
                            view.notifyReadiness(false)
                        }
                """
            ),
            "the readiness loss must be gated on the last host leaving"
        )
        XCTAssertTrue(
            source.contains("\"timeline_gpu_waveform_host_lifecycle\""),
            "waveform host remounts must be countable in a device log"
        )
    }

    private func sourceText(_ path: String) throws -> String {
        try EditorSourceContractReader.read(path)
    }
}
