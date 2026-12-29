import Foundation
import Testing
@testable import Taption

struct SubtitleCutGapAlignmentPolicyTests {
    private let fps = 30.0

    @Test func nestedSilencesKeepTheLongestFreePieceAndRespectProtectedRows() throws {
        let real = SubtitleSegment(index: 1, start: 2, end: 4, text: "대사")
        let wide = SubtitleSegment(index: 2, start: 0, end: 9, text: "", isGap: true)
        let early = SubtitleSegment(index: 3, start: 1, end: 5, text: "")
        let protected = SubtitleSegment(index: 4, start: 9, end: 10, text: "", isGap: true)
        let late = SubtitleSegment(index: 5, start: 9.5, end: 12, text: "", isGap: true)
        let result = SubtitleCutGapAlignmentPolicy.align(
            [late, early, real, protected, wide], fps: fps, totalFrames: 360,
            exactCutFrames: [], speechRanges: [], nearbyCutSnapThresholdFrames: 0,
            protectedSegmentIDs: [protected.id]
        )
        #expect(result.subtitles.map(\.id) == [late.id, early.id, real.id, protected.id, wide.id])
        #expect(result.reconciledSilenceCount == 3)
        let ranges = result.subtitles.map(frameRange)
        #expect(ranges == [300...360, 30...60, 60...120, 270...300, 120...270])
        #expect(result.subtitles.first(where: { $0.id == protected.id }) == protected)
    }

    @Test func nearestCutKeepsEarlierTieAndRespectsThreeSecondWindow() {
        let result = align(leftEnd: 30, rightStart: 90, exactCutFrames: [0, 29, 54, 66, 91, 150])
        #expect(result.subtitles.map(frameRange) == [0...54, 54...150])
        #expect(result.cutAlignedGapCount == 1)
    }

    @Test func shortGapUsesMidpointWhenNoCutOrVADExists() {
        let result = align(
            leftEnd: 30,
            rightStart: 54
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 42)
        #expect(frameRange(result.subtitles[1]).lowerBound == 42)
        #expect(result.closedGapCount == 1)
        #expect(result.midpointAlignedGapCount == 1)
        #expect(result.vadAlignedGapCount == 0)
        #expect(result.cutAlignedGapCount == 0)
        #expect(result.changedEdgeCount == 2)
    }

