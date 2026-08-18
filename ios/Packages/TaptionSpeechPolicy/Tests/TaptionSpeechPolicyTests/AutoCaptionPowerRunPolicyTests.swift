import Testing
@testable import TaptionSpeechPolicy

struct AutoCaptionPowerRunPolicyTests {
    @Test func externalPowerKeepsPositivePrecisionWithoutConfirmation() {
        let authorization = AutoCaptionPowerRunPolicy.authorization(
            route: .externalPower,
            requestedCutPrecisionStep: 7
        )

        #expect(authorization.effectiveCutPrecisionStep == 7)
        #expect(!authorization.requiresConfirmation)
        #expect(!authorization.didClampCutPrecision)
    }

    @Test func batteryClampsOnlyPositivePrecisionToZero() {
        let positive = AutoCaptionPowerRunPolicy.authorization(
            route: .battery,
            requestedCutPrecisionStep: 7
        )
        let zero = AutoCaptionPowerRunPolicy.authorization(
            route: .battery,
            requestedCutPrecisionStep: 0
        )
        let negative = AutoCaptionPowerRunPolicy.authorization(
            route: .battery,
            requestedCutPrecisionStep: -4
        )

        #expect(positive.effectiveCutPrecisionStep == 0)
        #expect(positive.didClampCutPrecision)
        #expect(zero.effectiveCutPrecisionStep == 0)
        #expect(negative.effectiveCutPrecisionStep == -4)
    }

    @Test func unknownPowerFailsClosedLikeBattery() {
        let authorization = AutoCaptionPowerRunPolicy.authorization(
            route: .unknown,
            requestedCutPrecisionStep: 10
        )

        #expect(authorization.requiresConfirmation)
        #expect(authorization.effectiveCutPrecisionStep == 0)
    }
}
