import Foundation
import Testing
@testable import Taption

struct BoundaryHandleDragLogThrottleTests {
    @Test func firstSignatureEmits() {
        let throttle = BoundaryHandleDragLogThrottle()
        #expect(throttle.shouldEmit("120|singleEdge"))
    }

    @Test func repeatedIdenticalSignatureIsSuppressed() {
        let throttle = BoundaryHandleDragLogThrottle()
        #expect(throttle.shouldEmit("120|singleEdge"))
        #expect(!throttle.shouldEmit("120|singleEdge"))
        #expect(!throttle.shouldEmit("120|singleEdge"))
    }

    @Test func changedSignatureEmitsAgain() {
        let throttle = BoundaryHandleDragLogThrottle()
        #expect(throttle.shouldEmit("120|singleEdge"))
        #expect(throttle.shouldEmit("121|singleEdge"))
        #expect(throttle.shouldEmit("121|singleEdgeMove"))
    }

    @Test func resetAllowsTheSameSignatureToEmitAgain() {
        let throttle = BoundaryHandleDragLogThrottle()
        #expect(throttle.shouldEmit("120|singleEdge"))
        #expect(!throttle.shouldEmit("120|singleEdge"))
        throttle.reset()
        #expect(throttle.shouldEmit("120|singleEdge"))
    }
}
