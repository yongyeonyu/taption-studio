import CoreGraphics
import Testing
@testable import Taption

/// Owner invariant: the normal-mode video container prefers a leading 16:9
/// stage, but it must never exceed the widget frame — the old unclamped
/// width pushed minX negative and the widget edge cropped the video's left
/// side on default (narrower-than-16:9) frames.
struct VideoPlayerPanelViewportPolicyTests {
    @Test func canvasPopoverAnchorsBelowButtonAndStaysInsideAvailablePanel() {
        let regular = VideoCanvasControlsPopoverLayoutPolicy.size(
            availableWidth: 600,
            availableHeight: 360,
            compact: false
        )
        let regularOffset =
            VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: false)
            + VideoCanvasControlsPopoverLayoutPolicy.spacing(compact: false)

        #expect(regular.width == 326)
        #expect(regularOffset == 32)
        #expect(regularOffset + regular.height + 8 == 360)

        let compact = VideoCanvasControlsPopoverLayoutPolicy.size(
            availableWidth: 260,
            availableHeight: 240,
            compact: true
        )
        let compactOffset =
            VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: true)
            + VideoCanvasControlsPopoverLayoutPolicy.spacing(compact: true)

        #expect(compact.width == 244)
        #expect(compactOffset == 28)
        #expect(compactOffset + compact.height + 6 == 240)
    }

    @Test func volumeWidgetUsesNarrowTrailingRail() {
        #expect(VideoVolumeSliderLayoutMetrics.visibleWidgetWidth == 26)
        #expect(VideoVolumeSliderLayoutMetrics.trailingInset == 6)
        #expect(VideoVolumeSliderLayoutMetrics.interactionExclusionWidth == 44)
        #expect(
            VideoVolumeSliderLayoutMetrics.trackHeight(compact: false)
                > VideoVolumeSliderLayoutMetrics.trackHeight(compact: true)
        )
    }

    @Test func muteToggleRestoresTheLastAudibleVolume() {
        #expect(
            VideoVolumeMuteTogglePolicy.targetVolume(
                currentVolume: 0.82,
                lastAudibleVolume: 0.5
            ) == 0
        )
        #expect(
            VideoVolumeMuteTogglePolicy.targetVolume(
                currentVolume: 0,
                lastAudibleVolume: 0.82
            ) == 0.82
        )
        #expect(
            VideoVolumeMuteTogglePolicy.retainedAudibleVolume(
                currentVolume: 0,
                previousAudibleVolume: 0.82
            ) == 0.82
        )
    }

    @Test func systemOutputVolumeRemainsCanonicalAcrossPlayerReplacement() {
        #expect(
            VideoVolumeSynchronizationPolicy.displayedVolume(
                systemOutputVolume: 0.2
            ) == 0.2
        )
        #expect(
            VideoVolumeSynchronizationPolicy.displayedVolume(
                systemOutputVolume: -1
            ) == 0
        )
        #expect(
            VideoVolumeSynchronizationPolicy.displayedVolume(
                systemOutputVolume: 2
            ) == 1
        )
        #expect(VideoVolumeSynchronizationPolicy.normalizedPlayerVolume == 1)
    }

    @Test func narrowWidgetClampsTheStageToTheWidgetWidth() {
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: CGSize(width: 720, height: 500),
            compact: false,
            topMenuRailLift: 80
        )

        #expect(rect.minY == 0)
        #expect(rect.height == 500)
        // 500 * 16/9 ≈ 889 would overflow a 720pt widget: the stage clamps
        // to the full width and stays inside (no negative x).
        #expect(rect.minX == 0)
        #expect(abs(rect.width - 720) <= 0.0001)
        #expect(rect.maxX <= 720 + 0.0001)
    }

    @Test func wideWidgetKeepsTheLeading16By9Stage() {
        let size = CGSize(width: 1_200, height: 500)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20
        )

        // Enough horizontal room: the normal-mode stage hugs the left edge.
        #expect(abs((rect.width / rect.height) - (16.0 / 9.0)) <= 0.0001)
        #expect(rect.minX == 0)
        #expect(rect.maxX < size.width)
    }

    @Test func inlineMenuRailReservesOnlyTheVisibleMenuOverlap() {
        let size = CGSize(width: 720, height: 500)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20
        )

        #expect(abs(rect.minY - (VideoPlayerPanelViewportPolicy.menuRailControlHeight - 20)) <= 0.0001)
        #expect(abs(rect.height - (size.height - rect.minY)) <= 0.0001)
        #expect(rect.minX == 0)
        // The preferred 16:9 width exceeds this widget, so the stage clamps
        // to the widget width instead of preserving the aspect ratio (the
        // video itself aspect-fits inside via the canvas guide rect).
        #expect(abs(rect.width - min(size.width, rect.height * 16.0 / 9.0)) <= 0.0001)
        #expect(rect.minX >= 0)
    }

    @Test func videoStartsFlushAtTheBottomOfAnUnliftedMenuRail() {
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: CGSize(width: 720, height: 500),
            compact: false,
            topMenuRailLift: 0
        )

        #expect(rect.minY == VideoPlayerPanelViewportPolicy.menuRailControlHeight)
    }

    @Test func softwareKeyboardEditModeHidesMenuAndUsesCompletePlayerHeight() {
        let size = CGSize(width: 1_200, height: 500)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 0,
            hidesTopMenu: true,
            sourceSize: CGSize(width: 1_920, height: 1_080)
        )

        #expect(rect.minY == 0)
        #expect(rect.height == size.height)
        #expect(abs(rect.width / rect.height - 16.0 / 9.0) <= 0.0001)
    }

    // ui357-B1: the container hugs the LOADED source aspect ratio (no crop, no
    // left band) instead of a hard-coded 16:9 stage.

    @Test func resolvedSourceAspectRatioFallsBackTo16By9ForInvalidSources() {
        #expect(abs(VideoPlayerPanelViewportPolicy.resolvedSourceAspectRatio(nil) - 16.0 / 9.0) <= 0.0001)
        #expect(abs(VideoPlayerPanelViewportPolicy.resolvedSourceAspectRatio(.zero) - 16.0 / 9.0) <= 0.0001)
        #expect(
            abs(VideoPlayerPanelViewportPolicy.resolvedSourceAspectRatio(
                CGSize(width: 1920, height: 0)
            ) - 16.0 / 9.0) <= 0.0001
        )
        #expect(
            abs(VideoPlayerPanelViewportPolicy.resolvedSourceAspectRatio(
                CGSize(width: 1080, height: 1920)
            ) - (1080.0 / 1920.0)) <= 0.0001
        )
    }

    @Test func portraitSourceHugsItsAspectRectWithNoLeftBand() {
        let size = CGSize(width: 1_200, height: 500)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: CGSize(width: 1080, height: 1920)
        )

        // The stage is exactly the source-aspect rectangle, leading-aligned and
        // strictly narrower than a 16:9 stage of the same height — the removed
        // width is the old left blank band.
        #expect(abs((rect.width / rect.height) - (1080.0 / 1920.0)) <= 0.0001)
        #expect(rect.minX == 0)
        #expect(rect.width < rect.height * 16.0 / 9.0)
    }

    @Test func squareSourceHugsItsAspectRect() {
        let size = CGSize(width: 1_200, height: 500)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: CGSize(width: 720, height: 720)
        )

        #expect(abs((rect.width / rect.height) - 1.0) <= 0.0001)
        #expect(rect.minX == 0)
    }

    @Test func softwareKeyboardEditModeCanCenterTheSourceAspectStage() {
        let size = CGSize(width: 1_200, height: 500)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: CGSize(width: 720, height: 720),
            horizontalAlignment: .center
        )

        #expect(abs(rect.midX - size.width / 2) <= 0.0001)
        #expect(abs((rect.width / rect.height) - 1.0) <= 0.0001)
    }

    @Test func landscapeSourceMatchesItsAspectAndInvalidFallsBackTo16By9() {
        let size = CGSize(width: 1_600, height: 500)
        let ultraWide = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: CGSize(width: 2560, height: 1080)
        )
        #expect(abs((ultraWide.width / ultraWide.height) - (2560.0 / 1080.0)) <= 0.0001)

        let unknown = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: .zero
        )
        #expect(abs((unknown.width / unknown.height) - (16.0 / 9.0)) <= 0.0001)
    }
}
