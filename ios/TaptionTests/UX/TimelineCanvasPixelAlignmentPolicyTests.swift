import Testing
import CoreGraphics
@testable import Taption

struct TimelineCanvasPixelAlignmentPolicyTests {
    @Test func alignsRectEdgesToDisplayScalePixels() {
        let rect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
            CGRect(x: 10.18, y: 2.31, width: 42.24, height: 16.41),
            displayScale: 3
        )

        #expect(isPixelAligned(rect.minX, displayScale: 3))
        #expect(isPixelAligned(rect.minY, displayScale: 3))
        #expect(isPixelAligned(rect.maxX, displayScale: 3))
        #expect(isPixelAligned(rect.maxY, displayScale: 3))
        #expect(rect.width >= 1.0 / 3.0)
        #expect(rect.height >= 1.0 / 3.0)
    }

    @Test func alignsStrokeLeadingEdgeToPixelGrid() {
        let center = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
            17.21,
            lineWidth: 1,
            displayScale: 2
        )

        #expect(isPixelAligned(center - 0.5, displayScale: 2))
    }

    @Test func clampsNonFiniteValuesToZero() {
        #expect(TimelineCanvasPixelAlignmentPolicy.pixelAlignedValue(.nan, displayScale: 3) == 0)
        #expect(
            TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                CGRect(x: CGFloat.nan, y: 0, width: 1, height: 1),
                displayScale: 3
            ) == .zero
        )
    }

    private func isPixelAligned(_ value: CGFloat, displayScale: CGFloat) -> Bool {
        let scaled = value * displayScale
        return abs(scaled - scaled.rounded()) < 0.000_001
    }
}
