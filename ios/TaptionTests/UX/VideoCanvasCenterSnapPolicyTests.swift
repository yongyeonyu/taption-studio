import CoreGraphics
import Testing
@testable import Taption

struct VideoCanvasCenterSnapPolicyTests {
    @Test func HorizontalDragSnapsToCentreWithinTheWindow() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 5, y: 40),
            axis: .horizontal,
            snapWidth: 8
        )

        #expect(result.position.x == 0)
        #expect(result.position.y == 40) // the locked-out axis is untouched
        #expect(result.snappedHorizontal)
        #expect(!result.snappedVertical)
        #expect(result.snappedAny)
    }

    @Test func HorizontalDragOutsideTheWindowDoesNotSnap() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 20, y: 0),
            axis: .horizontal,
            snapWidth: 8
        )

        #expect(result.position.x == 20)
        #expect(!result.snappedHorizontal)
        #expect(!result.snappedAny)
    }

    @Test func VerticalDragSnapsToCentreWithinTheWindow() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 30, y: -6),
            axis: .vertical,
            snapWidth: 8
        )

        #expect(result.position.y == 0)
        #expect(result.position.x == 30)
        #expect(result.snappedVertical)
        #expect(!result.snappedHorizontal)
    }

    @Test func SnapWindowIsInclusiveAtTheBoundary() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: -8, y: 0),
            axis: .horizontal,
            snapWidth: 8
        )

        #expect(result.snappedHorizontal)
        #expect(result.position.x == 0)
    }

    @Test func NoAxisNeverSnaps() {
        let result = VideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 2, y: 2),
            axis: .none,
            snapWidth: 8
        )

        #expect(result.position == CGPoint(x: 2, y: 2))
        #expect(!result.snappedAny)
    }
}
