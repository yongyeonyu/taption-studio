import CoreGraphics
import TaptionSubtitlePolicy

/// App-facing spelling retained while the canonical frame arithmetic lives in
/// TaptionSubtitlePolicy.
typealias SubtitleOverlayLayoutPlan = PackagedSubtitleOverlayLayoutPlan

extension PackagedSubtitleOverlayLayoutPlan {
    nonisolated static func make(
        settings: SubtitleStyleSettings,
        renderWidth: Int,
        sourceVideoWidth: Int?,
        sourceVideoHeight: Int?,
        presentationReferenceWidth: CGFloat? = nil
    ) -> Self {
        PackagedSubtitleOverlayLayoutPlan.make(
            style: SubtitleOverlayPresentationMetrics.renderStyle(
                settings: settings,
                includesSpeakerDecoration: true
            ),
            renderWidth: renderWidth,
            sourceVideoWidth: sourceVideoWidth,
            sourceVideoHeight: sourceVideoHeight,
            presentationReferenceWidth: presentationReferenceWidth.flatMap {
                $0.isFinite && $0 > 0 ? $0 : nil
            } ?? SubtitlePresentationGeometry.referenceVideoWidth
        )
    }
}
