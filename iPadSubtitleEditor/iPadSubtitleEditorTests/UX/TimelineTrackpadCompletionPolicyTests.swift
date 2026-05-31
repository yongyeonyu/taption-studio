import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct TimelineTrackpadCompletionPolicyTests {
    @Test func finalFocusFrameKeepsLastDraggedFrameWhenViewportPinsToLeftEdge() {
        var state = TimelineViewportState(contentOffsetX: -500)
        let viewportWidth: CGFloat = 1_000
        let contentWidth: CGFloat = 4_000
        let playheadContentX: CGFloat = 2_000
        let totalFrames = 400
        let panTranslationX: CGFloat = 700

        state.beginPan(resolvedContentOffsetX: state.contentOffsetX)
        state.updatePan(
            translationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            playheadContentX: playheadContentX
        )

        let draggedFrame = state.trackpadFocusFrame(
            panTranslationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let settledEdgeFrame = state.settledTrackpadFocusFrame(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let finalFrame = TimelineTrackpadCompletionPolicy.finalFocusFrame(
            lastNotifiedFocusFrame: draggedFrame,
            viewportState: state,
            panTranslationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )

        #expect(draggedFrame == 30)
        #expect(settledEdgeFrame == 0)
        #expect(finalFrame == draggedFrame)
    }

    @Test func finalFocusFrameFallsBackToCurrentDragFocusWhenNothingWasNotifiedYet() {
        var state = TimelineViewportState(contentOffsetX: -1_500)
        let viewportWidth: CGFloat = 1_000
        let contentWidth: CGFloat = 4_000
        let playheadContentX: CGFloat = 2_000
        let totalFrames = 400
        let panTranslationX: CGFloat = 240

        state.beginPan(resolvedContentOffsetX: state.contentOffsetX)
        state.updatePan(
            translationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            playheadContentX: playheadContentX
        )

        let draggedFrame = state.trackpadFocusFrame(
            panTranslationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let finalFrame = TimelineTrackpadCompletionPolicy.finalFocusFrame(
            lastNotifiedFocusFrame: nil,
            viewportState: state,
            panTranslationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )

        #expect(finalFrame == draggedFrame)
    }

    @Test func focusSettleFramesEaseTowardTargetAndFinishExactly() {
        let frames = TimelineTrackpadCompletionPolicy.focusSettleFrames(
            from: 10,
            to: 50,
            totalFrames: 100,
            stepCount: 8
        )

        #expect(frames == [19, 28, 34, 40, 44, 48, 49, 50])
    }

    @Test func focusSettleFramesClampTargetAndSkipDuplicates() {
        let frames = TimelineTrackpadCompletionPolicy.focusSettleFrames(
            from: 8,
            to: 2,
            totalFrames: 10,
            stepCount: 12
        )

        #expect(frames.last == 2)
        #expect(frames == Array(Set(frames)).sorted(by: >))
    }
}
