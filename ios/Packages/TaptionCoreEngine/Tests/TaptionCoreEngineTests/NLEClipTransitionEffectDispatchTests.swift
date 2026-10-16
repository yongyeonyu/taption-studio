import Testing
@testable import TaptionCoreEngine

@Suite("NLE transition effect dispatch")
struct NLEClipTransitionEffectDispatchTests {
    @Test func completeBrowserRegistryHasThirteenDistinctExecutableDefinitions() {
        let descriptors = NLETransitionEffectDispatch.allEffectDescriptors

        #expect(descriptors.count == 13)
        #expect(Set(descriptors.map(\.kind)).count == 13)
        #expect(Set(descriptors.map(\.videoStrategy)).count == 13)
        #expect(descriptors.allSatisfy { $0.supportsEqualPowerAudio })
    }

    @Test func unknownParameterFailsClosedWithoutLosingWireValue() throws {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            kind: .linearWipe,
            durationFrames: 12
        )
        let unknown = try #require(
            NLETransitionEffectParameter(key: "future.mask", value: "hex")
        )
        let details = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 6,
            framesAfterEditPoint: 6,
            parameters: [unknown]
        )

        #expect(
            NLETransitionEffectDispatch.resolvedParameters(
                for: transition,
                details: details
            ) == nil
        )
        #expect(details.parameters == [unknown])
    }

    @Test func malformedKnownValuesFailClosedWithoutChangingRawDetails() throws {
        let cases: [(NLEClipTransition.Kind, String, String)] = [
            (.dissolve, "easing", "elastic"),
            (.dipToColor, "color", "2,0,0,1"),
            (.dipToColor, "midpoint", "nan"),
            (.linearWipe, "direction", "diagonal"),
            (.linearWipe, "reverse", "yes"),
            (.linearWipe, "softness", "0.75"),
            (.push, "direction", "forward"),
            (.slide, "easing", "bounce"),
            (.crossZoom, "zoomAmount", "-0.1"),
            (.crossZoom, "emphasis", "incoming"),
            (.blurDissolve, "blurStrength", "41"),
            (.lumaFade, "order", "random"),
            (.circleIris, "centerX", "1.1")
        ]

        for (kind, key, value) in cases {
            let transition = NLEClipTransition(
                leftClipID: "a",
                rightClipID: "b",
                kind: kind,
                durationFrames: 12
            )
            let parameter = try #require(
                NLETransitionEffectParameter(key: key, value: value)
            )
            let details = NLEClipTransitionDetails(
                pair: transition.pair,
                kind: kind,
                framesBeforeEditPoint: 6,
                framesAfterEditPoint: 6,
                parameters: [parameter]
            )

            #expect(
                NLETransitionEffectDispatch.resolvedParameters(
                    for: transition,
                    details: details
                ) == nil
            )
            #expect(details.parameters == [parameter])
        }
    }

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
