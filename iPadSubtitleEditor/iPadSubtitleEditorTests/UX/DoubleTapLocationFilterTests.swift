import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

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
}
