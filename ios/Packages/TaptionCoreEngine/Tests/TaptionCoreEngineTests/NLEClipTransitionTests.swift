import Foundation
import Testing
@testable import TaptionCoreEngine

@Suite("NLE clip transitions")
struct NLEClipTransitionTests {
    @Test func projectsOverlapAndRipplesFollowingClips() {
        let clips = [clip("a", order: 0, start: 0, length: 30),
                     clip("b", order: 1, start: 30, length: 40),
                     clip("c", order: 2, start: 70, length: 20)]
        let transitions = [
            NLEClipTransition(leftClipID: "a", rightClipID: "b", durationFrames: 9),
            NLEClipTransition(leftClipID: "b", rightClipID: "c", durationFrames: 6)
        ]

        let projection = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: transitions
        )

        #expect(projection.totalFrames == 75)
        #expect(projection.clips.map(\.timelineStartFrame) == [0, 21, 55])
        #expect(projection.clips.map(\.timelineEndFrame) == [30, 61, 75])
        #expect(projection.overlaps.map(\.timelineStartFrame) == [21, 55])
        #expect(projection.overlaps.map(\.timelineEndFrame) == [30, 61])
        #expect(projection.overlaps[0].leftSideFrameCount == 4)
        #expect(projection.overlaps[0].rightSideFrameCount == 5)
        #expect(projection.overlaps[0].editPointFrame == 25)
        #expect(projection.rejectedTransitions.isEmpty)
    }

    @Test func newDurationCannotConsumeExistingNeighborTransition() {
        let clips = [clip("a", order: 0, start: 0, length: 20),
                     clip("b", order: 1, start: 20, length: 10),
                     clip("c", order: 2, start: 30, length: 20)]
        let existing = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 6
        )
        let request = NLEClipTransition(
            leftClipID: "b",
            rightClipID: "c",
            durationFrames: 8
        )

        let mutation = NLEClipTransitionPlanner.upserting(
            request,
            for: request.pair,
            in: [existing],
            clips: clips
        )

        #expect(mutation.maximumDurationFrames == 4)
        #expect(mutation.appliedTransition?.durationFrames == 4)
        #expect(mutation.wasClamped)
        #expect(mutation.transitions.first == existing)
    }

    @Test func corruptOverBudgetRecordIsRejectedWithoutChangingCanonicalClips() {
        let clips = [clip("a", order: 0, start: 0, length: 10),
                     clip("b", order: 1, start: 10, length: 10),
                     clip("c", order: 2, start: 20, length: 10)]
        let first = NLEClipTransition(leftClipID: "a", rightClipID: "b", durationFrames: 8)
        let invalid = NLEClipTransition(leftClipID: "b", rightClipID: "c", durationFrames: 8)

        let projection = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [first, invalid]
        )

        #expect(projection.acceptedTransitions == [first])
        #expect(projection.rejectedTransitions == [invalid])
        #expect(projection.clips.map(\.clip) == clips)
        #expect(projection.totalFrames == 22)
    }

    @Test func corruptRecordsCannotDistortUpsertBudgetAndAreDropped() {
        let clips = [clip("a", order: 0, start: 0, length: 20),
                     clip("b", order: 1, start: 20, length: 20),
                     clip("c", order: 2, start: 40, length: 20)]
        let nonAdjacent = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "c",
            durationFrames: 19
        )
        let negative = NLEClipTransition(
            leftClipID: "b",
            rightClipID: "c",
            durationFrames: -10
        )
        let request = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            durationFrames: 20
        )

        let mutation = NLEClipTransitionPlanner.upserting(
            request,
            for: request.pair,
            in: [nonAdjacent, negative],
            clips: clips
        )

        #expect(mutation.maximumDurationFrames == 20)
        #expect(mutation.appliedTransition == request)
        #expect(mutation.transitions == [request])
        #expect(!mutation.wasClamped)
    }

    @Test func reorderingInvalidatesSeparatedAndReversedPairs() {
        let ab = NLEClipTransition(leftClipID: "a", rightClipID: "b", durationFrames: 3)
        let bc = NLEClipTransition(leftClipID: "b", rightClipID: "c", durationFrames: 3)

        #expect(NLEClipTransitionPlanner.transitionsInvalidated(
            by: ["b", "a", "c"],
            transitions: [ab, bc]
        ) == [ab, bc])
        #expect(NLEClipTransitionPlanner.transitionsInvalidated(
            by: ["a", "b", "c"],
            transitions: [ab, bc]
        ).isEmpty)
    }

    @Test func removingAllButOneClipInvalidatesEveryTransition() {
        let ab = NLEClipTransition(leftClipID: "a", rightClipID: "b", durationFrames: 3)
        let bc = NLEClipTransition(leftClipID: "b", rightClipID: "c", durationFrames: 3)

        #expect(NLEClipTransitionPlanner.transitionsInvalidated(
            by: ["b"],
            transitions: [ab, bc]
        ) == [ab, bc])
        #expect(NLEClipTransitionPlanner.transitionsInvalidated(
            by: [],
            transitions: [ab, bc]
        ) == [ab, bc])
    }

    @Test func subtitleSplitMeetsAtMidpointWithoutOverlap() {
        let split = NLEClipTransitionPlanner.subtitleSplit(
            range: 10..<30,
            atEditPoint: 21
        )
        #expect(split?.firstRange == 10..<21)
        #expect(split?.secondRange == 21..<30)
        #expect(NLEClipTransitionPlanner.subtitleSplit(
            range: 21..<30,
            atEditPoint: 21
        ) == nil)
    }

    @Test func codableRoundTripPreservesExactFrameValue() throws {
        let transition = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            kind: .dissolve,
            audioMode: .equalPower,
            durationFrames: 17
        )
        let data = try JSONEncoder().encode(transition)
        #expect(try JSONDecoder().decode(NLEClipTransition.self, from: data) == transition)
    }

    @Test func unknownEffectAndAudioIdentitiesSurviveJSONRoundTrip() throws {
        let data = try #require(
            #"{"leftClipID":"left","rightClipID":"right","kind":"futureWipe","audioMode":"futureCurve","durationFrames":23}"#
                .data(using: .utf8)
        )

        let decoded = try JSONDecoder().decode(NLEClipTransition.self, from: data)

        #expect(decoded.kind.rawValue == "futureWipe")
        #expect(!decoded.kind.isKnown)
        #expect(decoded.audioMode.rawValue == "futureCurve")
        #expect(!decoded.audioMode.isKnown)
        #expect(NLEClipTransition.Kind.allCases == [
            .dissolve,
            .dipToColor,
            .linearWipe,
            .push,
            .slide,
            .crossZoom,
            .blurDissolve,
            .lumaFade,
            .circleIris,
            .reveal,
            .splitWipe,
            .boxIris,
            .diagonalWipe
        ])
        #expect(NLEClipTransition.Kind.allCases.map(\.rawValue).suffix(4) == [
            "reveal", "splitWipe", "boxIris", "diagonalWipe"
        ])
        #expect(NLEClipTransition.AudioMode.allCases == [.none, .equalPower])

        let encoded = try JSONEncoder().encode(decoded)
        let fields = try JSONSerialization.jsonObject(with: encoded)
            as? [String: Any]
        #expect(fields?["kind"] as? String == "futureWipe")
        #expect(fields?["audioMode"] as? String == "futureCurve")
        #expect(fields?["durationFrames"] as? Int == 23)
    }

    @Test func unknownEffectIsRetainedAsHardCutInTimelineOrder() throws {
        let clips = [clip("a", order: 0, start: 0, length: 20),
                     clip("b", order: 1, start: 20, length: 20),
                     clip("c", order: 2, start: 40, length: 20)]
        let unknownKind = try #require(
            NLEClipTransition.Kind(rawValue: "futureWipe")
        )
        let unknown = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            kind: unknownKind,
            durationFrames: 8
        )
        let dissolve = NLEClipTransition(
            leftClipID: "b",
            rightClipID: "c",
            durationFrames: 4
        )

        let projection = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [unknown, dissolve]
        )

        #expect(projection.acceptedTransitions == [dissolve])
        #expect(projection.unsupportedTransitions == [unknown])
        #expect(projection.retainedTransitions == [unknown, dissolve])
        #expect(projection.overlaps.map(\.transition) == [dissolve])
        #expect(projection.clips.map(\.timelineStartFrame) == [0, 20, 36])
        #expect(projection.totalFrames == 56)
    }

    @Test func upsertPreservesUnrelatedUnknownEffect() throws {
        let clips = [clip("a", order: 0, start: 0, length: 20),
                     clip("b", order: 1, start: 20, length: 20),
                     clip("c", order: 2, start: 40, length: 20)]
        let unknownKind = try #require(
            NLEClipTransition.Kind(rawValue: "futureWipe")
        )
        let unknown = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            kind: unknownKind,
            durationFrames: 8
        )
        let request = NLEClipTransition(
            leftClipID: "b",
            rightClipID: "c",
            durationFrames: 10
        )

        let mutation = NLEClipTransitionPlanner.upserting(
            request,
            for: request.pair,
            in: [unknown],
            clips: clips
        )

        #expect(mutation.maximumDurationFrames == 20)
        #expect(mutation.transitions == [unknown, request])
        #expect(mutation.appliedTransition == request)
    }

    @Test func duplicateStableClipIDsFailClosedWithoutTrapping() {
        let clips = [
            clip("duplicate", order: 0, start: 0, length: 10),
            clip("duplicate", order: 1, start: 10, length: 20)
        ]
        let transition = NLEClipTransition(
            leftClipID: "duplicate",
            rightClipID: "duplicate",
            durationFrames: 4
        )

        let projection = NLEClipTransitionPlanner.project(
            clips: clips,
            transitions: [transition]
        )
        let mutation = NLEClipTransitionPlanner.upserting(
            transition,
            for: transition.pair,
            in: [],
            clips: clips
        )

        #expect(projection.totalFrames == 30)
        #expect(projection.acceptedTransitions.isEmpty)
        #expect(projection.retainedTransitions.isEmpty)
        #expect(projection.rejectedTransitions == [transition])
        #expect(mutation.maximumDurationFrames == 0)
        #expect(mutation.appliedTransition == nil)
        #expect(mutation.wasClamped)
    }

    private func clip(
        _ id: String,
        order: Int,
        start: Int,
        length: Int
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video_track_0",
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
