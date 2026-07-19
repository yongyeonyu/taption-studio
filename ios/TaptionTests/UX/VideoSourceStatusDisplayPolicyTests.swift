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
        #expect(content.usesTruncatedSourceName == false)
    }

    @Test func mediumWidthDropsInfoButKeepsFullFilename() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 148
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "subtitle_bench_60s_1080p.mp4")
        #expect(content.usesTruncatedSourceName == false)
    }

    @Test func narrowWidthKeepsFullFilename() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 120
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "subtitle_bench_60s_1080p.mp4")
        #expect(content.usesTruncatedSourceName == false)
    }

    @Test func emptyFilenameFallsBackToInfoText() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "",
            availableWidth: 120
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "3840x2160 | 59.94fps")
        #expect(content.usesTruncatedSourceName == false)
    }

    @Test func centerPlaybackHitAreaLeavesVideoInfoButtonTappable() {
        let panelSize = CGSize(width: 620, height: 320)
        let hitRect = VideoCenterPlaybackHitAreaPolicy.centeredRect(in: panelSize)
        let videoInfoButtonRect = CGRect(
            x: panelSize.width - 250,
            y: 0,
            width: 250,
            height: 58
        )

        #expect(!hitRect.intersects(videoInfoButtonRect))
    }

    @Test func centerPlaybackHitAreaLeavesCanvasSettingsButtonTappable() {
        let panelSize = CGSize(width: 620, height: 320)
        let hitRect = VideoCenterPlaybackHitAreaPolicy.centeredRect(in: panelSize)
        let canvasSettingsButtonRect = CGRect(x: 0, y: 0, width: 148, height: 58)

        #expect(!hitRect.intersects(canvasSettingsButtonRect))
    }

    @Test func videoPanelPlaybackRoutesMustUseInfoSafeHitArea() {
        let panelSize = CGSize(width: 620, height: 320)
        let videoInfoButtonRect = CGRect(
            x: panelSize.width - 250,
            y: 0,
            width: 250,
            height: 58
        )
        let routeAHitRect = VideoCenterPlaybackHitAreaPolicy.centeredRect(in: panelSize)
        let routeBHitRect = VideoCenterPlaybackHitAreaPolicy.centeredRect(in: panelSize)

        #expect(!routeAHitRect.intersects(videoInfoButtonRect))
        #expect(!routeBHitRect.intersects(videoInfoButtonRect))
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

    @Test func videoSourceStatusChromeIsTextOnlyWithoutShadow() {
        #expect(VideoSourceStatusChromePolicy.backgroundOpacity == 0)
        #expect(VideoSourceStatusChromePolicy.borderOpacity == 0)
        #expect(VideoSourceStatusChromePolicy.textShadowOpacity == 0)
        #expect(VideoSourceStatusChromePolicy.textShadowRadius == 0)
        #expect(VideoSourceStatusChromePolicy.textShadowY == 0)
    }

    @Test func closeIndicatorKeepsRedDimBehindOnlyTheXInsideExistingHitTarget() {
        // Owner: shrunk to sit inside the 32pt top menu bar.
        #expect(EditorCloseIndicatorVisualContract.hitTargetSize == 28)
        #expect(
            EditorCloseIndicatorVisualContract.hitTargetSize
                <= EditorTopChromePresentation.topMenuBarHeight
        )
        #expect(EditorCloseIndicatorVisualContract.redDimDiameter == 24)
        #expect(EditorCloseIndicatorVisualContract.redDimOpacity == 0.50)
        #expect(EditorCloseIndicatorVisualContract.symbolSize == 13)
        #expect(EditorCloseIndicatorVisualContract.redDimDiameter < EditorCloseIndicatorVisualContract.hitTargetSize)
        #expect(EditorCloseIndicatorVisualContract.drawsOuterBorder == false)
    }
}
