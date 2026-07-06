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
