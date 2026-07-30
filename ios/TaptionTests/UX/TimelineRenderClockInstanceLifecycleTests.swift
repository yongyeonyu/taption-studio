import Combine
import SwiftUI
import XCTest
@testable import Taption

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

    func testStoreHeldClockKeepsCallerDrivenParkingBehavior() {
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

        XCTAssertFalse(clock.isDisplayLinkActive)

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
