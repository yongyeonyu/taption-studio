import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner invariant: the normal-mode video container prefers a leading 16:9
/// stage, but it must never exceed the widget frame — the old unclamped
/// width pushed minX negative and the widget edge cropped the video's left
/// side on default (narrower-than-16:9) frames.
struct VideoPlayerPanelViewportPolicyTests {
    @Test func canvasAdjustmentDimsOnlyOverflowAtFiftyPercentAndKeepsGuidesAboveIt() throws {
        #expect(VideoCanvasAdjustmentVisualContract.outsideGuideDimmingOpacity == 0.50)
        #expect(VideoCanvasAdjustmentVisualContract.reducedContentFrameBorderLineWidth == 2)
        #expect(
            VideoCanvasAdjustmentVisualContract.visualGridSpacing
                == VideoCanvasCenterSnapPolicy.defaultGridSpacing
        )
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/VideoPlayerPanelView.swift"),
            encoding: .utf8
        )
        #expect(source.contains("if activeContentOverflowsGuide"))
        #expect(source.contains("style: FillStyle(eoFill: true)"))
        #expect(source.contains("showsAdjustmentGrid: true"))
        #expect(source.contains("frameBorderLineWidth: activeContentIsSmallerThanGuide"))
        #expect(source.contains(".strokeBorder("))
        #expect(source.contains("lineWidth: frameBorderLineWidth"))
        #expect(source.contains(".frame(width: activeGuideRect.width, height: activeGuideRect.height)"))
        #expect(source.contains(".position(x: activeGuideRect.midX, y: activeGuideRect.midY)"))
        let dim = try #require(source.range(of: "VideoCanvasOverflowDimmingOverlay("))
        let guide = try #require(source.range(of: "VideoCanvasGuideOverlay("))
        #expect(dim.lowerBound < guide.lowerBound)
    }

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
        #expect(regularOffset == 30)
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

    /// OWNER (build 38, device): "캔버스 메뉴 팝업이 하단 잘림. 다 보이게 맞춰죠".
    ///
    /// The card was sized against the VIDEO WIDGET, so on every real layout it
    /// was shorter than its own content and the last Fit Method rows fell below
    /// its bottom edge. It is now sized against the editor canvas below the
    /// Canvas button and asks for exactly its content height.
    @Test func canvasCardFitsItsWholeContentInsideTheEditorCanvas() {
        // iPad Pro 13 landscape, normal mode: the video widget is the top-right
        // half of the canvas, and the bottom-menu band closes the canvas.
        let videoWidget = CGRect(x: 683, y: 0, width: 683, height: 396)
        let available = VideoCanvasControlsPopoverLayoutPolicy.canvasAvailableHeight(
            videoWidgetFrame: videoWidget,
            hostHeight: 1_003,
            bottomLimitY: 967,
            keyboardHeight: 0,
            isConstrainedToWidget: false
        )
        #expect(available == 967)

        // The card's own content, measured by the scrollable section stack.
        let naturalCardHeight: CGFloat = 490
        let card = VideoCanvasControlsPopoverLayoutPolicy.size(
            availableWidth: videoWidget.width,
            availableHeight: available,
            compact: false,
            preferredContentHeight: naturalCardHeight
        )
        #expect(card.height == naturalCardHeight)

        // The clipped state the owner reported: the same card clamped to the
        // video widget lost 134pt — the bottom of the Fit Method section.
        let widgetClamped = VideoCanvasControlsPopoverLayoutPolicy.size(
            availableWidth: videoWidget.width,
            availableHeight: videoWidget.height,
            compact: false,
            preferredContentHeight: naturalCardHeight
        )
        #expect(widgetClamped.height == 358)

        // Anchored under the rail button, the WHOLE card stays on the canvas.
        let buttonHeight = VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: false)
        let cardTop = (EditorTopChromePresentation.topMenuBarHeight - buttonHeight) / 2
            + buttonHeight
            + VideoCanvasControlsPopoverLayoutPolicy.spacing(compact: false)
        #expect(cardTop + card.height <= available)
    }

    /// Phone portrait: the video widget is only 230pt tall, so the whole card
    /// only fits because the canvas below it is part of the placement rect.
    @Test func canvasCardUsesTheCanvasBelowAShortPhoneVideoWidget() {
        let videoWidget = CGRect(x: 0, y: 0, width: 393, height: 230)
        let available = VideoCanvasControlsPopoverLayoutPolicy.canvasAvailableHeight(
            videoWidgetFrame: videoWidget,
            hostHeight: 793,
            bottomLimitY: 751,
            keyboardHeight: 0,
            isConstrainedToWidget: false
        )
        #expect(available == 751)

        let naturalCardHeight: CGFloat = 424
        let card = VideoCanvasControlsPopoverLayoutPolicy.size(
            availableWidth: videoWidget.width,
            availableHeight: available,
            compact: true,
            preferredContentHeight: naturalCardHeight
        )
        #expect(card.height == naturalCardHeight)
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.size(
                availableWidth: videoWidget.width,
                availableHeight: videoWidget.height,
                compact: true,
                preferredContentHeight: naturalCardHeight
            ).height == 196
        )
    }

    /// The placement rect stops above the software keyboard and above the
    /// bottom-menu band, and never shrinks below the previous widget-sized
    /// placement — including the landscape-editing video frame, which clips its
    /// slot content and therefore keeps exactly its old placement.
    @Test func canvasCardPlacementClearsTheKeyboardAndKeepsItsOldFloor() {
        let videoWidget = CGRect(x: 0, y: 0, width: 393, height: 230)
        let withKeyboard = VideoCanvasControlsPopoverLayoutPolicy.canvasAvailableHeight(
            videoWidgetFrame: videoWidget,
            hostHeight: 793,
            bottomLimitY: 751,
            keyboardHeight: 336,
            isConstrainedToWidget: false
        )
        #expect(
            withKeyboard
                == 793 - 336 - VideoCanvasControlsPopoverLayoutPolicy.boundaryGap
        )

        // A keyboard that leaves less room than the widget itself never makes
        // the card smaller than it already was.
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.canvasAvailableHeight(
                videoWidgetFrame: videoWidget,
                hostHeight: 793,
                bottomLimitY: 751,
                keyboardHeight: 700,
                isConstrainedToWidget: false
            ) == videoWidget.height
        )

        // Landscape editing: the slot clips, so the widget is the placement rect.
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.canvasAvailableHeight(
                videoWidgetFrame: CGRect(x: 0, y: 420, width: 500, height: 380),
                hostHeight: 1_003,
                bottomLimitY: 967,
                keyboardHeight: 0,
                isConstrainedToWidget: true
            ) == 380
        )

        // A video widget that starts lower on the canvas only gains the space
        // that is actually below it.
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.canvasAvailableHeight(
                videoWidgetFrame: CGRect(x: 0, y: 420, width: 500, height: 380),
                hostHeight: 1_003,
                bottomLimitY: 967,
                keyboardHeight: 0,
                isConstrainedToWidget: false
            ) == 547
        )
    }

    /// Without a measured content height the placement is byte-for-byte the
    /// previous one, so an unmeasured first frame cannot move the card.
    @Test func canvasCardKeepsItsPreviousSizeWithoutAMeasuredContentHeight() {
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.size(
                availableWidth: 600,
                availableHeight: 360,
                compact: false,
                preferredContentHeight: 0
            ) == VideoCanvasControlsPopoverLayoutPolicy.size(
                availableWidth: 600,
                availableHeight: 360,
                compact: false
            )
        )
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.size(
                availableWidth: 600,
                availableHeight: 4_000,
                compact: false
            ).height == 510
        )
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.footerHeight(compact: true) == 43
        )
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.footerHeight(compact: false) == 49
        )
    }

    @Test func volumeWidgetUsesNarrowTrailingRail() {
        #expect(VideoVolumeSliderLayoutMetrics.visibleWidgetWidth == 26)
        #expect(VideoVolumeSliderLayoutMetrics.trailingInset == 6)
        #expect(VideoVolumeSliderLayoutMetrics.interactionExclusionWidth == 44)
        let containerWidth: CGFloat = 600
        let videoMaxX: CGFloat = 520
        let centerInset = VideoVolumeSliderLayoutMetrics.trailingControlCenterInset(
            containerWidth: containerWidth,
            videoMaxX: videoMaxX
        )
        #expect(
            VideoVolumeSliderLayoutMetrics.trailingMarginWidth(
                containerWidth: containerWidth,
                videoMaxX: videoMaxX
            ) == 80
        )
        #expect(centerInset == 40)
        #expect(
            VideoVolumeSliderLayoutMetrics.trailingPadding(
                forHitTargetSize: 44,
                controlCenterInset: centerInset
            ) == 18
        )
        #expect(
            VideoVolumeSliderLayoutMetrics.trailingPadding(
                forHitTargetSize: 30,
                controlCenterInset: centerInset
            ) == 25
        )
        #expect(
            VideoVolumeSliderLayoutMetrics.trailingPadding(
                forHitTargetSize: 28,
                controlCenterInset: centerInset
            ) == 26
        )
        #expect(
            VideoVolumeSliderLayoutMetrics.trackHeight(compact: false)
                > VideoVolumeSliderLayoutMetrics.trackHeight(compact: true)
        )
    }

    @Test func videoSideWidgetsShareTheLiveTrailingMarginMidpointAtEveryWidth() {
        for (containerWidth, videoMaxX) in [
            (CGFloat(600), CGFloat(520)),
            (CGFloat(1_024), CGFloat(864)),
            (CGFloat(1_366), CGFloat(1_126))
        ] {
            let marginWidth = VideoVolumeSliderLayoutMetrics.trailingMarginWidth(
                containerWidth: containerWidth,
                videoMaxX: videoMaxX
            )
            let centerInset = VideoVolumeSliderLayoutMetrics.trailingControlCenterInset(
                containerWidth: containerWidth,
                videoMaxX: videoMaxX
            )
            let expectedCenterX = videoMaxX + marginWidth / 2

            for hitTargetSize in [CGFloat(28), CGFloat(30), CGFloat(44)] {
                let padding = VideoVolumeSliderLayoutMetrics.trailingPadding(
                    forHitTargetSize: hitTargetSize,
                    controlCenterInset: centerInset
                )
                let actualCenterX = containerWidth - padding - hitTargetSize / 2
                #expect(actualCenterX == expectedCenterX)
            }
        }

        #expect(
            VideoVolumeSliderLayoutMetrics.trailingControlCenterInset(
                containerWidth: 320,
                videoMaxX: 310
            ) == 5
        )
        #expect(
            VideoVolumeSliderLayoutMetrics.trailingPadding(
                forHitTargetSize: 44,
                controlCenterInset: 5
            ) == -17
        )
        #expect(
            VideoVolumeSliderLayoutMetrics.trailingControlCenterInset(
                containerWidth: 320,
                videoMaxX: 320
            ) == 22
        )
    }

    @Test func videoChromeSharesOneTrailingGutterCenterline() throws {
        let panel = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let primaryWidgets = try sourceText(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )

        #expect(
            panel.components(separatedBy: "VideoVolumeSliderLayoutMetrics.trailingPadding(")
                .count >= 3
        )
        #expect(panel.contains("videoMaxX: safeVideoRect.maxX"))
        // Owner 2026-09-16: the video panel's `?` badge is gone, so the only
        // things sharing the trailing gutter are the volume slider, the
        // fullscreen handle and the close indicator — none of them a help badge.
        #expect(!panel.contains("ContextHelpBadgeOverlay(surface:"))
        #expect(!primaryWidgets.contains("showsContextHelpBadge"))
        #expect(!primaryWidgets.contains(".overlay(alignment: .topTrailing)"))
    }

    @Test func canvasAndAdjustControlsCenterInsideTheTopChromeRail() throws {
        let panel = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let centerInsetCall = """
        .topChromeControlVerticalInset(compact: compact)
        """

        #expect(panel.components(separatedBy: centerInsetCall).count == 3)
        #expect(
            VideoPlayerPanelViewportPolicy.topChromeControlVerticalInset(compact: false)
                == (
                    EditorTopChromePresentation.topMenuBarHeight
                        - VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: false)
                ) / 2
        )
        #expect(
            VideoPlayerPanelViewportPolicy.topChromeControlVerticalInset(compact: true)
                == (
                    EditorTopChromePresentation.topMenuBarHeight
                        - VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: true)
                ) / 2
        )
        #expect(panel.contains("VideoCanvasAdjustModeButton("))
        #expect(panel.contains("canvasControlsMenu("))
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: false)
                == EditorTopChromePresentation.controlVisualHeight
        )
        #expect(
            VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: true)
                == EditorTopChromePresentation.controlVisualHeight
        )
    }

    @Test func fullscreenUsesTransparentThemeGlyphAndOriginalAssetPlayer() throws {
        #expect(VideoFullscreenHandleVisualContract.hitTargetSize >= 44)
        #expect(VideoFullscreenHandleVisualContract.glyphSize == 18)

        let panel = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let overlays = try sourceText("Taption/UI/Release/VideoPlayerPanelOverlays.swift")
        let playerSurface = try sourceText("Taption/UI/Release/LightweightVideoPlayerView.swift")
        #expect(panel.contains("button.video_panel.fullscreen"))
        let handle = try sourceSlice(
            in: panel,
            from: "private var fullscreenHandleButton: some View",
            to: "private func presentOriginalFullscreenPlayback()"
        )
        #expect(handle.contains("Image(systemName: \"rectangle\")"))
        #expect(handle.contains("accentTheme.prefersLightAppearance"))
        #expect(handle.contains("Color.black : Color.white"))
        #expect(handle.contains("VideoFullscreenHandleVisualContract.hitTargetSize"))
        #expect(handle.contains(".buttonStyle(.plain)"))
        #expect(!handle.contains("VideoTransportButton("))
        #expect(panel.contains("if !isPhone {\n                                fullscreenHandleButton"))
        #expect(panel.contains(".fullScreenCover("))
        #expect(panel.contains("VideoPlayerFullscreenPlaybackView("))
        #expect(panel.contains("let asset = try await source.loadAsset()"))
        #expect(panel.contains("item.videoComposition = source.runtimeVideoComposition"))
        #expect(panel.contains("source_route\": .string(\"original_asset\")"))
        #expect(panel.contains("onRestoreEditorPlaybackFromFullscreen"))
        #expect(overlays.contains("playTimePublisher: playTimePublisher"))
        #expect(overlays.contains("VideoPlayerLocalizedSubtitleOverlay("))
        #expect(overlays.contains("sourceSize: sourcePresentationSize"))
        #expect(overlays.contains("onRestoreEditorPlayback(finalFrame, resumesPlayback)"))
        #expect(overlays.contains("LocalizedActiveSubtitlePresentation("))
        #expect(overlays.contains("localizedActiveSubtitlePresentation != presentation"))
        #expect(overlays.contains(".onChange(of: activeSubtitleSegment)"))
        #expect(overlays.contains("localizedActiveSubtitlePresentation?.segment?.id"))
        #expect(!overlays.contains("alignment: .bottomTrailing"))
        #expect(overlays.contains("button.video_panel.exit_fullscreen"))
        #expect(overlays.contains("slider.video_panel.fullscreen_seek"))
        let seekControls = try sourceSlice(
            in: overlays,
            from: "Slider(\n                        value: $seekFrame",
            to: ".accessibilityIdentifier(\"button.video_panel.exit_fullscreen\")"
        )
        #expect(seekControls.contains("Button(action: onDismiss)"))
        #expect(seekControls.contains(".clipShape(Circle())"))
        #expect(overlays.contains("VideoTransportButton("))
        #expect(overlays.contains("toleranceBefore: .zero"))
        #expect(overlays.contains("toleranceAfter: .zero"))
        #expect(overlays.contains("guard !isSeeking else { return }"))
        #expect(overlays.contains("proxy.safeAreaInsets.bottom"))
        #expect(playerSurface.contains("struct StandaloneLightweightVideoPlayerView"))
        #expect(playerSurface.contains("uiView.playerLayer.player = nil"))
    }

    @Test func playerRailChromeFollowsUpperThemeAppearance() throws {
        let panel = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let volume = try sourceText("Taption/UI/Release/VideoPlayerPanelVolume.swift")

        #expect(panel.contains("let usesLightPlayerRailAppearance = editorInterfaceSettings.accentTheme.prefersLightAppearance"))
        #expect(panel.contains("usesLightPlayerRailAppearance: usesLightPlayerRailAppearance"))
        #expect(volume.contains("let usesLightPlayerRailAppearance: Bool"))
        #expect(volume.contains("usesLightPlayerRailAppearance ? .white : .black"))
        #expect(volume.contains("? Color.black.opacity(0.35)"))
        #expect(volume.contains(": Color.white.opacity(0.72)"))
        #expect(volume.contains("playerRailChromeSurface"))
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

    @Test func portraitSourceHugsItsAspectRectAndCentersTheStage() {
        let size = CGSize(width: 1_200, height: 500)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: CGSize(width: 1080, height: 1920)
        )

        // A narrow portrait stage sits in the center of the full widget without
        // changing its source aspect or extending past either edge.
        #expect(abs((rect.width / rect.height) - (1080.0 / 1920.0)) <= 0.0001)
        #expect(abs(rect.midX - size.width / 2) <= 0.0001)
        #expect(rect.minX > 0)
        #expect(rect.maxX < size.width)
        #expect(rect.width < rect.height * 16.0 / 9.0)

        let trailing = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: CGSize(width: 1080, height: 1920),
            horizontalAlignment: .trailing
        )
        #expect(abs(trailing.maxX - size.width) <= 0.0001)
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
        #expect(ultraWide.minX == 0)

        let unknown = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20,
            sourceSize: .zero
        )
        #expect(abs((unknown.width / unknown.height) - (16.0 / 9.0)) <= 0.0001)
    }

    @Test func volumeObservationIsMultiOwnerAndReconcilesHardwareDuringDrag() throws {
        let observer = try sourceText("Taption/Core/Release/Media/AudioSessionVolumeObserver.swift")
        let panel = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let bridge = try sourceText("Taption/UI/Release/VideoPlayerPanelVolume.swift")

        #expect(observer.contains("private var handlers: [UUID: (Float) -> Void]"))
        #expect(observer.contains("func addObserver("))
        #expect(observer.contains("func removeObserver("))
        #expect(panel.contains("pendingHardwareVolume = clamped"))
        #expect(panel.contains("if let pendingHardwareVolume"))
        #expect(panel.contains("lastRequestedSystemVolume"))
        #expect(bridge.contains("private var latestVolumeSetRequest"))
        #expect(bridge.contains("request.id == requestID"))
        #expect(!bridge.contains("queuedVolumeSetRequests"))
    }

    @Test func projectOpenDoesNotMountSubtitleOverlayBeforePlayerExists() throws {
        let panel = try sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")
        let start = try #require(panel.range(of: "if let player {")?.lowerBound)
        let overlay = try #require(
            panel[start...].range(of: "VideoPlayerLocalizedSubtitleOverlay(")?.lowerBound
        )
        #expect(start < overlay)
    }

    private func sourceText(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }
}
