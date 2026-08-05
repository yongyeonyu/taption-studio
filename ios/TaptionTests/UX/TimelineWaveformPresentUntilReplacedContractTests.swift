import CoreGraphics
import Foundation
import XCTest
@testable import Taption

/// Present-until-replaced contract for the waveform lane's interaction
/// hand-off.
///
/// Owner build 38, device session `6563299C-B81B-414F-88FF-8386F92B0AE1`
/// ("웨이브폼이 줌인아웃을 하고 드래그를 하면 처음에 사라졌다가 다시나옴"): the
/// hand-off hides an opaque Metal layer that HAS a complete waveform frame and
/// makes the retained SwiftUI page the only visible owner. It did so without
/// asking whether that page can present the geometry being handed over, so a
/// zoom — or the page replacement the first drag after a zoom triggers — left
/// the lane with no owner at all until a drawable acknowledgement arrived
/// (measured 315 ms – 1 821 ms in that session).
final class TimelineWaveformPresentUntilReplacedContractTests: XCTestCase {
    private func snapshot(
        contentWidth: CGFloat = 41_988.9,
        windowWidth: CGFloat = 9_562,
        rasterGeneration: UInt64 = 12,
        placedGeneration: UInt64 = 12,
        uncoveredViewportRatio: Double = 0
    ) -> WaveformSurfaceStateSnapshot {
        var value = WaveformSurfaceStateSnapshot()
        value.contentWidth = contentWidth
        value.windowWidth = windowWidth
        value.windowOriginX = 10_052
        value.viewportWidth = 1_366
        value.rasterGeneration = rasterGeneration
        value.placedGeneration = placedGeneration
        value.uncoveredViewportRatio = uncoveredViewportRatio
        return value
    }

    // MARK: - The gate

    func testAResidentPageBuiltForThisZoomStillHandsOver() {
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(),
                    presentedContentWidth: 41_988.9
                ),
            "the shipping paused-drag hand-off must be unchanged"
        )
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true
            )
        )
    }

    func testAPageBuiltForTheOutgoingZoomNeverReplacesTheProvenSurface() {
        // Device row 09:41:28.219: content width 289 008.6 -> 138 289.5.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(contentWidth: 289_008.6),
                    presentedContentWidth: 138_289.5
                )
        )
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: false
            ),
            "hiding a surface that has pixels for a page that does not is the blank"
        )
    }

    func testAPageWhoseRasterCouldNotFollowItsPlacementIsNotPresentable() {
        // Device rows 09:42:17.088 and 09:42:44.219:
        // `page_replaced_during_interaction` with `placed_stale = true` while
        // the Metal layer was already hidden.
        let stale = snapshot(rasterGeneration: 13, placedGeneration: 12)
        XCTAssertTrue(stale.placedStale)
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    stale,
                    presentedContentWidth: 41_988.9
                )
        )
    }

    func testAPageThatLeavesTheViewportUncoveredIsNotPresentable() {
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(uncoveredViewportRatio: 0.02),
                    presentedContentWidth: 41_988.9
                )
        )
    }

    func testAnUnresolvedOrDegenerateePageIsNotPresentable() {
        for candidate in [
            snapshot(contentWidth: 0),
            snapshot(contentWidth: .nan),
            snapshot(windowWidth: 0),
            snapshot(windowWidth: .nan)
        ] {
            XCTAssertFalse(
                TimelineWaveformInteractionFallbackPolicy
                    .retainedPagePresentsCurrentGeometry(
                        candidate,
                        presentedContentWidth: 41_988.9
                    )
            )
        }
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(),
                    presentedContentWidth: 0
                )
        )
    }

    func testFloatNoiseBetweenTheTwoContentWidthOwnersStillHandsOver() {
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy
                .retainedPagePresentsCurrentGeometry(
                    snapshot(contentWidth: 41_988.887783942955),
                    presentedContentWidth: 41_988.9
                ),
            "the lane and the packet derive the width from the same zoom state"
        )
    }

    // MARK: - Nothing else about the hand-off moved

    func testEveryOtherHandOffConditionIsUnchanged() {
        // Pinch keeps the vector Metal path.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: true,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true
            )
        )
        // No gesture: Metal owns the lane.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: false,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true
            )
        )
        // Before the first GPU frame, or with no peaks, there is nothing to
        // hand over to.
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: false,
                cacheIsEmpty: false,
                retainedPagePresentsCurrentGeometry: true
            )
        )
        XCTAssertFalse(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: true,
                retainedPagePresentsCurrentGeometry: true
            )
        )
    }

    func testTheDefaultArgumentKeepsCallersThatCannotObserveThePage() {
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy.presentsRetainedCanvas(
                isInteractionActive: true,
                isPinchActive: false,
                isGPUSceneReady: true,
                cacheIsEmpty: false
            )
        )
    }

    func testTheRetainedCanvasStaysResidentRegardlessOfTheHandOffGate() {
        // The gate decides WHO presents, never whether the Canvas exists. A
        // hand-off refusal that also unmounted the page would replace one blank
        // with another.
        XCTAssertTrue(
            TimelineWaveformGPUScenePlan.shouldKeepLegacyWaveformResident(
                isGPUSceneEnabled: true,
                isGPUSceneReady: true,
                cacheIsEmpty: false
            )
        )
    }

    // MARK: - Kill switch

    func testPresentUntilReplacedIsOnByDefaultAndOnlyZeroDisablesIt() {
        XCTAssertTrue(
            TimelineWaveformInteractionFallbackPolicy
                .keepsProvenSurfaceUntilReplaced
                || ProcessInfo.processInfo
                    .environment["AISS_WAVEFORM_PRESENT_UNTIL_REPLACED"] != nil,
            "the gate ships enabled unless the measurement arm asked for it"
        )
    }
}
