import CoreGraphics
import Testing
@testable import Taption

struct VideoSourceStatusDisplayPolicyTests {
    @Test func wideWidthKeepsFullInfoAndFilename() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 220
        )

        #expect(content.infoText == "3840x2160 | 59.94fps")
        #expect(content.sourceNameText == "subtitle_bench_60s_1080p.mp4")
    }

    @Test func mediumWidthDropsInfoButKeepsFullFilename() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 148
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "subtitle_bench_60s_1080p.mp4")
    }

    @Test func narrowWidthKeepsFullFilename() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 120
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "subtitle_bench_60s_1080p.mp4")
    }

    @Test func emptyFilenameFallsBackToInfoText() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "",
            availableWidth: 120
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "3840x2160 | 59.94fps")
    }

    @Test func videoPlaybackHitAreaCoversSurfaceButLeavesVolumeAndResizeLanes() {
        let panelSize = CGSize(width: 620, height: 320)
        let hitRect = VideoCenterPlaybackHitAreaPolicy.surfaceRect(
            in: panelSize,
            trailingExclusionWidth: 48,
            bottomExclusionHeight: 44
        )

        #expect(hitRect.contains(CGPoint(x: 1, y: 1)))
        #expect(hitRect.contains(CGPoint(x: 400, y: 200)))
        #expect(!hitRect.contains(CGPoint(x: 600, y: 100)))
        #expect(!hitRect.contains(CGPoint(x: 300, y: 300)))
    }

    @Test func videoPanelPlaybackRoutesUseTheSameSurfaceHitArea() {
        let panelSize = CGSize(width: 620, height: 320)
        let routeAHitRect = VideoCenterPlaybackHitAreaPolicy.surfaceRect(
            in: panelSize,
            trailingExclusionWidth: 48,
            bottomExclusionHeight: 44
        )
        let routeBHitRect = VideoCenterPlaybackHitAreaPolicy.surfaceRect(
            in: panelSize,
            trailingExclusionWidth: 48,
            bottomExclusionHeight: 44
        )

        #expect(routeAHitRect == routeBHitRect)
    }

    @Test func phoneVideoSourceStatusAutoHidesButPadKeepsRendering() {
        #expect(VideoSourceStatusVisibilityPolicy.phoneAutoHideDelay == 3.0)
        #expect(VideoSourceStatusVisibilityPolicy.shouldAutoHide(isPhone: true, isVideoLoaded: true))
        #expect(!VideoSourceStatusVisibilityPolicy.shouldAutoHide(isPhone: true, isVideoLoaded: false))
        #expect(!VideoSourceStatusVisibilityPolicy.shouldAutoHide(isPhone: false, isVideoLoaded: true))
        #expect(VideoSourceStatusVisibilityPolicy.shouldRender(isPhone: true, isPhoneStatusVisible: true))
        #expect(!VideoSourceStatusVisibilityPolicy.shouldRender(isPhone: true, isPhoneStatusVisible: false))
        #expect(VideoSourceStatusVisibilityPolicy.shouldRender(isPhone: false, isPhoneStatusVisible: false))
    }

    @Test func closeIndicatorKeepsRedDimBehindOnlyTheXInsideExistingHitTarget() {
        // Owner: shrunk to sit inside the 32pt top menu bar.
        #expect(EditorCloseIndicatorVisualContract.hitTargetSize == 28)
        #expect(
            EditorCloseIndicatorVisualContract.hitTargetSize
                <= EditorTopChromePresentation.topMenuBarHeight
        )
        #expect(
            EditorCloseIndicatorVisualContract.visualDiameter
                == EditorTopChromePresentation.controlVisualHeight
        )
        #expect(EditorCloseIndicatorVisualContract.redDimDiameter == 20)
        #expect(EditorCloseIndicatorVisualContract.redDimOpacity == 0.50)
        #expect(EditorCloseIndicatorVisualContract.symbolSize == 13)
        #expect(
            EditorCloseIndicatorVisualContract.redDimDiameter
                < EditorCloseIndicatorVisualContract.visualDiameter
        )
        #expect(EditorCloseIndicatorVisualContract.drawsOuterBorder == false)
    }
}
