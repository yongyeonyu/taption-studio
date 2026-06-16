import Testing
@testable import Taption

struct AdminGestureSequencePolicyTests {
    @Test func adminActivationSequenceMatchesCurrentPasscode() {
        var sequence: [Int] = []
        var triggered = false

        for quadrant in [1, 4, 4, 3, 2, 4, 1, 2, 1] {
            let result = AdminGestureSequencePolicy.nextSequence(
                currentSequence: sequence,
                quadrant: quadrant
            )
            sequence = result.nextSequence
            triggered = result.isTriggered
        }

        #expect(triggered)
        #expect(sequence.isEmpty)
    }

    @Test func previousMistypedActivationSequenceDoesNotTrigger() {
        var sequence: [Int] = []
        var triggered = false

        for quadrant in [1, 4, 4, 3, 2, 4, 1, 2, 2] {
            let result = AdminGestureSequencePolicy.nextSequence(
                currentSequence: sequence,
                quadrant: quadrant
            )
            sequence = result.nextSequence
            triggered = result.isTriggered
        }

        #expect(!triggered)
    }
}
