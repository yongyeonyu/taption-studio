import Testing
@testable import iPadSubtitleEditor

struct PlayheadVisualStateTests {
    @Test func normalPlayheadUsesFluorescentGreenAccent() {
        #expect(PlayheadVisualState.resolve(isSelected: false).accentName == "fluorescent_green")
    }

    @Test func selectedPlayheadKeepsFluorescentGreenAccent() {
        #expect(PlayheadVisualState.resolve(isSelected: true).accentName == "fluorescent_green")
    }

    @Test func movingPlayheadUsesFluorescentPurpleAccent() {
        #expect(PlayheadVisualState.moving.accentName == "fluorescent_purple")
    }

    @Test func subtitleTrackPlayheadRestsAboveDiamondVisual() {
        #expect(PlayheadVisualState.subtitleTrackRestingY == 8.0)
        #expect(abs(PlayheadVisualState.playheadHandleWidth - 11.2) < 0.0001)
        #expect(PlayheadVisualState.subtitleTrackHandleVisibleHeight == 15.0)
        #expect(PlayheadVisualState.clearsSubtitleDiamondVisual)
    }

    @Test func subtitleTrackSplitHandleTouchTargetCoversWholeRectHandle() {
        #expect(PlayheadVisualState.subtitleTrackHandleTopY(restingY: 8, dragOffsetY: 0) == 0)
        #expect(PlayheadVisualState.subtitleTrackHandleCenterY(restingY: 8, dragOffsetY: 0) == 7.5)
        #expect(PlayheadVisualState.subtitleTrackHandleTouchTargetCenterY(restingY: 8, dragOffsetY: 0) == 22)
        #expect(PlayheadVisualState.subtitleTrackHandleTouchTargetCenterY(restingY: 8, dragOffsetY: 24) == 46)
    }
}
