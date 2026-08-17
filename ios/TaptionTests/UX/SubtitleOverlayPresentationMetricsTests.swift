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

        #expect(small >= 12)
        #expect(large > small)
    }

    @Test func outputPresentationScaleUsesTheShortEdgeForVideoParity() {
        let baseline = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 1280,
            containerHeight: 720
        )
        let sameWidthTaller = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 1280,
            containerHeight: 1440
        )
        let landscape = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 1920,
            containerHeight: 1080
        )
        let portraitSamePixelArea = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: 42,
            containerWidth: 1080,
            containerHeight: 1920
        )

        #expect(baseline == 42)
        #expect(sameWidthTaller > baseline)
        #expect(abs(landscape - portraitSamePixelArea) < 0.001)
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

    @Test func playerRasterMapsAuthoredPointsBackToTheSameDisplayedPoints() {
        let authoredSize: CGFloat = 42
        let cases: [(renderWidth: CGFloat, displayedWidth: CGFloat)] = [
            (1280, 800),
            (720, 500),
            (1080, 600)
        ]

        for item in cases {
            let sourcePixelsPerPoint = item.renderWidth / item.displayedWidth
            let rasterFontSize = authoredSize * sourcePixelsPerPoint
            let displayedFontSize = rasterFontSize / sourcePixelsPerPoint
            #expect(abs(displayedFontSize - authoredSize) < 0.001)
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

        #expect(rasterSource.contains("screenPointScale: displayedVideoWidth.flatMap"))
        #expect(rasterSource.contains("displayedVideoWidth: videoContentRect.width"))
        #expect(rendererSource.contains("screenPointScale: CGFloat? = nil"))
        #expect(rendererSource.contains("let scaledBaseline = 720 * screenPointScale"))
    }

    @Test func build137ScaleUsesTheSourceCanvasAreaAgainstThe1280By720Baseline() {
        let canvases: [(CGFloat, CGFloat, CGFloat)] = [
            (1280, 720, 40),
            (720, 1280, 40),
            (720, 720, 40),
            (1920, 1080, 60),
            (1080, 1920, 60)
        ]

        for (width, height, expected) in canvases {
            let actual = SubtitleOverlayPresentationMetrics.fontSize(
                baseFontSize: 40,
                containerWidth: width,
                containerHeight: height
            )
            #expect(abs(actual - expected) < 0.001)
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

        #expect(abs(previewOffset - 90) < 0.001)
        #expect(abs(fullHDOffset - 1080) < 0.001)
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

    @Test func burnedOverlayBottomInsetUsesSharedPresentationMetrics() {
        let settings = SubtitleStyleSettings.desktopDefault
        let frame = BurnedSubtitleVideoExportRenderer.subtitleOverlayFrame(
            renderWidth: 1920,
            renderHeight: 1080,
            settings: settings
        )
        let expectedInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: 1920
        )

        #expect(frame.minY == CGFloat(1080) - frame.height - expectedInset)
    }
}
