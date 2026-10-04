import Testing
import TaptionCoreEngine

struct BatchCaptionQueueProgressSummaryTests {
    typealias Summary = PackagedBatchCaptionQueueProgressSummary

    @Test func emptyQueueHasZeroProgressAndUnknownEstimate() {
        let summary = Summary()
        #expect(summary.totalCount == 0 && summary.remainingCount == 0)
        #expect(summary.overallProgress(activeFraction: 1) == 0)
        #expect(summary.estimatedRemainingSeconds(activeFraction: 0) == nil)
    }

    @Test func archivedResultsStayInTotalsButNotRunnableCounts() {
        var summary = Summary()
        summary.include(outcome: .succeeded, archived: true, duration: 10, processingSeconds: 20)
        summary.include(outcome: .failed, archived: true, duration: 10, processingSeconds: 5)
        summary.include(outcome: .failed, duration: 10, processingSeconds: 5)
        summary.include(outcome: .pending, duration: 5, processingSeconds: 0, isActive: true)
        #expect(summary.totalCount == 4 && summary.successfulCount == 1)
        #expect(summary.failedCount == 1 && summary.remainingCount == 1 && summary.terminalCount == 3)
        #expect(summary.overallProgress(activeFraction: 0.5) == 0.875)
        #expect(summary.estimatedRemainingSeconds(activeFraction: 0.5) == 5)
    }

    @Test func estimatesUseCompletedSamplesAndOnlyActivePendingProgress() {
        var summary = Summary()
        summary.include(outcome: .succeeded, duration: 10, processingSeconds: 20)
        summary.include(outcome: .pending, duration: 5, processingSeconds: 0, isActive: true)
        #expect(summary.estimatedRemainingSeconds(activeFraction: 0.25) == 7.5)
        #expect(summary.overallProgress(activeFraction: 0.25) == 0.625)
        var control = Summary()
        control.include(outcome: .succeeded, duration: 10, processingSeconds: 20)
        control.include(outcome: .failed, duration: 5, processingSeconds: 0, isActive: true)
        #expect(control.overallProgress(activeFraction: 0.25) == 1)
        #expect(control.overallProgress(activeFraction: 0.25) != summary.overallProgress(activeFraction: 0.25))
    }

    @Test func unknownPendingDurationKeepsEstimateUnknown() {
        for duration in [0.0, -1, .nan, .infinity] {
            var summary = Summary()
            summary.include(outcome: .succeeded, duration: 10, processingSeconds: 20)
            summary.include(outcome: .pending, duration: duration, processingSeconds: 0)
            #expect(summary.estimatedRemainingSeconds(activeFraction: 0.5) == nil)
        }
    }

    @Test func invalidSamplesAndOverflowCannotPublishNonfiniteEstimates() {
        var summary = Summary()
        summary.include(outcome: .succeeded, duration: 10, processingSeconds: .infinity)
        summary.include(outcome: .pending, duration: 5, processingSeconds: 0)
        #expect(summary.estimatedRemainingSeconds(activeFraction: 0) == nil)
        summary.include(outcome: .succeeded, duration: 10, processingSeconds: 20)
        #expect(summary.estimatedRemainingSeconds(activeFraction: 0) == 10)
        for _ in 0..<2 {
            summary.include(outcome: .succeeded, duration: .greatestFiniteMagnitude,
                            processingSeconds: .greatestFiniteMagnitude)
        }
        #expect(summary.estimatedRemainingSeconds(activeFraction: 0) == nil)
    }

    @Test func invalidFractionsAreBoundedAndTerminalItemsNeverAddPartialProgress() {
        var summary = Summary()
        summary.include(outcome: .pending, duration: 5, processingSeconds: 0, isActive: true)
        for (input, expected) in [(Double.nan, 0.0), (.infinity, 1.0), (-.infinity, 0.0), (-1, 0.0), (2, 1.0)] {
            #expect(summary.overallProgress(activeFraction: input) == expected)
        }
        var finished = Summary()
        finished.include(outcome: .succeeded, duration: 5, processingSeconds: 10, isActive: true)
        #expect(finished.overallProgress(activeFraction: .nan) == 1)
    }

    @Test func archiveTransitionPreservesProgressAndEstimate() {
        var before = Summary()
        before.include(outcome: .succeeded, duration: 10, processingSeconds: 20)
        before.include(outcome: .pending, duration: 5, processingSeconds: 0, isActive: true)
        var after = Summary()
        after.include(outcome: .pending, duration: 5, processingSeconds: 0, isActive: true)
        after.include(outcome: .succeeded, archived: true, duration: 10, processingSeconds: 20)
        #expect(before == after)
        #expect(after.estimatedRemainingSeconds(activeFraction: 0.25) == 7.5)
    }
}
