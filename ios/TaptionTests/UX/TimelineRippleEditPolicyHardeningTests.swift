import Foundation
import Testing
@testable import Taption

// Coverage hardening for TimelineRippleEditPolicy.deleteRippleDelta.
// New file — does not touch the existing TimelineRippleEditPolicyTests.
@Suite struct TimelineRippleEditPolicyHardeningTests {

    @Test func degenerateSpanExactlyAtGuardThresholdReturnsNil() {
        // Guard is `span > 0.0001`, so a span of exactly 0.0001 is rejected.
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 0, deletedEnd: 0.0001) == nil)
    }

    @Test func spanJustAboveThresholdReturnsNegativeDelta() {
        let delta = TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 0, deletedEnd: 0.001)
        #expect(delta != nil)
        #expect((delta ?? 0) < 0)
    }

    @Test func negativeTimestampsSubtractCorrectly() {
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: -5, deletedEnd: -2) == -3)
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: -2, deletedEnd: 3) == -5)
    }

    @Test func deltaEqualsNegatedSpanAndIsNonPositive() {
        let delta = TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 10, deletedEnd: 10.5)
        #expect(delta == -0.5)
        #expect((delta ?? 0) < 0)
    }

    @Test func largeSpanIsPreserved() {
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 0, deletedEnd: 3600) == -3600)
    }

    @Test func nonFiniteInputsReturnNil() {
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 0, deletedEnd: .infinity) == nil)
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: .nan, deletedEnd: 1) == nil)
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: -.infinity, deletedEnd: .infinity) == nil)
    }

    @Test func reversedSpanReturnsNil() {
        // end < start => span <= 0 => nil (nothing to close).
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 5, deletedEnd: 2) == nil)
    }
}
