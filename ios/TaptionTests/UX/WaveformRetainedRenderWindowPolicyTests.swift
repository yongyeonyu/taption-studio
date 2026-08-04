import CoreGraphics
import XCTest
@testable import Taption

final class WaveformRetainedRenderWindowPolicyTests: XCTestCase {
    func testLowZoomRendersWholeContentOnce() throws {
        let window = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: -40,
                viewportWidth: 200,
                contentWidth: 500,
                duration: 100
            )
        )

        XCTAssertEqual(window.startX, 0)
        XCTAssertEqual(window.width, 500)
        XCTAssertEqual(window.timeRange.lowerBound, 0)
        XCTAssertEqual(window.timeRange.upperBound, 100)
    }

    func testPageAlignedWindowKeepsOneViewportMarginAroundVisiblePage() throws {
        let window = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: -250,
                viewportWidth: 100,
                contentWidth: 1_000,
                duration: 100
            )
        )

        XCTAssertEqual(window.startX, 100)
        XCTAssertEqual(window.width, 300)
        XCTAssertEqual(window.timeRange.lowerBound, 10, accuracy: 0.000_001)
        XCTAssertEqual(window.timeRange.upperBound, 40, accuracy: 0.000_001)
    }

    func testWindowClampsAtContentEnd() throws {
        let window = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: -950,
                viewportWidth: 100,
                contentWidth: 1_000,
                duration: 100
            )
        )

        XCTAssertEqual(window.startX, 700)
        XCTAssertEqual(window.width, 300)
        XCTAssertEqual(window.timeRange.lowerBound, 70, accuracy: 0.000_001)
        XCTAssertEqual(window.timeRange.upperBound, 100, accuracy: 0.000_001)
    }

    func testWindowIsStableWhileScrollingInsideOnePage() throws {
        let base = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: -5_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                duration: 600
            )
        )
        // Any offset inside the same page must reuse the identical window so
        // playback scrolling never re-renders the waveform mid-page.
        for offset in stride(from: -5_000.0, to: -5_999.0, by: -111.0) {
            let window = WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: CGFloat(offset),
                viewportWidth: 1_000,
                contentWidth: 100_000,
                duration: 600
            )
            XCTAssertEqual(window, base, "offset \(offset) must stay on the same page window")
        }
        let next = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: -6_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                duration: 600
            )
        )
        XCTAssertNotEqual(next, base)
        XCTAssertEqual(next.startX, base.startX + 1_000)
    }

    // MARK: - frameWindow (ruler)

    func testFrameWindowMatchesPixelWindowProportions() throws {
        let (startX, width, frameRange) = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.frameWindow(
                contentOffsetX: -250,
                viewportWidth: 100,
                contentWidth: 1_000,
                totalFrames: 3_000
            )
        )
        XCTAssertEqual(startX, 100)
        XCTAssertEqual(width, 300)
        // 1000 content px <-> 3000 frames, so the [100, 400) px window maps
        // to frames [300, 1200].
        XCTAssertEqual(frameRange.lowerBound, 300)
        XCTAssertEqual(frameRange.upperBound, 1_200)
    }

    func testFrameWindowIsStableWhileScrollingInsideOnePage() throws {
        let base = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.frameWindow(
                contentOffsetX: -5_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                totalFrames: 18_000
            )
        )
        for offset in stride(from: -5_000.0, to: -5_999.0, by: -111.0) {
            let window = try XCTUnwrap(
                WaveformRetainedRenderWindowPolicy.frameWindow(
                    contentOffsetX: CGFloat(offset),
                    viewportWidth: 1_000,
                    contentWidth: 100_000,
                    totalFrames: 18_000
                )
            )
            XCTAssertEqual(window.startX, base.startX, "offset \(offset) must stay on the same page window")
            XCTAssertEqual(window.frameRange, base.frameRange, "offset \(offset) must stay on the same page window")
        }
    }

    func testFrameWindowClampsToValidFrameRange() throws {
        let head = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.frameWindow(
                contentOffsetX: 0,
                viewportWidth: 1_000,
                contentWidth: 10_000,
                totalFrames: 3_000
            )
        )
        XCTAssertGreaterThanOrEqual(head.frameRange.lowerBound, 0)

        let tail = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.frameWindow(
                contentOffsetX: -9_000,
                viewportWidth: 1_000,
                contentWidth: 10_000,
                totalFrames: 3_000
            )
        )
        XCTAssertLessThanOrEqual(tail.frameRange.upperBound, 3_000)
        XCTAssertLessThan(tail.frameRange.lowerBound, tail.frameRange.upperBound)
    }

    func testFrameWindowDegenerateInputsReturnNil() {
        XCTAssertNil(
            WaveformRetainedRenderWindowPolicy.frameWindow(
                contentOffsetX: 0,
                viewportWidth: 0,
                contentWidth: 1_000,
                totalFrames: 3_000
            )
        )
        XCTAssertNil(
            WaveformRetainedRenderWindowPolicy.frameWindow(
                contentOffsetX: .nan,
                viewportWidth: 100,
                contentWidth: 1_000,
                totalFrames: 3_000
            )
        )
    }

    func testDegenerateInputsFallBackToLegacyRendering() {
        XCTAssertNil(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: 0,
                viewportWidth: 0,
                contentWidth: 1_000,
                duration: 100
            )
        )
        XCTAssertNil(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: .nan,
                viewportWidth: 100,
                contentWidth: 1_000,
                duration: 100
            )
        )
        XCTAssertNil(
            WaveformRetainedRenderWindowPolicy.window(
                contentOffsetX: 0,
                viewportWidth: 100,
                contentWidth: 1_000,
                duration: 0
            )
        )
    }

    /// Capacity is resolved from the live tier/byte budget, so every geometry
    /// assertion below pins it to the four-viewport baseline explicitly.
    private static let baselineViewportCount =
        AdaptiveRetainedPageCapacityPolicy.minimumResidentViewportCount

    func testResidentCacheKeepsOneFullViewportDragOnSameGPUPage() throws {
        let cache = WaveformRetainedRenderWindowCache()
        let initial = try XCTUnwrap(
            cache.resolve(
                contentOffsetX: -5_900,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isEnabled: true,
                residentViewportCount: Self.baselineViewportCount
            )
        )

        XCTAssertEqual(initial.startX, 4_400)
        XCTAssertEqual(initial.width, 4_000)
        for visibleLeft in stride(from: 5_900.0, through: 6_900.0, by: 100.0) {
            let reused = cache.resolve(
                contentOffsetX: -CGFloat(visibleLeft),
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isEnabled: true,
                residentViewportCount: Self.baselineViewportCount
            )
            XCTAssertEqual(
                reused,
                initial,
                "one full viewport must stay on the touch-down GPU page"
            )
        }
    }

    func testResidentCacheRecentersOnlyAfterSafetyStripIsConsumed() throws {
        let cache = WaveformRetainedRenderWindowCache()
        let initial = try XCTUnwrap(
            cache.resolve(
                contentOffsetX: -5_900,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isEnabled: true,
                residentViewportCount: Self.baselineViewportCount
            )
        )
        let insideSafety = try XCTUnwrap(
            cache.resolve(
                contentOffsetX: -7_100,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isEnabled: true,
                residentViewportCount: Self.baselineViewportCount
            )
        )
        let recentered = try XCTUnwrap(
            cache.resolve(
                contentOffsetX: -7_200,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isEnabled: true,
                residentViewportCount: Self.baselineViewportCount
            )
        )

        XCTAssertEqual(insideSafety, initial)
        XCTAssertNotEqual(recentered, initial)
        XCTAssertEqual(recentered.startX, 5_700)
        XCTAssertEqual(recentered.width, 4_000)
    }

    /// Adaptive capacity widens the resident page and keeps it centered: ten
    /// viewports means 4.5 viewports of pad on each side of the visible one.
    func testResidentPageWidensSymmetricallyWithAdaptiveCapacity() throws {
        let window = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.centeredResidentPixelWindow(
                contentOffsetX: -20_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                residentViewportCount:
                    AdaptiveRetainedPageCapacityPolicy
                        .maximumResidentViewportCount
            )
        )

        XCTAssertEqual(window.width, 10_000)
        XCTAssertEqual(window.startX, 15_500)
        XCTAssertEqual(window.startX + window.width, 25_500)
    }

    /// Directional residency: the pad grows in the movement direction while the
    /// side being left behind keeps a full viewport of safety.
    func testResidentPagePadIsAsymmetricInTheMovementDirection() throws {
        let forward = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.centeredResidentPixelWindow(
                contentOffsetX: -20_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                residentViewportCount:
                    AdaptiveRetainedPageCapacityPolicy
                        .maximumResidentViewportCount,
                direction: .towardLaterFrames
            )
        )
        let backward = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.centeredResidentPixelWindow(
                contentOffsetX: -20_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                residentViewportCount:
                    AdaptiveRetainedPageCapacityPolicy
                        .maximumResidentViewportCount,
                direction: .towardEarlierFrames
            )
        )

        // Forward: one trailing viewport of safety, eight leading.
        XCTAssertEqual(forward.startX, 19_000)
        XCTAssertEqual(forward.startX + forward.width, 29_000)
        // Backward: mirrored.
        XCTAssertEqual(backward.startX, 12_000)
        XCTAssertEqual(backward.startX + backward.width, 22_000)
        // Both keep the visible viewport [20_000, 21_000] resident.
        XCTAssertLessThanOrEqual(forward.startX, 20_000)
        XCTAssertGreaterThanOrEqual(forward.startX + forward.width, 21_000)
        XCTAssertLessThanOrEqual(backward.startX, 20_000)
        XCTAssertGreaterThanOrEqual(backward.startX + backward.width, 21_000)
    }

    /// Pressure contraction: a smaller capacity must replace the oversized page
    /// on the very next resolve, not wait for the reuse gate to expire.
    func testContractedCapacityReplacesTheResidentPageImmediately() throws {
        let cache = WaveformRetainedRenderWindowCache()
        let wide = try XCTUnwrap(
            cache.resolve(
                contentOffsetX: -20_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isEnabled: true,
                residentViewportCount:
                    AdaptiveRetainedPageCapacityPolicy
                        .maximumResidentViewportCount
            )
        )
        XCTAssertEqual(wide.width, 10_000)

        let contracted = try XCTUnwrap(
            cache.resolve(
                contentOffsetX: -20_000,
                viewportWidth: 1_000,
                contentWidth: 100_000,
                isEnabled: true,
                residentViewportCount: Self.baselineViewportCount
            )
        )
        XCTAssertEqual(contracted.width, 4_000)
        XCTAssertLessThanOrEqual(contracted.startX, 20_000)
        XCTAssertGreaterThanOrEqual(
            contracted.startX + contracted.width,
            21_000
        )
    }

    func testResidentPixelWindowMapsIdenticallyIntoTimeAndFrameDomains() throws {
        let pixels = WaveformRetainedPixelWindow(startX: 2_000, width: 4_000)
        let timeWindow = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.window(
                pixelWindow: pixels,
                contentWidth: 10_000,
                duration: 100
            )
        )
        let frameWindow = try XCTUnwrap(
            WaveformRetainedRenderWindowPolicy.frameWindow(
                pixelWindow: pixels,
                contentWidth: 10_000,
                totalFrames: 3_000
            )
        )

        XCTAssertEqual(timeWindow.startX, frameWindow.startX)
        XCTAssertEqual(timeWindow.width, frameWindow.width)
        XCTAssertEqual(timeWindow.timeRange.lowerBound, 20, accuracy: 0.000_001)
        XCTAssertEqual(timeWindow.timeRange.upperBound, 60, accuracy: 0.000_001)
        XCTAssertEqual(frameWindow.frameRange, 600...1_800)
    }
}
