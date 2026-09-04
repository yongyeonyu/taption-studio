import Foundation
import Testing
@testable import TaptionEditorTestSupport

@Suite("Taption editor test support")
struct TaptionEditorTestSupportTests {
    @Test("Preflight permits sufficient storage")
    func sufficientStorage() {
        #expect(
            TestConsolePreflight.storageDecision(
                availableBytes: TestConsolePreflight.defaultRequiredFreeBytes
            ).allowsRun
        )
    }

    @Test("Plan request overlays typed values and enables a run")
    func planRequestOverlay() {
        let data = Data(#"{"schema_version":1,"plan":"nle_playback","run_id":"run-01","environment":{"TAPTION_SAMPLE":"value"}}"#.utf8)
        let decision = BetaDeviceTestPlanRequestChannel.decide(
            requestFile: .contents(data),
            processEnvironment: ["TAPTION_SAMPLE": "old"]
        )

        #expect(decision.rejectionReason == nil)
        #expect(decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST"] == "1")
        #expect(decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] == "nle_playback")
        #expect(decision.effectiveEnvironment["TAPTION_SAMPLE"] == "value")
    }

    @Test("Plan request rejects unsupported environment keys")
    func planRequestRejectsUnsupportedKey() {
        let data = Data(#"{"schema_version":1,"environment":{"UNSCOPED":"value"}}"#.utf8)
        let decision = BetaDeviceTestPlanRequestChannel.decide(
            requestFile: .contents(data),
            processEnvironment: [:]
        )

        #expect(decision.rejectionReason == "unsupported_environment_key")
        #expect(decision.acceptedRequest == nil)
    }
}
