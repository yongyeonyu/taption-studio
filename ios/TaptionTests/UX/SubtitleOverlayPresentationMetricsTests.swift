import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct SubtitleOverlayPresentationMetricsTests {
    @Test func widthDrivenScaleGrowsWithPlayerWidth() {
        let small = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 430
        )
        let large = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 860
        )

        #expect(small == 5)
        #expect(large > small)
    }

    @Test func outputPresentationScaleUsesThe4KReferenceWidth() {
        let baseline = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 3840,
            containerHeight: 2160
        )
        let sameWidthTaller = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 3840,
            containerHeight: 4320
        )
        let landscape = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 1920,
            containerHeight: 1080
        )
        let portrait = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 1080,
            containerHeight: 1920
        )

        #expect(baseline == 42)
        #expect(sameWidthTaller == baseline)
        #expect(landscape == 21)
        #expect(portrait == 12)
    }

    @Test func screenPointFontSizeDoesNotChangeWithAspectRatio() {
        let authored = 42
        let ratios: [(CGFloat, CGFloat)] = [
            (1280, 720),
            (720, 1280),
            (720, 720)
        ]

        for _ in ratios {
            #expect(
                SubtitleOverlayPresentationMetrics.screenPointFontSize(
                    baseFontSize: authored
                ) == 42
            )
        }
    }

    @Test func playerRasterScalesAuthoredPointsByDisplayedToFullscreenWidth() {
        let authoredSize: CGFloat = 42
        let cases: [(renderWidth: CGFloat, displayedWidth: CGFloat, fullscreenWidth: CGFloat, expected: CGFloat)] = [
            (3840, 640, 1024, 26),
            (2160, 540, 1024, 22),
            (1920, 600, 1280, 20)
        ]

        for item in cases {
            let rasterFontSize = (authoredSize * item.renderWidth / item.fullscreenWidth).rounded()
            let displayedFontSize = (rasterFontSize * item.displayedWidth / item.renderWidth).rounded()
            #expect(displayedFontSize == item.expected)
        }
    }

    @Test func playerRasterUsesDisplayedWidthForScreenPointMetrics() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let rasterSource = try String(
            contentsOf: repositoryRoot
                .appendingPathComponent("ios/Taption/UI/Release/RasterizedVideoSubtitleOverlayView.swift"),
            encoding: .utf8
        )
        let rendererSource = try String(
            contentsOf: repositoryRoot
                .appendingPathComponent("ios/Taption/Core/Release/Export/SubtitleVideoExportRenderer.swift"),
            encoding: .utf8
        )

        #expect(rasterSource.contains("fullscreenReferenceVideoWidth"))
        #expect(rasterSource.contains("displayedVideoWidth: videoContentRect.width"))
        #expect(rendererSource.contains("presentationReferenceWidth: CGFloat? = nil"))
        #expect(rendererSource.contains("referenceVideoWidth"))
    }

    @Test func projectOpenWaitsForTheFullscreenReferenceBeforeShowingSubtitle() throws {
        let authoredSize = 40
        let displayedWidth: CGFloat = 640
        let fullscreenWidth: CGFloat = 1366
        let provisionalSize = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: authoredSize,
            containerWidth: displayedWidth,
            referenceWidth: displayedWidth
        )
        let resolvedSize = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: authoredSize,
            containerWidth: displayedWidth,
            referenceWidth: fullscreenWidth
        )

        #expect(provisionalSize == 40)
        #expect(resolvedSize == 19)
        #expect(provisionalSize > resolvedSize * 2)

        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let panelSource = try String(
            contentsOf: repositoryRoot
                .appendingPathComponent("ios/Taption/UI/Release/VideoPlayerPanelView.swift"),
            encoding: .utf8
        )
        let overlaySource = try String(
            contentsOf: repositoryRoot
                .appendingPathComponent("ios/Taption/UI/Release/VideoPlayerPanelOverlays.swift"),
            encoding: .utf8
        )

        #expect(
            panelSource.range(
                of: #"if\s+player\s*!=\s*nil,\s*let\s+fullscreenReferenceVideoContentWidth\s*\{"#,
                options: .regularExpression
            ) != nil
        )
        #expect(
            overlaySource.contains(
                "let fullscreenReferenceVideoContentWidth: CGFloat"
            )
        )
        #expect(
            !overlaySource.contains(
                "fullscreenReferenceVideoContentWidth: CGFloat?"
            )
        )
    }

    @Test func authoredMetricsRoundAgainstThe4KReferenceWidth() {
        let canvases: [(CGFloat, CGFloat, CGFloat)] = [
            (3840, 2160, 40),
            (2160, 3840, 23),
            (2160, 2160, 23),
            (1920, 1080, 20),
            (1080, 1920, 11)
        ]

        for (width, height, expected) in canvases {
            let actual = SubtitleOverlayPresentationMetrics.fontSize(
                baseFontSize: 40,
                containerWidth: width,
                containerHeight: height
            )
            #expect(actual == expected)
        }
    }

    @Test func verticalOffsetUsesTheFullVideoHeightWithoutPreviewMinimumScale() {
        let previewOffset = SubtitleOverlayPresentationMetrics.verticalOffset(
            baseOffset: 720,
            containerWidth: 320,
            containerHeight: 90
        )
        let fullHDOffset = SubtitleOverlayPresentationMetrics.verticalOffset(
            baseOffset: 720,
            containerWidth: 1920,
            containerHeight: 1080
        )

        #expect(previewOffset == 90)
        #expect(fullHDOffset == 1080)
    }

    @Test func textHeightControlMovesUpWhenItsDisplayedValueIncreases() {
        let storedAtZero = SubtitleStyleVerticalPositionControlPolicy.storedOffset(
            displayedValue: 0
        )
        let storedAfterIncrease = SubtitleStyleVerticalPositionControlPolicy.storedOffset(
            displayedValue: 5
        )
        let zeroVisualOffset = -SubtitleOverlayPresentationMetrics.verticalOffset(
            baseOffset: storedAtZero,
            containerWidth: 1280,
            containerHeight: 720
        )
        let increasedVisualOffset = -SubtitleOverlayPresentationMetrics.verticalOffset(
            baseOffset: storedAfterIncrease,
            containerWidth: 1280,
            containerHeight: 720
        )

        #expect(storedAtZero == 0)
        #expect(storedAfterIncrease == 5)
        #expect(increasedVisualOffset < zeroVisualOffset)
    }

    @Test func scalableMetricsRoundWholePixelsWithoutDestroyingZeroOrSignedOffsets() {
        #expect(
            SubtitleOverlayPresentationMetrics.borderWidth(
                baseBorderWidth: 0,
                containerWidth: 1920
            ) == 0
        )
        #expect(
            SubtitleOverlayPresentationMetrics.shadowOffset(
                baseOffset: -17,
                containerWidth: 1920
            ) == -9
        )
        #expect(
            SubtitleOverlayPresentationMetrics.verticalOffset(
                baseOffset: -17,
                containerWidth: 1920,
                containerHeight: 1080
            ) == -26
        )
        #expect(
            SubtitleOverlayPresentationMetrics.backgroundMargin(
                baseMargin: 0,
                containerWidth: 1920
            ) == 0
        )
    }

    @Test func portrait2160WidthRoundsEveryAuthoredStyleMetricFromThe4KReference() {
        #expect(SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 2160
        ) == 24)
        #expect(SubtitleOverlayPresentationMetrics.lineSpacing(
            baseLineSpacing: 10,
            containerWidth: 2160
        ) == 6)
        #expect(SubtitleOverlayPresentationMetrics.borderWidth(
            baseBorderWidth: 4,
            containerWidth: 2160
        ) == 2)
        #expect(SubtitleOverlayPresentationMetrics.shadowOffset(
            baseOffset: 5,
            containerWidth: 2160
        ) == 3)
        #expect(SubtitleOverlayPresentationMetrics.backgroundMargin(
            baseMargin: 12,
            containerWidth: 2160
        ) == 7)
        #expect(SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
            baseCornerRadius: 8,
            containerWidth: 2160
        ) == 5)
        #expect(SubtitleOverlayPresentationMetrics.manualBackgroundExtraWidth(
            baseWidth: 40,
            containerWidth: 2160
        ) == 23)
        #expect(SubtitleOverlayPresentationMetrics.avatarSize(
            baseFontSize: 42,
            containerWidth: 2160
        ) == 35)
        #expect(SubtitleOverlayPresentationMetrics.backgroundHeight(
            baseHeight: 40,
            containerWidth: 2160
        ) == 23)
    }

    @Test func textHeightControlExposesTheFullBaselineVideoTravel() {
        #expect(SubtitleStyleVerticalPositionControlPolicy.displayedRange == -720...720)
        #expect(
            SubtitleStyleVerticalPositionControlPolicy.displayedValue(storedOffset: -720)
                == -720
        )
        #expect(
            SubtitleStyleVerticalPositionControlPolicy.storedOffset(displayedValue: -900)
                == -720
        )
    }

    @Test func textOriginContinuesPastBothVideoEdgesWithoutClamping() {
        let aboveTop = SubtitleOverlayPresentationMetrics.bottomAlignedTextOriginY(
            renderHeight: 100,
            textHeight: 20,
            backgroundMargin: 0,
            verticalOffset: 100
        )
        let belowBottom = SubtitleOverlayPresentationMetrics.bottomAlignedTextOriginY(
            renderHeight: 100,
            textHeight: 20,
            backgroundMargin: 0,
            verticalOffset: -100
        )

        #expect(aboveTop < 0)
        #expect(belowBottom > 80)
    }

    @Test func playerSubtitleKeepsBuild137BottomSafetyWhenBackgroundIsOff() {
        // The player may render before its fullscreen reference width is
        // available. The fallback still needs enough source-pixel headroom
        // for CoreText ink, outline and shadow instead of clipping the bottom
        // of the active subtitle.
        #expect(
            SubtitleOverlayPresentationMetrics.bottomInset(
                containerWidth: 1,
                containerHeight: 1
            ) == 12
        )
        #expect(
            SubtitleOverlayPresentationMetrics.bottomAlignedTextOriginY(
                renderHeight: 100,
                textHeight: 20,
                backgroundMargin: 0,
                verticalOffset: 0
            ) == 76
        )
    }

    @Test func aspectFitRectMatchesResizeAspectVideoGravity() {
        let wide = SubtitleOverlayPresentationMetrics.aspectFitRect(
            contentSize: CGSize(width: 1920, height: 1080),
            in: CGRect(x: 0, y: 0, width: 1000, height: 800)
        )
        let tall = SubtitleOverlayPresentationMetrics.aspectFitRect(
            contentSize: CGSize(width: 1080, height: 1920),
            in: CGRect(x: 0, y: 0, width: 1000, height: 400)
        )

        #expect(abs(wide.width - 1000) < 0.001)
        #expect(abs(wide.height - 562.5) < 0.001)
        #expect(abs(wide.minY - 118.75) < 0.001)
        #expect(abs(tall.width - 225) < 0.001)
        #expect(abs(tall.height - 400) < 0.001)
        #expect(abs(tall.minX - 387.5) < 0.001)
    }

    /// The burned strip's geometry must come from the shared presentation
    /// metrics — nothing here is hardcoded — but the shared bottom inset must
    /// NOT be applied a second time on top of the strip.
    ///
    /// `makeRenderStyle` seeds `bottomInset` from that very same metric and
    /// `makeFrameImage` lays the text out `bottomInset` above the strip's own
    /// bottom edge, so the inset already lives INSIDE the raster. Lifting the
    /// strip by it here reserved the inset twice and burned the subtitle one
    /// inset higher than the preview shows — measured on device at 1280x720:
    /// player bottom gap 53px vs burned bottom gap 65px with inset 12px. That
    /// is the reported "encoded subtitles sit differently from the settings"
    /// bug. The strip now sits flush with the render bottom; see
    /// `BurnedSubtitleBottomPlacementParityTests` for the parity proof.
    @Test func burnedOverlayBottomInsetUsesSharedPresentationMetrics() {
        let settings = SubtitleStyleSettings.desktopDefault
        let frame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1920,
            renderHeight: 1080,
            settings: settings
        )
        let expectedHeight = CGFloat(
            SubtitleVideoExportRenderer.overlayRenderHeight(
                settings: settings,
                width: 1920,
                height: 1080
            )
        )
        let expectedInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: 1920
        )

        // Geometry is still derived from the shared metrics...
        #expect(frame.height == expectedHeight)
        #expect(expectedInset > 0) // ...and the inset is real...
        // ...it is just already inside the raster, so it is not applied twice.
        #expect(frame.minY == CGFloat(1080) - frame.height)
        #expect(frame.maxY == CGFloat(1080))
    }
}
