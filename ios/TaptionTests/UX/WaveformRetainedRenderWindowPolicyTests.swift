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
}
