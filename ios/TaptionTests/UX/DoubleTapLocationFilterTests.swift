import CoreGraphics
import Testing
@testable import Taption

struct DoubleTapLocationFilterTests {
    @Test func acceptsDoubleTapWhenSecondTapStaysCloseEnough() {
        var filter = DoubleTapLocationFilter()
        filter.recordSingleTap(at: CGPoint(x: 100, y: 40), timestamp: 10)

        let accepted = filter.shouldAcceptDoubleTap(
            at: CGPoint(x: 112, y: 45),
            timestamp: 10.2
        )

        #expect(accepted)
        #expect(filter.lastTapTimestamp == 0)
    }

    @Test func rejectsDoubleTapWhenSecondTapMovesTooFar() {
        var filter = DoubleTapLocationFilter()
        filter.recordSingleTap(at: CGPoint(x: 100, y: 40), timestamp: 10)

        let accepted = filter.shouldAcceptDoubleTap(
            at: CGPoint(x: 132, y: 45),
            timestamp: 10.2
        )

        #expect(!accepted)
    }

    @Test func rejectsDoubleTapWhenSecondTapArrivesTooLate() {
        var filter = DoubleTapLocationFilter()
        filter.recordSingleTap(at: CGPoint(x: 100, y: 40), timestamp: 10)

        let accepted = filter.shouldAcceptDoubleTap(
            at: CGPoint(x: 102, y: 42),
            timestamp: 10.5
        )

        #expect(!accepted)
    }

    @Test func usesCentralizedGesturePolicyThresholdsByDefault() {
        var filter = DoubleTapLocationFilter()
        filter.recordSingleTap(at: CGPoint(x: 100, y: 40), timestamp: 10)

        // Distance is hypot(20, 10) = 22.36 (less than 24, but greater than the old 18)
        // Time interval is 0.34 (less than 0.35)
        let accepted = filter.shouldAcceptDoubleTap(
            at: CGPoint(x: 120, y: 50),
            timestamp: 10.34
        )

        #expect(accepted)
    }
}
