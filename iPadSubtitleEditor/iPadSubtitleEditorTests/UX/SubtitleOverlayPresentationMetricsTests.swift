import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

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

    @Test func presentationScaleUsesBothWidthAndHeightForVideoParity() {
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
