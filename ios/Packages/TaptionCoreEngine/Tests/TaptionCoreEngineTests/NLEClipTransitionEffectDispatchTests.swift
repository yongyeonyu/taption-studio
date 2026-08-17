import Testing
@testable import TaptionCoreEngine

@Suite("NLE transition effect dispatch")
struct NLEClipTransitionEffectDispatchTests {
    @Test func dissolveDefinitionOwnsSharedPresentationAndMediaPolicy() {
        let definition = NLETransitionEffectDispatch.renderingDefinition(for: .dissolve)

        #expect(definition.videoBlend == .linearCrossDissolve)
        #expect(definition.audioCurve == .equalPower)
        #expect(definition.supportsEqualPowerAudio)
        #expect(definition.timelineMask.style == .bowtie)
        #expect(definition.timelineMask.fillsWholeSegment)
        #expect(definition.timelineMask.fillOpacity == 0.5)
        #expect(definition.timelineMask.bowtieCenterX == 0.5)
        #expect(definition.timelineMask.bowtieCenterY == 0.5)
    }

    @Test func linearVideoPlanHasExactEndpointsAndOddFrameMidpoint() {
        let effect = NLETransitionEffectDispatch.renderingDefinition(for: .dissolve)
        let first = NLETransitionEffectDispatch.framePlan(
            effect: effect,
            audioMode: .none,
            frameOffset: 0,
            durationFrames: 5
        )
        let middle = NLETransitionEffectDispatch.framePlan(
            effect: effect,
            audioMode: .none,
            frameOffset: 2,
            durationFrames: 5
        )
        let last = NLETransitionEffectDispatch.framePlan(
            effect: effect,
            audioMode: .none,
            frameOffset: 4,
            durationFrames: 5
        )

        #expect(first.leftVideoOpacity == 1)
        #expect(first.rightVideoOpacity == 0)
        #expect(middle.leftVideoOpacity == 0.5)
        #expect(middle.rightVideoOpacity == 0.5)
        #expect(last.leftVideoOpacity == 0)
        #expect(last.rightVideoOpacity == 1)
    }

    @Test func equalPowerAudioUsesTheSameFrameDomain() {
        let effect = NLETransitionEffectDispatch.renderingDefinition(for: .dissolve)
        let first = NLETransitionEffectDispatch.framePlan(
            effect: effect,
            audioMode: .equalPower,
            frameOffset: 0,
            durationFrames: 3
        )
        let last = NLETransitionEffectDispatch.framePlan(
            effect: effect,
            audioMode: .equalPower,
            frameOffset: 2,
            durationFrames: 3
        )

        #expect(abs(first.leftAudioGain - 1) < 0.000_001)
        #expect(abs(first.rightAudioGain) < 0.000_001)
        #expect(abs(last.leftAudioGain) < 0.000_001)
        #expect(abs(last.rightAudioGain - 1) < 0.000_001)
    }

    @Test func oneFrameDissolveIsDeterministicMidpoint() {
        let effect = NLETransitionEffectDispatch.renderingDefinition(for: .dissolve)
        let frame = NLETransitionEffectDispatch.framePlan(
            effect: effect,
            audioMode: .equalPower,
            frameOffset: 0,
            durationFrames: 1
        )

        #expect(frame.progress == 0.5)
        #expect(frame.leftVideoOpacity == 0.5)
        #expect(frame.rightVideoOpacity == 0.5)
        #expect(abs(frame.leftAudioGain - (2.0.squareRoot() / 2.0)) < 0.000_001)
        #expect(abs(frame.rightAudioGain - (2.0.squareRoot() / 2.0)) < 0.000_001)
    }

    @Test func unknownEffectFallsBackWithoutChangingPersistedIdentity() throws {
        let kind = try #require(NLEClipTransition.Kind(rawValue: "futureWipe"))
        let definition = NLETransitionEffectDispatch.renderingDefinition(for: kind)
        #expect(definition.kind == kind)
        #expect(definition.videoBlend == .hardCut)
        #expect(definition.timelineMask == .none)
        #expect(definition.audioCurve == .none)
    }
}
