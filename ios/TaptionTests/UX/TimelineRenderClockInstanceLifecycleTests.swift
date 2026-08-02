import Combine
import SwiftUI
import XCTest
@testable import Taption

@MainActor
private final class SceneDisplayRefreshTestClient: SceneDisplayRefreshClient {
    private(set) var ticks: [SceneDisplayRefreshTick] = []
    var onTick: ((SceneDisplayRefreshTick) -> Void)?

    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
        ticks.append(tick)
        onTick?(tick)
    }
}

/// One render clock per view lifecycle.
///
/// 667 field evidence (`timeline_render_clock_health`): `instance_id` spanned
/// 1...4563 over a ~2h session while only 27 instances ever logged a tick and
/// 20 of those logged exactly one, arriving in bursts (4014-4020, 4457-4460,
/// 4527-4533, 4560-4563). The cause was `@State private var clock =
/// TimelineRenderClock()`: SwiftUI runs that initializer every time the view
/// STRUCT is re-created, keeps the first value and discards the rest, so every
/// parent redraw paid a full construction plus a `NotificationCenter` observer
/// registration and its matching `deinit` removal.
///
/// These tests pin the three facts that fix has to keep true:
/// 1. re-creating the view struct creates no clock at all,
/// 2. observer registration and removal stay paired,
/// 3. the store never publishes, so the retained (non-view-update) tick path
///    is unchanged.
@MainActor
final class TimelineRenderClockInstanceLifecycleTests: XCTestCase {

    // MARK: - Instance creation

    func testViewStructReconstructionCreatesNoRenderClock() {
        let before = TimelineRenderClock.instanceCreationCountForTesting

        for _ in 0 ..< 200 {
            _ = Self.makeViewportCanvas()
            _ = Self.makePlayheadOverlayView()
        }

        let after = TimelineRenderClock.instanceCreationCountForTesting
        XCTAssertEqual(
            after - before,
            0,
            """
            Re-creating the timeline view structs must not construct a \
            TimelineRenderClock. A non-zero delta means the eager `@State \
            private var clock = TimelineRenderClock()` pattern is back.
            """
        )
    }

    func testRenderClockStoreConstructsExactlyOneClockAndKeepsIt() {
        let before = TimelineRenderClock.instanceCreationCountForTesting
        let store = TimelineRenderClockStore()
        let afterInit = TimelineRenderClock.instanceCreationCountForTesting

        XCTAssertEqual(afterInit - before, 1)

        let firstRead = store.clock
        let secondRead = store.clock
        XCTAssertTrue(firstRead === secondRead)
        XCTAssertEqual(firstRead.instanceID, secondRead.instanceID)
        XCTAssertEqual(
            TimelineRenderClock.instanceCreationCountForTesting - before,
            1,
            "Reading the store must never construct another clock."
        )
    }

    /// The ownership contract stays "every canvas owns its own clock": two
    /// stores are two distinct clocks with distinct `instanceID`s, which is what
    /// lane-divergence diagnostics key off.
    func testSeparateStoresStillOwnSeparateClocks() {
        let storeA = TimelineRenderClockStore()
        let storeB = TimelineRenderClockStore()

        XCTAssertFalse(storeA.clock === storeB.clock)
        XCTAssertNotEqual(storeA.clock.instanceID, storeB.clock.instanceID)
    }

    // MARK: - Observer pairing

    func testBackgroundObserverRegistrationAndRemovalStayPaired() {
        let registrationsBefore =
            TimelineRenderClockInstrumentation.backgroundObserverRegistrationCount
        let removalsBefore =
            TimelineRenderClockInstrumentation.backgroundObserverRemovalCount

        let createdCount = 16
        for _ in 0 ..< createdCount {
            autoreleasepool {
                let clock = TimelineRenderClock()
                XCTAssertGreaterThan(clock.instanceID, 0)
            }
        }

        let registrations =
            TimelineRenderClockInstrumentation.backgroundObserverRegistrationCount
            - registrationsBefore
        let removals =
            TimelineRenderClockInstrumentation.backgroundObserverRemovalCount
            - removalsBefore

        XCTAssertEqual(registrations, UInt64(createdCount))
        XCTAssertEqual(
            removals,
            UInt64(createdCount),
            "Every constructed clock must remove its background observer."
        )
    }

