import Combine
import SwiftUI
import XCTest
@testable import Taption

@MainActor
final class TimelineInteractionStateStoreTests: XCTestCase {
    func testPersistedWorkspaceCopiesSynchronizeWithoutPublishingModelRoot() {
        let model = ContentViewModel()
        var rootPublishCount = 0
        let cancellation = model.objectWillChange.sink {
            rootPublishCount += 1
        }

        model.timelineZoomScale = 18
        model.timelineViewportContentOffsetX = -420

        XCTAssertEqual(model.timelineInteraction.zoomState.scale, 18)
        XCTAssertEqual(model.timelineInteraction.viewportState.contentOffsetX, -420)
        XCTAssertEqual(rootPublishCount, 0)
        withExtendedLifetime(cancellation) {}
    }

    func testBindingsRoundTripThroughStore() {
        let store = TimelineInteractionStateStore()

        store.zoomStateBinding.wrappedValue.zoomToScale(4)
        XCTAssertEqual(store.zoomState.scale, store.zoomStateBinding.wrappedValue.scale)
        XCTAssertEqual(store.zoomState.scale, 4)

        var viewport = store.viewportStateBinding.wrappedValue
        viewport.releasePlaybackFollow()
        store.viewportStateBinding.wrappedValue = viewport
        XCTAssertEqual(store.viewportState, viewport)
    }

    func testModeTransitionPacketIsVisibleBeforeIncomingBranchAndCommitsOnce() {
        let store = TimelineInteractionStateStore()
        store.zoomToScale(3)

        XCTAssertNil(
            store.prepareModeTransitionPresentationIfNeeded(
                transitionGeneration: 1,
                layoutMode: .embedded,
                normalViewportWidth: 1_200,
                landscapeEditingViewportWidth: nil,
                playheadFrame: 500,
                totalFrames: 1_000
            )
        )
        let editingPacket = store.prepareModeTransitionPresentationIfNeeded(
            transitionGeneration: 2,
            layoutMode: .landscapeEditing,
            normalViewportWidth: 1_200,
            landscapeEditingViewportWidth: 700,
            playheadFrame: 500,
            totalFrames: 1_000
        )

        XCTAssertNotNil(editingPacket)
        XCTAssertEqual(
            store.zoomStateBinding.wrappedValue.contentWidth(fitting: 700),
            3_600,
            accuracy: 0.001,
            "the first editing host must use the normal lane's logical width"
        )
        XCTAssertEqual(
            store.viewportStateBinding.wrappedValue.contentOffsetX,
            -1_450,
            accuracy: 0.001
        )

        let committedEditing = store
            .commitPreparedModeTransitionPresentation(
                transitionGeneration: 2
            )
        XCTAssertNotNil(committedEditing)
        XCTAssertNil(
            store.commitPreparedModeTransitionPresentation(
                transitionGeneration: 2
            ),
            "one transition packet may be consumed only once"
        )
        XCTAssertEqual(
            store.zoomState.contentWidth(fitting: 700),
            3_600,
            accuracy: 0.001
        )

        let normalPacket = store.prepareModeTransitionPresentationIfNeeded(
            transitionGeneration: 3,
            layoutMode: .embedded,
            normalViewportWidth: 1_200,
            landscapeEditingViewportWidth: nil,
            playheadFrame: 500,
            totalFrames: 1_000
        )
        XCTAssertNotNil(normalPacket)
        XCTAssertEqual(
            store.zoomStateBinding.wrappedValue.contentWidth(fitting: 1_200),
            3_600,
            accuracy: 0.001
        )
        XCTAssertEqual(
            store.viewportStateBinding.wrappedValue.contentOffsetX,
            -1_200,
            accuracy: 0.001
        )
    }

