import CoreGraphics
import TaptionSubtitlePolicy

/// Canonical pixel geometry shared by player preview and subtitle-video export.
///
/// Every style metric is evaluated against `referenceVideoHeight`, the full
/// destination-video height. Legacy callers may still request a compact strip;
/// final subtitle-video export uses `fullCanvas` so its alpha track has the same
/// resolution/aspect and absolute geometry as the configured output canvas.
struct SubtitleOverlayLayoutPlan: Equatable, Sendable {
    nonisolated let renderWidth: Int
    nonisolated let referenceVideoHeight: Int
    nonisolated let renderHeight: Int

    nonisolated var renderSize: CGSize {
        CGSize(width: renderWidth, height: renderHeight)
    }

    nonisolated static func make(
        settings: SubtitleStyleSettings,
        renderWidth: Int,
        sourceVideoWidth: Int?,
        sourceVideoHeight: Int?,
        presentationReferenceWidth: CGFloat? = nil
    ) -> SubtitleOverlayLayoutPlan {
        let safeWidth = safeEvenDimension(renderWidth)
        let referenceHeight = resolvedReferenceVideoHeight(
            renderWidth: safeWidth,
            sourceVideoWidth: sourceVideoWidth,
            sourceVideoHeight: sourceVideoHeight
        )
        let containerWidth = CGFloat(safeWidth)
        let containerHeight = CGFloat(referenceHeight)
        let referenceWidth = presentationReferenceWidth.flatMap {
            $0.isFinite && $0 > 0 ? $0 : nil
        } ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth
        let sharedRenderPlan = SubtitleOverlayPresentationMetrics.renderPlan(
            settings: settings,
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth,
            surface: .subtitleVideo,
            includesSpeakerDecoration: true
        )
        let stripHeight = evenDimension(
            sharedRenderPlan.rasterHeight(
                for: sharedRenderPlan.fontSize * 3.5,
                lineCount: 2
            )
        )

        return SubtitleOverlayLayoutPlan(
            renderWidth: safeWidth,
            referenceVideoHeight: referenceHeight,
            renderHeight: min(referenceHeight, stripHeight)
        )
    }

    nonisolated static func fallback(
        renderWidth: Int,
        renderHeight: Int
    ) -> SubtitleOverlayLayoutPlan {
        let safeWidth = safeEvenDimension(renderWidth)
        let safeRenderHeight = safeEvenDimension(renderHeight)
        let fallbackReferenceHeight = evenDimension(
            max(safeRenderHeight, safeRoundedInt(Double(safeWidth) * 9.0 / 16.0))
        )
        return SubtitleOverlayLayoutPlan(
            renderWidth: safeWidth,
            referenceVideoHeight: fallbackReferenceHeight,
            renderHeight: safeRenderHeight
        )
    }

    nonisolated static func fullCanvas(
        renderWidth: Int,
        renderHeight: Int
    ) -> SubtitleOverlayLayoutPlan {
        let safeWidth = safeEvenDimension(renderWidth)
        let safeHeight = safeEvenDimension(renderHeight)
        return SubtitleOverlayLayoutPlan(
            renderWidth: safeWidth,
            referenceVideoHeight: safeHeight,
            renderHeight: safeHeight
        )
    }

    private nonisolated static func resolvedReferenceVideoHeight(
        renderWidth: Int,
        sourceVideoWidth: Int?,
        sourceVideoHeight: Int?
    ) -> Int {
        let sourceWidth = sourceVideoWidth ?? 0
        let sourceHeight = sourceVideoHeight ?? 0
        let derivedHeight: Double
        if sourceWidth > 0, sourceHeight > 0 {
            derivedHeight = Double(renderWidth) * Double(sourceHeight) / Double(sourceWidth)
        } else {
            derivedHeight = Double(renderWidth) * 9.0 / 16.0
        }
        return evenDimension(safeRoundedInt(derivedHeight))
    }

    private nonisolated static func evenDimension(_ value: Int) -> Int {
        let safeValue = max(2, min(value, Int.max - 1))
        return safeValue.isMultiple(of: 2) ? safeValue : safeValue + 1
    }

    private nonisolated static func safeEvenDimension(_ value: Int) -> Int {
        evenDimension(max(2, value))
    }

    private nonisolated static func safeRoundedInt(_ value: Double) -> Int {
        guard value.isFinite else { return Int.max - 1 }
        let rounded = value.rounded()
        guard rounded < Double(Int.max) else { return Int.max - 1 }
        return max(2, Int(rounded))
    }
}
