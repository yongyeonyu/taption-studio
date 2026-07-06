import SwiftUI
import XCTest
@testable import Taption

@MainActor
final class TimelineInteractionStateStoreTests: XCTestCase {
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
}
