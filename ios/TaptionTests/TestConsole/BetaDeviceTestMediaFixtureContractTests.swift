import Foundation
import TaptionEditorTestSupport
import Testing

#if DEBUG
struct BetaDeviceTestMediaFixtureContractTests {
    @Test func stagedMediaPolicyCoversEveryConsolePlan() {
        #expect(!BetaDeviceTestPlan.consolePlans.isEmpty)
        #expect(
            BetaDeviceTestPlan.consolePlans.filter { !$0.requiresStagedMedia }
                == [
                    .modelStorageDeleteUnusedAssertions,
                    .cutBoundaryAdjustmentAssertions
                ]
        )
    }

    @Test func intentionalSkipTerminalIsNotAFailure() {
        let skipLine = """
        {"event":"beta_device_test_completed","workflow":"av1_route","status":"skipped","reason":"needs_bundled_av1_asset"}
        """
        let skipOutcome = BetaDeviceTestRunStore.outcome(
            fromProofLogData: Data(skipLine.utf8)
        )
        #expect(skipOutcome.status == .completed)

        let failLine = """
        {"event":"beta_device_test_completed","workflow":"av1_route","status":"failed","reason":"source_not_av1"}
        """
        let failOutcome = BetaDeviceTestRunStore.outcome(
            fromProofLogData: Data(failLine.utf8)
        )
        #expect(failOutcome.status == .failed)
    }
}
#endif