    @Test func VADBoundaryBeatsMidpointForShortGap() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            speechRanges: [WaveformSpeechRange(start: 0, end: 1.3)]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 39)
        #expect(frameRange(result.subtitles[1]).lowerBound == 39)
        #expect(result.vadAlignedGapCount == 1)
        #expect(result.midpointAlignedGapCount == 0)
    }

    @Test func ExactCutBeatsVADAndMidpointForShortGap() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            exactCutFrames: [45],
            speechRanges: [WaveformSpeechRange(start: 0, end: 1.3)]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 45)
        #expect(frameRange(result.subtitles[1]).lowerBound == 45)
        #expect(result.cutAlignedGapCount == 1)
        #expect(result.vadAlignedGapCount == 0)
        #expect(result.midpointAlignedGapCount == 0)
        #expect(result.closedGapCount == 1)
        #expect(result.changedEdgeCount == 2)
    }

    @Test func exactCutPairsBothNearbyCaptionEdges() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            exactCutFrames: [34]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 34)
        #expect(frameRange(result.subtitles[1]).lowerBound == 34)
        #expect(result.cutAlignedGapCount == 1)
        #expect(result.closedGapCount == 1)
        #expect(result.changedEdgeCount == 2)
    }

    @Test func exactCutDistanceTiePullsFollowingSubtitleLeft() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            exactCutFrames: [42]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 42)
        #expect(frameRange(result.subtitles[1]).lowerBound == 42)
        #expect(result.cutAlignedGapCount == 1)
        #expect(result.closedGapCount == 1)
        #expect(result.changedEdgeCount == 2)
    }

    @Test func ThreeSecondGapAlignsOnlyNearestEdgeAtExactCut() {
        let result = align(
            leftEnd: 30,
            rightStart: 120,
            exactCutFrames: [75],
            speechRanges: [WaveformSpeechRange(start: 0, end: 1.3)]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 75)
        #expect(frameRange(result.subtitles[1]).lowerBound == 75)
        #expect(result.didChange)
        #expect(result.closedGapCount == 1)
        #expect(result.cutAlignedGapCount == 1)
        #expect(result.changedEdgeCount == 2)
    }

    @Test func OpposingExactEdgesRemainImmutable() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            exactCutFrames: [30, 54]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 30)
        #expect(frameRange(result.subtitles[1]).lowerBound == 54)
        #expect(!result.didChange)
        #expect(result.closedGapCount == 0)
    }

    @Test func ExistingCutsSnapNearbyImportedEdgesWithoutChangingIdentityOrOrder() {
        let second = SubtitleSegment(index: 2, start: 1.8, end: 2.8, text: "Second", speaker: "B")
        let first = SubtitleSegment(index: 1, start: 0.2, end: 1.4, text: "First", speaker: "A")
        let source = [second, first]

        let result = SubtitleCutGapAlignmentPolicy.align(
            source,
            fps: fps,
            totalFrames: 120,
            exactCutFrames: [0, 45, 54],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 15
        )

        #expect(result.subtitles.map(\.id) == source.map(\.id))
        #expect(result.subtitles.map(\.text) == ["Second", "First"])
        #expect(result.subtitles.map(\.speaker) == ["B", "A"])
        #expect(frameRange(result.subtitles[1]).lowerBound == 0)
        #expect(frameRange(result.subtitles[1]).upperBound == 45)
        #expect(frameRange(result.subtitles[0]).lowerBound == 54)
        #expect(result.nearbyCutSnappedEdgeCount == 2)
    }

    @Test func nearbyCutPairsBothCaptionEdgesAtTheSameCut() {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "Left")
        let right = SubtitleSegment(index: 2, start: 2, end: 3, text: "Right")

        let result = SubtitleCutGapAlignmentPolicy.align(
            [left, right],
            fps: fps,
            totalFrames: 120,
            exactCutFrames: [50],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 30
        )
        let secondPass = SubtitleCutGapAlignmentPolicy.align(
            result.subtitles,
            fps: fps,
            totalFrames: 120,
            exactCutFrames: [50],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 30
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 50)
        #expect(frameRange(result.subtitles[1]).lowerBound == 50)
        #expect(result.changedEdgeCount == 2)
        #expect(!secondPass.didChange)
        #expect(secondPass.subtitles == result.subtitles)
    }

    @Test func cutAlignedCaptionShrinksOverlappingProgressiveSilenceRow() throws {
        let preceding = SubtitleSegment(
            index: 1,
            start: 12.96,
            end: 16.16,
            text: "-"
        )
        let silence = SubtitleSegment(
            index: 2,
            start: 16.17,
            end: 20.97,
            text: "",
            isGap: true,
            source: "WhisperKit Progressive Silence"
        )
        let caption = SubtitleSegment(
            index: 3,
            start: 20.97,
            end: 22.96,
            text: "안녕하세요. 소설가 유모씨입니다"
        )

        let result = SubtitleCutGapAlignmentPolicy.align(
            [preceding, silence, caption],
            fps: 59.94,
            totalFrames: 2_000,
            exactCutFrames: [
                FrameClockSync.frame(for: 19.85, fps: 59.94, mode: .nearest)
            ],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 180
        )

        let repairedSilence = try #require(
            result.subtitles.first(where: { $0.id == silence.id })
        )
        let repairedCaption = try #require(
            result.subtitles.first(where: { $0.id == caption.id })
        )
        let silenceRange = FrameClockSync.segmentFrameRange(for: repairedSilence, fps: 59.94)
        let captionRange = FrameClockSync.segmentFrameRange(for: repairedCaption, fps: 59.94)

        #expect(captionRange.lowerBound == FrameClockSync.frame(for: 19.85, fps: 59.94, mode: .nearest))
        #expect(silenceRange.upperBound == captionRange.lowerBound)
        #expect(result.reconciledSilenceCount == 1)
        #expect(
            SubtitleTimelineRows.overlappingSegmentIDs(
                for: result.subtitles,
                fps: 59.94
            ).isEmpty
        )
    }

    @Test func overlappingCaptionsRepairAtExactCutAndSecondPassIsIdempotent() {
        let source = [
            SubtitleSegment(index: 1, start: 0, end: 3, text: "Left"),
            SubtitleSegment(index: 2, start: 2, end: 5, text: "Right")
        ]
        let first = SubtitleCutGapAlignmentPolicy.align(
            source,
            fps: fps,
            totalFrames: 180,
            exactCutFrames: [75],
            speechRanges: [WaveformSpeechRange(start: 0, end: 2.25)],
            nearbyCutSnapThresholdFrames: 0,
            alignsNearbyCutEdges: false
        )
        let second = SubtitleCutGapAlignmentPolicy.align(
            first.subtitles,
            fps: fps,
            totalFrames: 180,
            exactCutFrames: [75],
            speechRanges: [WaveformSpeechRange(start: 0, end: 2.25)],
            nearbyCutSnapThresholdFrames: 0,
            alignsNearbyCutEdges: false
        )

        #expect(frameRange(first.subtitles[0]).upperBound == 75)
        #expect(frameRange(first.subtitles[1]).lowerBound == 75)
        #expect(first.repairedOverlapCount == 1)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: first.subtitles, fps: fps).isEmpty)
        #expect(!second.didChange)
        #expect(second.subtitles == first.subtitles)
    }

    @Test func fullyConsumedSilenceRowIsRemoved() {
        let silence = SubtitleSegment(
            index: 1,
            start: 2,
            end: 3,
            text: "",
            isGap: true,
            source: "WhisperKit Progressive Silence"
        )
        let caption = SubtitleSegment(index: 2, start: 1, end: 4, text: "Caption")

        let result = SubtitleCutGapAlignmentPolicy.align(
            [silence, caption],
            fps: fps,
            totalFrames: 150,
            exactCutFrames: [],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 0,
            alignsNearbyCutEdges: false
        )

        #expect(!result.subtitles.contains(where: { $0.id == silence.id }))
        #expect(result.reconciledSilenceCount == 1)
        #expect(result.didChange)
    }

    @Test func silenceBetweenCaptionsAtCutIsRemovedAndBothEdgesAttachToCut() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "Left")
        let silence = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let right = SubtitleSegment(index: 3, start: 2, end: 3, text: "Right")
        let result = SubtitleCutGapAlignmentPolicy.align([left, silence, right], fps: fps, totalFrames: 180, exactCutFrames: [45], speechRanges: [], nearbyCutSnapThresholdFrames: 0, alignsNearbyCutEdges: false)
        let repairedLeft = try #require(result.subtitles.first(where: { $0.id == left.id }))
        let repairedRight = try #require(result.subtitles.first(where: { $0.id == right.id }))
        #expect(!result.subtitles.contains(where: { $0.id == silence.id }))
        #expect(frameRange(repairedLeft).upperBound == 45)
        #expect(frameRange(repairedRight).lowerBound == 45)
        #expect(result.reconciledSilenceCount == 1)
        #expect(result.didChange)
    }

    @Test func silenceAtCutEndpointIsRemovedWhenNeighboringCaptionsAreNear() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "Left")
        let silence = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let right = SubtitleSegment(index: 3, start: 2, end: 3, text: "Right")
        let result = SubtitleCutGapAlignmentPolicy.align([left, silence, right], fps: fps, totalFrames: 180, exactCutFrames: [30], speechRanges: [], nearbyCutSnapThresholdFrames: 0, alignsNearbyCutEdges: false)
        let repairedLeft = try #require(result.subtitles.first(where: { $0.id == left.id }))
        let repairedRight = try #require(result.subtitles.first(where: { $0.id == right.id }))
        #expect(!result.subtitles.contains(where: { $0.id == silence.id }))
        #expect(frameRange(repairedLeft).upperBound == 30)
        #expect(frameRange(repairedRight).lowerBound == 30)
    }

    @Test func sixSecondSilenceSnapsWhenBothCaptionEdgesAreExactlyThreeSecondsAway() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "Left")
        let silence = SubtitleSegment(index: 2, start: 1, end: 7, text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let right = SubtitleSegment(index: 3, start: 7, end: 8, text: "Right")
        let result = SubtitleCutGapAlignmentPolicy.align([left, silence, right], fps: fps, totalFrames: 300, exactCutFrames: [120], speechRanges: [], nearbyCutSnapThresholdFrames: 0, alignsNearbyCutEdges: false)
        let repairedLeft = try #require(result.subtitles.first(where: { $0.id == left.id }))
        let repairedRight = try #require(result.subtitles.first(where: { $0.id == right.id }))
        #expect(!result.subtitles.contains(where: { $0.id == silence.id }))
        #expect(frameRange(repairedLeft).upperBound == 120)
        #expect(frameRange(repairedRight).lowerBound == 120)
    }

    @Test func captionBeyondThreeSecondsDoesNotConsumeBoundarySilence() throws {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "Left")
        let silence = SubtitleSegment(index: 2, start: 1, end: 5.1, text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let right = SubtitleSegment(index: 3, start: 5.1, end: 6, text: "Right")
        let result = SubtitleCutGapAlignmentPolicy.align([left, silence, right], fps: fps, totalFrames: 240, exactCutFrames: [60], speechRanges: [], nearbyCutSnapThresholdFrames: 90)
        let repairedLeft = try #require(result.subtitles.first(where: { $0.id == left.id }))
        let repairedRight = try #require(result.subtitles.first(where: { $0.id == right.id }))
        #expect(result.subtitles.contains(where: { $0.id == silence.id }))
        #expect(frameRange(repairedLeft).upperBound == 60)
        #expect(frameRange(repairedRight).lowerBound == 153)
    }

    @Test func pairedBoundarySnapIsIdempotent() {
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "Left")
        let silence = SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let right = SubtitleSegment(index: 3, start: 2, end: 3, text: "Right")
        let first = SubtitleCutGapAlignmentPolicy.align([left, silence, right], fps: fps, totalFrames: 180, exactCutFrames: [45], speechRanges: [], nearbyCutSnapThresholdFrames: 0, alignsNearbyCutEdges: false)
        let second = SubtitleCutGapAlignmentPolicy.align(first.subtitles, fps: fps, totalFrames: 180, exactCutFrames: [45], speechRanges: [], nearbyCutSnapThresholdFrames: 0, alignsNearbyCutEdges: false)
        #expect(!second.didChange)
        #expect(second.subtitles == first.subtitles)
    }

    @Test func actualIPadCutFramesRemoveBoundarySilenceAndPreserveCaptionIdentity() throws {
        let cases: [(Int, Int, Int)] = [
            (2139, 2243, 2243),
            (2679, 2721, 2695),
            (26602, 26697, 26620),
            (28540, 28743, 28584),
            (31859, 32171, 32012)
        ]
        let deviceFPS = 60_000.0 / 1_001.0

        for (index, values) in cases.enumerated() {
            let (leftEnd, rightStart, cut) = values
            let left = SubtitleSegment(
                index: index * 3 + 1,
                start: FrameClockSync.time(for: max(0, leftEnd - 120), fps: deviceFPS),
                end: FrameClockSync.time(for: leftEnd, fps: deviceFPS),
                text: "left-\(index)"
            )
            let silence = SubtitleSegment(
                index: index * 3 + 2,
                start: FrameClockSync.time(for: leftEnd, fps: deviceFPS),
                end: FrameClockSync.time(for: max(rightStart, leftEnd + 1), fps: deviceFPS),
                text: "",
                isGap: true,
                source: "WhisperKit Progressive Silence"
            )
            let right = SubtitleSegment(
                index: index * 3 + 3,
                start: FrameClockSync.time(for: rightStart, fps: deviceFPS),
                end: FrameClockSync.time(for: rightStart + 120, fps: deviceFPS),
                text: "right-\(index)"
            )
            let result = SubtitleCutGapAlignmentPolicy.align(
                [left, silence, right],
                fps: deviceFPS,
                totalFrames: rightStart + 240,
                exactCutFrames: [cut],
                speechRanges: [],
                nearbyCutSnapThresholdFrames: 0,
                alignsNearbyCutEdges: false
            )
            let repairedLeft = try #require(result.subtitles.first(where: { $0.id == left.id }))
            let repairedRight = try #require(result.subtitles.first(where: { $0.id == right.id }))
            #expect(!result.subtitles.contains(where: { $0.id == silence.id }))
            #expect(repairedLeft.text == left.text)
            #expect(repairedRight.text == right.text)
            #expect(FrameClockSync.segmentFrameRange(for: repairedLeft, fps: deviceFPS).upperBound == cut)
            #expect(FrameClockSync.segmentFrameRange(for: repairedRight, fps: deviceFPS).lowerBound == cut)
        }
    }

    @Test func shortResidualGapClosesAtCutInTheSamePass() {
        let left = SubtitleSegment(index: 1, start: 0, end: FrameClockSync.time(for: 100, fps: fps), text: "Left")
        let right = SubtitleSegment(index: 2, start: FrameClockSync.time(for: 120, fps: fps), end: FrameClockSync.time(for: 200, fps: fps), text: "Right")
        let result = SubtitleCutGapAlignmentPolicy.align(
            [left, right],
            fps: fps,
            totalFrames: 240,
            exactCutFrames: [90],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 90
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 90)
        #expect(frameRange(result.subtitles[1]).lowerBound == 90)
        #expect(result.closedGapCount == 1)
        #expect(result.changedEdgeCount == 2)
        let second = SubtitleCutGapAlignmentPolicy.align(
            result.subtitles,
            fps: fps,
            totalFrames: 240,
            exactCutFrames: [90],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 90
        )
        #expect(!second.didChange)
        #expect(second.subtitles == result.subtitles)
    }

    private func align(
        leftEnd: Int,
        rightStart: Int,
        exactCutFrames: Set<Int> = [],
        speechRanges: [WaveformSpeechRange] = []
    ) -> SubtitleCutGapAlignmentResult {
        let source = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: FrameClockSync.time(for: leftEnd, fps: fps),
                text: "Left"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: rightStart, fps: fps),
                end: FrameClockSync.time(for: max(rightStart + 30, 150), fps: fps),
                text: "Right"
            )
        ]
        return SubtitleCutGapAlignmentPolicy.align(
            source,
            fps: fps,
            totalFrames: max(180, rightStart + 60),
            exactCutFrames: exactCutFrames,
            speechRanges: speechRanges,
            nearbyCutSnapThresholdFrames: 0,
            alignsNearbyCutEdges: false
        )
    }

    private func frameRange(_ segment: SubtitleSegment) -> ClosedRange<Int> {
        FrameClockSync.segmentFrameRange(for: segment, fps: fps)
    }
}