    func testStoreHeldClockRemovesItsObserverExactlyOnce() {
        let registrationsBefore =
            TimelineRenderClockInstrumentation.backgroundObserverRegistrationCount
        let removalsBefore =
            TimelineRenderClockInstrumentation.backgroundObserverRemovalCount

        autoreleasepool {
            let store = TimelineRenderClockStore()
            store.clock.requestSettlingTick()
        }

        XCTAssertEqual(
            TimelineRenderClockInstrumentation.backgroundObserverRegistrationCount
                - registrationsBefore,
            1
        )
        XCTAssertEqual(
            TimelineRenderClockInstrumentation.backgroundObserverRemovalCount
                - removalsBefore,
            1
        )
    }

    // MARK: - No publishing

    /// The retained spine exists because a published value lands in a LATER
    /// SwiftUI view-update pass. The store must therefore stay silent for the
    /// whole clock API surface, otherwise `@StateObject` would invalidate the
    /// canvas on tick traffic.
    func testStoreNeverPublishesWhileTheClockIsDriven() {
        let store = TimelineRenderClockStore()
        var publishCount = 0
        let cancellable = store.objectWillChange.sink { _ in
            publishCount += 1
        }
        defer { cancellable.cancel() }

        var deliveredFrames: [Int] = []
        store.clock.setConsumer { _, frameInput in
            deliveredFrames.append(frameInput.playheadFrame)
        }
        store.clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 600,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        store.clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 1,
            fallbackFrame: 30,
            isPlaying: false
        )
        store.clock.requestSettlingTick()
        store.clock.updateViewportGeometry(
            contentOffsetX: 10,
            contentWidth: 1_200,
            viewportWidth: 400,
            isPlaying: false
        )
        store.clock.setConsumer(nil)

