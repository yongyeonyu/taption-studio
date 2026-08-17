import TaptionCoreEngine
import XCTest
@testable import Taption

final class NLEClipTransitionEffectCatalogTests: XCTestCase {
    func testEveryPublicKindHasExactlyOneAppDefinition() {
        let definitions = NLEClipTransitionEffectCatalog.allDefinitions

        XCTAssertEqual(definitions.map(\.kind), NLEClipTransition.Kind.allCases)
        XCTAssertEqual(Set(definitions.map(\.kind)).count, definitions.count)
    }

    func testDissolveDefinitionOwnsMediaTimelineAndFCPXMLMapping() throws {
        let definition = try XCTUnwrap(
            NLEClipTransitionEffectCatalog.definition(for: .dissolve)
        )

        XCTAssertEqual(definition.videoBlend, .linearCrossFade)
        XCTAssertEqual(definition.timelineMask, .bowtie)
        XCTAssertTrue(definition.supportsEqualPowerAudio)
        XCTAssertEqual(
            definition.fcpxmlVideoEffect?.name,
            "Cross Dissolve"
        )
        XCTAssertEqual(
            NLEClipTransitionFCPXMLCodec.kind(
                matchingVideoEffectName: "Cross Dissolve"
            ),
            .dissolve
        )
        XCTAssertEqual(
            NLEClipTransitionFCPXMLCodec.kind(
                matchingVideoEffectName: "Standard Cross Fade"
            ),
            .dissolve
        )
        XCTAssertNil(
            NLEClipTransitionFCPXMLCodec.kind(
                matchingVideoEffectName: "Page Curl"
            )
        )
        XCTAssertNil(
            NLEClipTransitionFCPXMLCodec.kind(
                matchingVideoEffectName: "Custom Cross Dissolve Ripple"
            )
        )
    }

    func testUnknownIdentityUsesHardCutFallbackWithoutFCPXMLRegistration() throws {
        let unknown = try XCTUnwrap(
            NLEClipTransition.Kind(rawValue: "futureWipe")
        )

        XCTAssertNil(NLEClipTransitionEffectCatalog.definition(for: unknown))
        let fallback = NLEClipTransitionEffectCatalog.renderingDefinition(
            for: unknown
        )
        XCTAssertEqual(fallback.videoBlend, .hardCut)
        XCTAssertEqual(fallback.timelineMask, .none)
        XCTAssertFalse(fallback.supportsEqualPowerAudio)
        XCTAssertNil(fallback.fcpxmlVideoEffect)
        XCTAssertNil(NLEClipTransitionFCPXMLCodec.videoEffect(for: unknown))

        let transition = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            kind: unknown,
            audioMode: .equalPower,
            durationFrames: 10
        )
        XCTAssertEqual(
            NLEClipTransitionEffectCatalog.effectiveAudioMode(for: transition),
            .none
        )
        XCTAssertFalse(
            NLEClipTransitionFCPXMLCodec.exportsEqualPowerAudio(for: transition)
        )
    }

    func testFCPXMLResourcePlanPreservesLegacyR4R5Assignment() {
        let transition = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            audioMode: .equalPower,
            durationFrames: 10
        )
        let overlap = NLEClipTransitionOverlap(
            transition: transition,
            timelineStartFrame: 20,
            timelineEndFrame: 30,
            editPointFrame: 25,
            leftSideFrameCount: 5,
            rightSideFrameCount: 5
        )

        let plan = NLEClipTransitionFCPXMLCodec.resourcePlan(overlaps: [overlap])

        XCTAssertEqual(plan.videoResources.map(\.id), ["r4"])
        XCTAssertEqual(plan.videoResources.map(\.kind), [.dissolve])
        XCTAssertEqual(plan.audioResourceID, "r5")
        XCTAssertTrue(
            NLEClipTransitionFCPXMLCodec.exportsEqualPowerAudio(
                for: transition
            )
        )
        XCTAssertTrue(
            NLEClipTransitionFCPXMLCodec.hasSupportedAudioCrossfade(
                named: "FFAudioTransition"
            )
        )
        XCTAssertFalse(
            NLEClipTransitionFCPXMLCodec.hasSupportedAudioCrossfade(
                named: "Echo"
            )
        )
        XCTAssertFalse(
            NLEClipTransitionFCPXMLCodec.hasSupportedAudioCrossfade(
                named: "Crossfade Distortion"
            )
        )
    }
}