    func testScheduleCoalescesToSingleSettledCallback() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        // Rapid gesture ticks: only the last one may settle.
        for scale in [2.0, 3.0, 4.0, 5.0] {
            store.zoomToScale(scale)
            store.scheduleZoomScalePropagation(
                scale: scale,
                publishedScale: 1.0,
                onSettled: { settledScales.append($0) }
            )
        }
        XCTAssertTrue(settledScales.isEmpty, "debounce must not settle synchronously")

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(settledScales, [5.0])
    }

    func testDebounceSuppressesStaleRepublishThatDroveTheZoomOscillation() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        // On device this published copy is fed back into the store, so a stale
        // republish re-drove the zoom to a scale the user had already left and
        // scheduled the opposite publish: a 1 <-> 216.57 flip every ~0.3s that
        // sustained itself for 146s (478 mutations, all from the model sync).
        store.zoomToScale(216.57)
        store.scheduleZoomScalePropagation(
            scale: 216.57,
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )

        // The zoom settles back before the debounce fires.
        store.zoomToScale(1.0)

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(
            settledScales,
            [],
            "must not republish the scheduled 216.57 once the zoom has settled back to the published 1.0"
        )
    }

    func testDebouncePublishesTheSettledScaleRatherThanTheScheduledOne() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        store.zoomToScale(216.57)
        store.scheduleZoomScalePropagation(
            scale: 216.57,
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )

        // Zoom moves to a third value while the debounce is in flight.
        store.zoomToScale(8.0)

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(settledScales, [8.0], "the debounce must publish what the zoom is now")
    }

    func testPublishedWorkspaceScaleCancelsPreRestoreDebounce() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        // Real project loading can install the onReceive subscription while the
        // store is still at fit scale. It schedules that old value against the
        // project scale immediately before the adjacent onChange restores 216.57.
        store.scheduleZoomScalePropagation(
            scale: 1.0,
            publishedScale: 216.57,
            onSettled: { settledScales.append($0) }
        )
        store.synchronizePublishedZoomScale(216.57)

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(store.zoomState.scale, 216.57)
        XCTAssertTrue(
            settledScales.isEmpty,
            "the pre-restore fit-scale publish must not survive the authoritative workspace sync"
        )
    }

    func testMatchingPublishedScaleCancelsRedundantDebounce() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        store.zoomToScale(6.0)
        store.scheduleZoomScalePropagation(
            scale: 6.0,
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )
        store.synchronizePublishedZoomScale(6.0)

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(store.zoomState.scale, 6.0)
        XCTAssertTrue(
            settledScales.isEmpty,
            "an already-published current scale must settle the pending write without another model callback"
        )
    }

    func testCompletedDebounceIsNotFlushedAgain() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        store.zoomToScale(5.0)
        store.scheduleZoomScalePropagation(
            scale: 5.0,
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )
        try? await Task.sleep(nanoseconds: 400_000_000)
        store.flushZoomScalePropagation(
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )

        XCTAssertEqual(settledScales, [5.0], "a completed debounce must not remain pending at editor exit")
    }

    func testScheduleSkipsWhenScaleAlreadyPublished() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        store.scheduleZoomScalePropagation(
            scale: 3.0,
            publishedScale: 3.0,
            onSettled: { settledScales.append($0) }
        )
        try? await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertTrue(settledScales.isEmpty)
    }

    func testFlushSettlesPendingScaleImmediately() {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        store.zoomToScale(6.0)
        store.scheduleZoomScalePropagation(
            scale: 6.0,
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )
        store.flushZoomScalePropagation(
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )
        XCTAssertEqual(settledScales, [6.0], "flush must settle synchronously with the current store scale")
    }

    func testFlushWithoutPendingPropagationDoesNothing() {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        store.zoomToScale(6.0)
        store.flushZoomScalePropagation(
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )
        XCTAssertTrue(settledScales.isEmpty, "no pending debounce means nothing to flush")
    }

    func testFlushCancelsPendingDebouncedCallback() async {
        let store = TimelineInteractionStateStore()
        var settledScales: [Double] = []

        store.zoomToScale(7.0)
        store.scheduleZoomScalePropagation(
            scale: 7.0,
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )
        store.flushZoomScalePropagation(
            publishedScale: 1.0,
            onSettled: { settledScales.append($0) }
        )
        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(settledScales, [7.0], "the debounced task must not fire again after flush")
    }

    func testRestoreWorkspaceAppliesZoomAndViewportTogether() {
        let store = TimelineInteractionStateStore()

        store.restoreWorkspace(zoomScale: 18, viewportContentOffsetX: -420)

        XCTAssertEqual(store.zoomState.scale, 18)
        XCTAssertEqual(store.viewportState.contentOffsetX, -420)
        XCTAssertEqual(store.viewportState.panStartContentOffsetX, -420)
        XCTAssertTrue(
            store.viewportState.holdsRestoredOffset,
            "load-time automatic recenters must yield to the restored offset"
        )
    }

    func testViewportPropagationCoalescesToLatestOffset() async {
        let store = TimelineInteractionStateStore()
        var settledOffsets: [Double] = []

        for offset in [-20.0, -80.0, -160.0] {
            var viewport = store.viewportState
            viewport.beginPan(resolvedContentOffsetX: CGFloat(offset))
            store.viewportStateBinding.wrappedValue = viewport
            store.scheduleViewportOffsetPropagation(
                offsetX: CGFloat(offset),
                publishedOffsetX: 0,
                onSettled: { settledOffsets.append($0) }
            )
        }
        XCTAssertTrue(settledOffsets.isEmpty)

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(settledOffsets, [-160])
    }

    func testViewportPropagationPublishesFireTimeOffsetNotScheduledOffset() async {
        let store = TimelineInteractionStateStore()
        var viewport = store.viewportState
        viewport.beginPan(resolvedContentOffsetX: -100)
        store.viewportStateBinding.wrappedValue = viewport
        var settledOffsets: [Double] = []

        store.scheduleViewportOffsetPropagation(
            offsetX: -100,
            publishedOffsetX: 0,
            onSettled: { settledOffsets.append($0) }
        )
        // The viewport moves again before the debounce fires. Re-publishing
        // the 200ms-old offset re-drove the store to a value already left
        // behind — the self-sustaining post-load global-canvas box flip.
        viewport = store.viewportState
        viewport.beginPan(resolvedContentOffsetX: -640)
        store.viewportStateBinding.wrappedValue = viewport

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(settledOffsets, [-640])
    }

    func testRestoreCancelsPendingViewportPropagation() async {
        let store = TimelineInteractionStateStore()
        var viewport = store.viewportState
        viewport.beginPan(resolvedContentOffsetX: -100)
        store.viewportStateBinding.wrappedValue = viewport
        var settledOffsets: [Double] = []

        store.scheduleViewportOffsetPropagation(
            offsetX: -100,
            publishedOffsetX: 0,
            onSettled: { settledOffsets.append($0) }
        )
        store.restoreViewportContentOffsetX(-900)

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(
            settledOffsets, [],
            "a queued pre-restore offset must not fire over the restored value"
        )
        XCTAssertEqual(store.viewportState.contentOffsetX, -900)
        XCTAssertTrue(store.viewportState.holdsRestoredOffset)
    }

    func testViewportFlushPersistsCurrentStoreOffsetOnce() async {
        let store = TimelineInteractionStateStore()
        var viewport = store.viewportState
        viewport.beginPan(resolvedContentOffsetX: -240)
        store.viewportStateBinding.wrappedValue = viewport
        var settledOffsets: [Double] = []

        store.scheduleViewportOffsetPropagation(
            offsetX: -240,
            publishedOffsetX: 0,
            onSettled: { settledOffsets.append($0) }
        )
        store.flushViewportOffsetPropagation(
            publishedOffsetX: 0,
            onSettled: { settledOffsets.append($0) }
        )

        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(settledOffsets, [-240])
    }
}
