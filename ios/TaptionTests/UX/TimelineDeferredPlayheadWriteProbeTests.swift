import Testing
@testable import Taption

/// PLHPRB1126: the probe flags a deferred playback refresh that lands after a
/// newer committed-frame write, and nothing else.
@MainActor
struct TimelineDeferredPlayheadWriteProbeTests {
    @Test func deferredWriteWithNoCommittedWriteInBetweenIsInOrder() {
        let probe = TimelineDeferredPlayheadWriteProbe()
        let token = probe.token
        #expect(!probe.isReordered(scheduledToken: token, deferredFrame: 120, currentLocalFrame: 96))
        #expect(probe.reorderedWriteCount == 0)
    }

    @Test func committedWriteBeforeTheDeferredWriteRunsIsReordered() {
        let probe = TimelineDeferredPlayheadWriteProbe()
        let token = probe.token
        // e.g. a seek that stops playback commits frame 900 in the same turn.
        probe.noteCommittedWrite()
        #expect(probe.isReordered(scheduledToken: token, deferredFrame: 120, currentLocalFrame: 900))
        #expect(probe.reorderedWriteCount == 1)
    }

    @Test func reorderedWriteOfTheSameFrameIsNotReported() {
        let probe = TimelineDeferredPlayheadWriteProbe()
        let token = probe.token
        probe.noteCommittedWrite()
        // Playback's own publish commits the same frame: no visible effect.
        #expect(!probe.isReordered(scheduledToken: token, deferredFrame: 120, currentLocalFrame: 120))
        #expect(probe.reorderedWriteCount == 0)
    }
}
