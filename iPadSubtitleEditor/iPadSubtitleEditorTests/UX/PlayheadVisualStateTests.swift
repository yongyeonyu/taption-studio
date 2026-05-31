import CoreGraphics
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
        #expect(PlayheadVisualState.waveformHandleVisibleWidthScale == 0.90)
        #expect(PlayheadVisualState.waveformHandleVisibleHeightScale == 0.81)
        #expect(PlayheadVisualState.subtitleTrackHandleVisibleHeight == 15.0)
        #expect(PlayheadVisualState.clearsSubtitleDiamondVisual)
    }

    @Test func subtitleTrackSplitHandleTouchTargetCoversWholeRectHandle() {
        #expect(PlayheadVisualState.subtitleTrackHandleTopY(restingY: 8, dragOffsetY: 0) == 0)
        #expect(PlayheadVisualState.subtitleTrackHandleCenterY(restingY: 8, dragOffsetY: 0) == 7.5)
        #expect(PlayheadVisualState.subtitleTrackHandleTouchTargetCenterY(restingY: 8, dragOffsetY: 0) == 22)
        #expect(PlayheadVisualState.subtitleTrackHandleTouchTargetCenterY(restingY: 8, dragOffsetY: 24) == 46)
    }

    @Test func subtitleTrackSliceKnobSettlesAtSegmentEntry() {
        #expect(PlayheadVisualState.subtitleTrackSliceKnobCenterY(segmentTopY: 86) == 93)
    }

    @Test func playheadBridgeStopsInsideSubtitleTrackBeforeGlobalCanvasAndTrackpad() throws {
        let layout = try #require(
            TimelinePlayheadBridgeLayout.resolve(
                waveformFrame: CGRect(x: 0, y: 100, width: 800, height: 110),
                subtitleSegmentsFrame: CGRect(x: 0, y: 230, width: 800, height: 300),
                trackHeight: 76,
                segmentBlockHeight: 70
            )
        )

        #expect(layout.topY == 209)
        #expect(layout.bottomY == 303)
        #expect(layout.bottomY < 306)
    }
}
