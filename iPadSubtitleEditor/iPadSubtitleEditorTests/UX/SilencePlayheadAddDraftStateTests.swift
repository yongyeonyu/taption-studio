import Testing
@testable import iPadSubtitleEditor

struct SilencePlayheadAddDraftStateTests {
    @Test func createsPreviousOrNextSilenceSubtitleAroundPlayheadFrame() {
        let silence = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 90,
            fps: 30,
            index: 4
        )
        let draft = SilencePlayheadAddDraftState(
            silenceSegment: silence,
            playheadFrame: 60,
            fps: 30
        )

        let previous = draft.subtitleSegment(direction: .previous)
        let next = draft.subtitleSegment(direction: .next)

        #expect(previous?.isGap == true)
        #expect(previous?.start == 1)
        #expect(previous?.end == 2)
        #expect(next?.start == 2)
        #expect(next?.end == 3)
    }

    @Test func refusesZeroLengthSideAtSilenceBoundary() {
        let silence = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 90,
            fps: 30,
            index: 4
        )
        let draft = SilencePlayheadAddDraftState(
            silenceSegment: silence,
            playheadFrame: 30,
            fps: 30
        )

        #expect(draft.subtitleSegment(direction: .previous) == nil)
        #expect(draft.subtitleSegment(direction: .next) != nil)
    }

    @Test func inlineArrowPresentationUsesFluorescentPinkAndTallerArrow() {
        #expect(SilencePlayheadInlineArrowPresentation.fluorescentPinkHex == "#FF0AA8")
        #expect(SilencePlayheadInlineArrowPresentation.arrowWidth == 24)
        #expect(abs(Double(SilencePlayheadInlineArrowPresentation.arrowHeight - 28.8)) < 0.001)
    }

    @Test func inlineArrowCentersAroundPlayheadAndClampsToContent() {
        #expect(
            SilencePlayheadInlineArrowPresentation.centerX(
                playheadX: 200,
                direction: .previous,
                contentWidth: 500
            ) == 158
        )
        #expect(
            SilencePlayheadInlineArrowPresentation.centerX(
                playheadX: 200,
                direction: .next,
                contentWidth: 500
            ) == 242
        )
        #expect(
            SilencePlayheadInlineArrowPresentation.centerX(
                playheadX: 10,
                direction: .previous,
                contentWidth: 500
            ) == 29
        )
        #expect(
            SilencePlayheadInlineArrowPresentation.centerX(
                playheadX: 498,
                direction: .next,
                contentWidth: 500
            ) == 471
        )
    }
}
