import Foundation
import Testing
@testable import TaptionCoreEngine

@Suite("NLE clip transition details")
struct NLEClipTransitionDetailsTests {
    @Test func missingDetailsPreserveLegacyOddFrameSplit() {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 9
        )

        let resolution = NLEClipTransitionDetailsResolver.resolve(
            nil,
            for: transition
        )

        #expect(resolution.usesLegacyCenteredFallback)
        #expect(resolution.isExecutable)
        #expect(resolution.details.framesBeforeEditPoint == 4)
        #expect(resolution.details.framesAfterEditPoint == 5)
    }

    @Test func exactAsymmetricPlacementMustMatchTransitionDuration() throws {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 9
        )
        let valid = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 7
        )
        let invalid = valid.replacing(framesAfterEditPoint: 6)

        #expect(valid.isExecutable(for: transition))
        #expect(!invalid.isExecutable(for: transition))
    }

    @Test func unknownVersionAndParametersRoundTripWithoutExecution() throws {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 12
        )
        let parameter = try #require(
            NLETransitionEffectParameter(key: "future.amount", value: "0.75")
        )
        let details = NLEClipTransitionDetails(
            schemaVersion: 99,
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 6,
            framesAfterEditPoint: 6,
            parameters: [parameter]
        )

        let data = try JSONEncoder().encode(details)
        let decoded = try JSONDecoder().decode(
            NLEClipTransitionDetails.self,
            from: data
        )

        #expect(decoded == details)
        #expect(decoded.parameterValue(for: "future.amount") == "0.75")
        #expect(!decoded.isExecutable(for: transition))
    }

    @Test func duplicateParameterKeysFailClosed() throws {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 10
        )
        let first = try #require(
            NLETransitionEffectParameter(key: "direction", value: "left")
        )
        let second = try #require(
            NLETransitionEffectParameter(key: "direction", value: "right")
        )
        let details = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 5,
            framesAfterEditPoint: 5,
            parameters: [first, second]
        )

        #expect(!details.isExecutable(for: transition))
        #expect(details.parameterValue(for: "direction") == nil)
    }

    @Test func rawIndexRejectsDuplicateExtraAndMismatchedPairs() throws {
        let first = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 10
        )
        let second = NLEClipTransition(
            leftClipID: "b",
            rightClipID: "c",
            durationFrames: 8
        )
        let firstDetails = NLEClipTransitionDetails(
            pair: first.pair,
            kind: first.kind,
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 8
        )

        #expect(
            NLEClipTransitionDetailsResolver.validatedIndex(
                [firstDetails],
                matching: [first, second]
            )?[first.pair] == firstDetails
        )
        #expect(
            NLEClipTransitionDetailsResolver.validatedIndex(
                [firstDetails, firstDetails],
                matching: [first, second]
            ) == nil
        )

        let extra = NLEClipTransitionDetails(
            pair: NLEClipTransitionPair(leftClipID: "x", rightClipID: "y"),
            kind: first.kind,
            framesBeforeEditPoint: 5,
            framesAfterEditPoint: 5
        )
        #expect(
            NLEClipTransitionDetailsResolver.validatedIndex(
                [extra],
                matching: [first, second]
            ) == nil
        )

        let mismatchedKind = NLEClipTransitionDetails(
            pair: first.pair,
            kind: try #require(
                NLEClipTransition.Kind(rawValue: "future.effect")
            ),
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 8
        )
        #expect(
            NLEClipTransitionDetailsResolver.validatedIndex(
                [mismatchedKind],
                matching: [first, second]
            ) == nil
        )
    }

    @Test func invalidRawIndexNeverFallsBackToExecutableCenteredPlacement() {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 10
        )
        let details = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 8
        )

        let executionIndex = NLEClipTransitionDetailsResolver
            .failClosedExecutionIndex(
                [details, details],
                matching: [transition]
            )
        let resolution = NLEClipTransitionDetailsResolver.resolve(
            executionIndex[transition.pair],
            for: transition
        )

        #expect(!resolution.usesLegacyCenteredFallback)
        #expect(!resolution.isExecutable)
    }

    @Test func projectionUsesExactAsymmetricPlacementAndRejectsInvalidDetails() {
        let clips = [
            clip("a", order: 0, start: 0, length: 30),
            clip("b", order: 1, start: 30, length: 30)
        ]
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 10
        )
        let details = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 8
        )

        let projection = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [transition],
            detailsByPair: [transition.pair: details]
        )
        let overlap = projection.overlaps.first

        #expect(overlap?.leftSideFrameCount == 2)
        #expect(overlap?.rightSideFrameCount == 8)
        #expect(overlap?.editPointFrame == overlap?.timelineStartFrame.advanced(by: 2))

        let rejected = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [transition],
            detailsByPair: [
                transition.pair: details.replacing(framesAfterEditPoint: 7)
            ]
        )
        #expect(rejected.overlaps.isEmpty)
        #expect(rejected.unsupportedTransitions == [transition])
    }

    private func clip(
        _ id: String,
        order: Int,
        start: Int,
        length: Int
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video",
            trackType: "video",
            trackOrder: 0,
            order: order,
            timelineStartFrame: start,
            timelineEndFrame: start + length,
            sourceStartFrame: 0,
            sourceEndFrame: length,
            sourceMediaFrameCount: length,
            sourceFPS: 30,
            sourceInstanceID: id,
            isVideo: true
        )
    }
}