        XCTAssertFalse(deliveredFrames.isEmpty)
        XCTAssertEqual(
            publishCount,
            0,
            "TimelineRenderClockStore must never publish a view update."
        )
    }

    // MARK: - Tick / parking behavior unchanged

    func testStoreHeldClockKeepsPlaybackAndOneShotParkingBehavior() {
        let store = TimelineRenderClockStore()
        let clock = store.clock
        var frames: [Int] = []
        clock.setConsumer { _, frameInput in
            frames.append(frameInput.playheadFrame)
        }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 600,
                fps: 30,
                segments: [],
                clips: []
            )
        )

        XCTAssertTrue(
            clock.isDisplayLinkActive,
            "A paused model generation schedules one automatic scene tick."
        )

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 0,
            fallbackFrame: 0,
            isPlaying: true
        )
        XCTAssertTrue(
            clock.isDisplayLinkActive,
            "A playing caller still mounts the display link."
        )
        XCTAssertEqual(clock.idleState, .playing)

        let ticksBeforeStop = clock.tickCount
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 1,
            fallbackFrame: 30,
            isPlaying: false
        )
        XCTAssertFalse(
            clock.isDisplayLinkActive,
            "Only an explicit caller settle parks the link."
        )
        XCTAssertEqual(clock.idleState, .settled)
        XCTAssertEqual(
            clock.tickCount,
            ticksBeforeStop + 1,
            "The stop edge still delivers exactly one settle tick."
        )
        XCTAssertEqual(frames.last, 30)

        let ticksBeforeSettling = clock.tickCount
        clock.requestSettlingTick()
        XCTAssertEqual(clock.tickCount, ticksBeforeSettling + 1)
        XCTAssertFalse(clock.isDisplayLinkActive)

        clock.setConsumer(nil)
    }

    func testPausedDirtyGenerationCoalescesAndSettlesOnceThenParks() {
        let clock = TimelineRenderClock()
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 600,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 1,
            fallbackFrame: 30,
            isPlaying: false
        )

        let ticksBeforeDirty = clock.tickCount
        XCTAssertTrue(clock.markDirty(generation: 42))
        XCTAssertFalse(
            clock.markDirty(generation: 42),
            "the same pending generation must coalesce"
        )
        XCTAssertEqual(clock.pendingDirtyGeneration, 42)

        XCTAssertTrue(
            clock.updateViewportGeometry(
                contentOffsetX: 0,
                contentWidth: 1_200,
                viewportWidth: 400,
                isPlaying: false
            )
        )
        XCTAssertEqual(clock.tickCount, ticksBeforeDirty + 1)
        XCTAssertNil(clock.pendingDirtyGeneration)
        XCTAssertEqual(clock.lastSettledDirtyGeneration, 42)
        XCTAssertFalse(clock.isDisplayLinkActive)

        XCTAssertFalse(
            clock.markDirty(generation: 42),
            "a settled generation must not manufacture another idle tick"
        )
        _ = clock.updateViewportGeometry(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            isPlaying: false
        )
        XCTAssertEqual(clock.tickCount, ticksBeforeDirty + 1)

        XCTAssertTrue(clock.markDirty(generation: 43))
        _ = clock.updateViewportGeometry(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            isPlaying: false
        )
        XCTAssertEqual(clock.tickCount, ticksBeforeDirty + 2)
        XCTAssertEqual(clock.lastSettledDirtyGeneration, 43)
        XCTAssertFalse(clock.isDisplayLinkActive)
    }

    func testPausedDirtyGenerationAutoSettlesOnNextSharedSceneTick() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "paused-dirty-auto-settle")
        )
        let clock = TimelineRenderClock(refreshCoordinator: coordinator)
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 600,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 1,
            fallbackFrame: 30,
            isPlaying: false
        )

        let ticksBeforeDirty = clock.tickCount
        XCTAssertTrue(clock.markDirty(generation: 99))
        XCTAssertTrue(clock.isDisplayLinkActive)
        XCTAssertEqual(clock.pendingDirtyGeneration, 99)

        coordinator.displayLinkTickForTesting()

        XCTAssertEqual(clock.tickCount, ticksBeforeDirty + 1)
        XCTAssertEqual(clock.lastSettledDirtyGeneration, 99)
        XCTAssertNil(clock.pendingDirtyGeneration)
        XCTAssertFalse(clock.isDisplayLinkActive)
        XCTAssertFalse(coordinator.isDisplayLinkActive)
    }

    func testFullyStaticPausedClockDoesNotTick() {
        let clock = TimelineRenderClock()
        clock.setConsumer { _, _ in }
        let snapshot = TimelineSnapshot(
            documentVersion: 7,
            totalFrames: 600,
            fps: 30,
            segments: [],
            clips: []
        )
        clock.updateSnapshot(snapshot)
        clock.updateViewport(
            contentOffsetX: 10,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 2,
            fallbackFrame: 60,
            isPlaying: false
        )
        let settledTickCount = clock.tickCount

        for _ in 0 ..< 100 {
            clock.updateSnapshot(snapshot)
            clock.updateViewport(
                contentOffsetX: 10,
                contentWidth: 1_200,
                viewportWidth: 400,
                fallbackTime: 2,
                fallbackFrame: 60,
                isPlaying: false
            )
            _ = clock.updateViewportGeometry(
                contentOffsetX: 10,
                contentWidth: 1_200,
                viewportWidth: 400,
                isPlaying: false
            )
        }

        XCTAssertEqual(clock.tickCount, settledTickCount)
        XCTAssertFalse(clock.isDisplayLinkActive)
    }

    func testPlaybackTicksContinuouslyThenParksAfterOneSettle() {
        let clock = TimelineRenderClock()
        var now: TimeInterval = 10
        clock.setUptimeProviderForTesting { now }
        clock.setConsumer { _, _ in }
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: 600,
                fps: 30,
                segments: [],
                clips: []
            )
        )
        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 1,
            fallbackFrame: 30,
            isPlaying: true
        )
        let ticksBeforePlayback = clock.tickCount
        for _ in 0 ..< 5 {
            now += 1.0 / 120.0
            clock.displayLinkTickForTesting()
        }
        XCTAssertEqual(clock.tickCount, ticksBeforePlayback + 5)
        XCTAssertTrue(clock.isDisplayLinkActive)

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 1,
            fallbackFrame: 30,
            isPlaying: false
        )
        XCTAssertEqual(clock.tickCount, ticksBeforePlayback + 6)
        XCTAssertFalse(clock.isDisplayLinkActive)

        clock.updateViewport(
            contentOffsetX: 0,
            contentWidth: 1_200,
            viewportWidth: 400,
            fallbackTime: 1,
            fallbackFrame: 30,
            isPlaying: false
        )
        XCTAssertEqual(clock.tickCount, ticksBeforePlayback + 6)
    }

    func testTwoPlayingClocksShareOneSceneDisplayLink() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "render-clock-test")
        )
        let clockA = TimelineRenderClock(refreshCoordinator: coordinator)
        let clockB = TimelineRenderClock(refreshCoordinator: coordinator)
        for clock in [clockA, clockB] {
            clock.setConsumer { _, _ in }
            clock.updateSnapshot(
                TimelineSnapshot(
                    documentVersion: 1,
                    totalFrames: 600,
                    fps: 30,
                    segments: [],
                    clips: []
                )
            )
            clock.updateViewport(
                contentOffsetX: 0,
                contentWidth: 1_200,
                viewportWidth: 400,
                fallbackTime: 1,
                fallbackFrame: 30,
                isPlaying: true
            )
        }

        XCTAssertEqual(coordinator.activeClientCount, 2)
        XCTAssertEqual(
            coordinator.displayLinkMountCount,
            1,
            "scene clients must share one physical CADisplayLink"
        )
        XCTAssertTrue(clockA.isDisplayLinkActive)
        XCTAssertTrue(clockB.isDisplayLinkActive)

        let ticksA = clockA.tickCount
        let ticksB = clockB.tickCount
        coordinator.displayLinkTickForTesting()
        XCTAssertEqual(clockA.tickCount, ticksA + 1)
        XCTAssertEqual(clockB.tickCount, ticksB + 1)

        clockA.setConsumer(nil)
        XCTAssertFalse(clockA.isDisplayLinkActive)
        XCTAssertTrue(clockB.isDisplayLinkActive)
        XCTAssertEqual(coordinator.activeClientCount, 1)
        XCTAssertTrue(coordinator.isDisplayLinkActive)

        clockB.setConsumer(nil)
        XCTAssertFalse(clockB.isDisplayLinkActive)
        XCTAssertEqual(coordinator.activeClientCount, 0)
        XCTAssertFalse(
            coordinator.isDisplayLinkActive,
            "the last consumer removal must park the shared link"
        )
    }

    func testHeterogeneousClientsReceiveOneIdenticalSceneTickAndLastReleaseParks() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "heterogeneous-clients")
        )
        let first = SceneDisplayRefreshTestClient()
        let second = SceneDisplayRefreshTestClient()
        coordinator.acquireContinuousLease(
            reason: .timelineRenderClock,
            client: first
        )
        coordinator.acquireContinuousLease(
            reason: .timelineDragPreview,
            client: second
        )

        XCTAssertEqual(coordinator.displayLinkMountCount, 1)
        XCTAssertEqual(coordinator.activeClientCount, 2)
        coordinator.displayLinkTickForTesting(
            timestamp: 10,
            targetTimestamp: 10.125,
            duration: 0.125
        )

        let expected = SceneDisplayRefreshTick(
            timestamp: 10,
            targetTimestamp: 10.125,
            duration: 0.125
        )
        XCTAssertEqual(first.ticks, [expected])
        XCTAssertEqual(second.ticks, [expected])

        coordinator.releaseLease(first)
        XCTAssertTrue(coordinator.isDisplayLinkActive)
        coordinator.releaseLease(second)
        XCTAssertEqual(coordinator.activeClientCount, 0)
        XCTAssertFalse(coordinator.isDisplayLinkActive)
    }

    func testProductionPlaybackAndDragClientsShareOnePhysicalSceneLink() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "production-clients")
        )
        let playback = VideoPlaybackUXController(
            refreshCoordinator: coordinator
        )
        let preview = TimelineDragPreviewClock(
            refreshCoordinator: coordinator
        )
        let edgeScroll = TimelineDragEdgeAutoScrollClock(
            refreshCoordinator: coordinator
        )
        preview.configure(displayFPS: 120) { _ in }
        edgeScroll.configure { _ in }

        playback.syncPlaybackActive(true)
        preview.beginInteraction()
        edgeScroll.start()

        XCTAssertEqual(coordinator.activeClientCount, 3)
        XCTAssertEqual(coordinator.displayLinkMountCount, 1)

        edgeScroll.stop()
        preview.endInteraction()
        XCTAssertTrue(coordinator.isDisplayLinkActive)
        playback.syncPlaybackActive(false)
        XCTAssertEqual(coordinator.activeClientCount, 0)
        XCTAssertFalse(coordinator.isDisplayLinkActive)
    }

    func testClientRegistrationAndReleaseDuringCallbackAreDeferredSafely() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "callback-mutation")
        )
        let first = SceneDisplayRefreshTestClient()
        let second = SceneDisplayRefreshTestClient()
        first.onTick = { [weak first, weak second] _ in
            if let first { coordinator.releaseLease(first) }
            if let second {
                coordinator.acquireContinuousLease(
                    reason: .timelineDragEdgeAutoScroll,
                    client: second
                )
            }
        }
        coordinator.acquireContinuousLease(
            reason: .timelineRenderClock,
            client: first
        )

        coordinator.displayLinkTickForTesting(timestamp: 1, targetTimestamp: 2)
        XCTAssertEqual(first.ticks.count, 1)
        XCTAssertTrue(second.ticks.isEmpty)
        XCTAssertEqual(coordinator.activeClientCount, 1)
        XCTAssertTrue(coordinator.hasLease(for: second))

        coordinator.displayLinkTickForTesting(timestamp: 2, targetTimestamp: 3)
        XCTAssertEqual(first.ticks.count, 1)
        XCTAssertEqual(second.ticks.count, 1)
        coordinator.releaseLease(second)
        XCTAssertFalse(coordinator.isDisplayLinkActive)
    }

    func testReleasedWeakClientIsPrunedAndParksOnNextSceneTick() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "weak-client-prune")
        )
        weak var releasedClient: SceneDisplayRefreshTestClient?
        do {
            let client = SceneDisplayRefreshTestClient()
            releasedClient = client
            coordinator.acquireContinuousLease(
                reason: .timelineRenderClock,
                client: client
            )
            XCTAssertTrue(coordinator.isDisplayLinkActive)
        }
        XCTAssertNil(releasedClient)

        coordinator.displayLinkTickForTesting(timestamp: 1, targetTimestamp: 2)
        XCTAssertEqual(coordinator.activeClientCount, 0)
        XCTAssertFalse(coordinator.isDisplayLinkActive)
    }

    func testDragPreviewUsesSharedLeaseAndFlushRemainsSynchronous() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "drag-preview")
        )
        let clock = TimelineDragPreviewClock(refreshCoordinator: coordinator)
        let segmentID = UUID()
        let first = [
            segmentID: SubtitleBoundaryFrameRange(startFrame: 10, endFrame: 20)
        ]
        let terminal = [
            segmentID: SubtitleBoundaryFrameRange(startFrame: 11, endFrame: 21)
        ]
        var publications: [[UUID: SubtitleBoundaryFrameRange]] = []
        clock.configure(displayFPS: 60) { publications.append($0) }

        clock.beginInteraction()
        clock.scheduleBoundaryFrameRanges(first)
        XCTAssertTrue(coordinator.hasLease(for: clock))
        coordinator.displayLinkTickForTesting(timestamp: 1, targetTimestamp: 1.01)
        XCTAssertEqual(publications, [first])

        clock.scheduleBoundaryFrameRanges(terminal)
        coordinator.displayLinkTickForTesting(
            timestamp: 1.005,
            targetTimestamp: 1.015
        )
        XCTAssertEqual(
            publications,
            [first],
            "A lower-rate client must self-throttle on the scene's max-rate link."
        )
        clock.flushBoundaryFrameRanges()
        XCTAssertEqual(publications, [first, terminal])
        clock.endInteraction()
        XCTAssertFalse(coordinator.hasLease(for: clock))
        XCTAssertFalse(coordinator.isDisplayLinkActive)
    }

    func testProductionDisplayLinkConstructionIsSceneCoordinatorOnly() throws {
        let coordinatorSource = try Self.sourceText(
            "Taption/UX/Release/TimelineRenderClock.swift"
        )
        XCTAssertEqual(
            coordinatorSource.components(separatedBy: "CADisplayLink(").count - 1,
            1
        )
        for path in [
            "Taption/UX/Release/VideoPlaybackUXController.swift",
            "Taption/UI/Release/TimelineViewportCanvas.swift",
            "Taption/UI/Release/TimelinePanelInteractionSupport.swift",
            "Taption/UX/Release/TimelineDragEdgeAutoScrollClock.swift"
        ] {
            XCTAssertFalse(try Self.sourceText(path).contains("CADisplayLink("))
        }
        let tierBProbe = try Self.sourceText(
            "Taption/test/EditingLatencyTierBProbe.swift"
        )
        XCTAssertEqual(
            tierBProbe.components(separatedBy: "CADisplayLink(").count - 1,
            1,
            "Tier-B raw cadence measurement is the sole explicit non-production exception."
        )
    }

    func testSceneCoordinatorRegistryAndMainScreenFallbackAreStable() {
        let sceneID = SceneDisplayRefreshCoordinator.SceneID(
            rawValue: "registry-test"
        )
        let first = SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
            for: sceneID
        )
        let second = SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
            for: sceneID
        )

        XCTAssertTrue(first === second)
        let currentSceneID = SceneDisplayRefreshCoordinator.SceneID.current
        XCTAssertEqual(TimelineRenderClock().refreshSceneID, currentSceneID)
    }

    // MARK: - Source pattern

    func testTimelineSurfacesHoldTheirClockThroughTheLazyStore() throws {
        let overlaySource = try Self.sourceText(
            "Taption/UI/Release/TimelinePlayheadOverlayComponents.swift"
        )
        let canvasSource = try Self.sourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )

        XCTAssertTrue(
            overlaySource.contains(
                "@StateObject private var bridgeRenderClockStore = TimelineRenderClockStore()"
            )
        )
        XCTAssertTrue(
            canvasSource.contains(
                "@StateObject private var spineRenderClockStore = TimelineRenderClockStore()"
            )
        )
        // The eager pattern is what burned 4,563 instance IDs in one session.
        for source in [overlaySource, canvasSource] {
            XCTAssertFalse(source.contains("@State private var bridgeRenderClock = TimelineRenderClock()"))
            XCTAssertFalse(source.contains("@State private var spineRenderClock = TimelineRenderClock()"))
        }

        let storeSource = try Self.sourceText(
            "Taption/UX/Release/TimelineRenderClock.swift"
        )
        // Storage plumbing only: a published property here would reintroduce
        // the later-view-update-pass hazard the retained spine exists to avoid.
        XCTAssertTrue(storeSource.contains("final class TimelineRenderClockStore: ObservableObject"))
        XCTAssertNil(
            storeSource.range(
                of: #"(?m)^\s*@Published\b"#,
                options: .regularExpression
            ),
            "TimelineRenderClockStore must not declare a published property."
        )
        XCTAssertNil(
            storeSource.range(
                of: #"(?m)^\s*objectWillChange\.send\s*\("#,
                options: .regularExpression
            ),
            "TimelineRenderClockStore must not publish manually."
        )
    }

    // MARK: - Fixtures

    private static func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private static func makeViewportCanvas() -> some View {
        TimelineViewportCanvas(
            videoState: .empty,
            zoomState: .constant(TimelineZoomState()),
            viewportState: .constant(TimelineViewportState()),
            followsPlaybackCentered: false
        ) { _, _ in
            EmptyView()
        }
    }

    private static func makePlayheadOverlayView() -> some View {
        TimelinePlayheadOverlayView(
            playheadBridge: TimelinePlayheadBridge(
                xPosition: 0,
                topY: 0,
                bottomY: 10
            ),
            waveformWidgetFrame: .zero,
            subtitleSegmentsWidgetFrame: .zero,
            videoState: .empty,
            playTimePublisher: PassthroughSubject<
                (currentTime: TimeInterval, currentFrame: Int), Never
            >(),
            timelineTotalFrames: 600,
            timelineSubtitles: [],
            timelineSubtitlesRevision: 0,
            nleTimelineClips: [],
            nleTimelineClipIndex: TimelinePlayheadClipIndex(clips: []),
            selectedNLEClipID: nil,
            currentPlayheadVisualState: .normal,
            showsBridgeLine: false,
            trackpadSliceVisualOffsetY: 0,
            sliceEditTarget: .subtitle,
            playheadScrubLayout: TimelineViewportLayout(
                viewportWidth: 400,
                contentWidth: 1_200,
                contentOffsetX: 0,
                playheadContentX: 0,
                playheadScreenX: 200,
                isPlayheadVisible: true
            ),
            activeSubtitleText: "",
            isPlaying: false,
            onBeginSliceDrag: {},
            onSliceDragActivityChanged: { _ in },
            onBeginPlayheadScrub: {},
            onPlayheadScrubActivityChanged: { _ in },
            onScrubPlayheadFrame: { _, _ in },
            requestSubtitleSplit: { _, _ in },
            requestSilencePlayheadAdd: { _, _ in },
            requestNLEClipSplit: { _, _ in },
            requestNLEClipBoundaryDelete: { _ in },
            requestSubtitleDelete: { _ in },
            requestSilenceDelete: { _ in },
            onSliceDragOffsetChanged: { _ in },
            onRequestFrameJump: {}
        )
    }
}
