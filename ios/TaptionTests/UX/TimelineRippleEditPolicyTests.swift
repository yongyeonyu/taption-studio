import Testing
@testable import Taption

struct TimelineRippleEditPolicyTests {
    @Test func deltaIsNegativeSpanForRealSegment() {
        let delta = TimelineRippleEditPolicy.deleteRippleDelta(
            deletedStart: 2.0,
            deletedEnd: 5.0
        )
        #expect(delta == -3.0)
    }

    @Test func degenerateSpanReturnsNil() {
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 4.0, deletedEnd: 4.0) == nil)
        #expect(TimelineRippleEditPolicy.deleteRippleDelta(deletedStart: 4.0, deletedEnd: 3.9) == nil)
    }

    @Test func rippleOnDeleteDefaultsOff() {
        // Owner scope: opt-in flag, legacy simple-delete stays default.
        #expect(TimelineRippleEditPolicy.defaultUsesRippleOnDelete == false)
    }
}
