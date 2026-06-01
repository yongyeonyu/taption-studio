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
