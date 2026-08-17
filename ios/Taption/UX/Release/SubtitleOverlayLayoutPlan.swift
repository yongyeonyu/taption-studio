import CoreGraphics

/// Canonical pixel geometry shared by player preview and subtitle-video export.
///
/// The exported alpha movie remains a bottom-aligned strip for fast rendering,
/// but every style metric is evaluated against `referenceVideoHeight`, the full
/// destination-video height. Placing the strip at the bottom of a same-width
/// video therefore reproduces the player overlay without a second scale model.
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
        sourceVideoHeight: Int?
    ) -> SubtitleOverlayLayoutPlan {
        let safeWidth = evenDimension(max(2, renderWidth))
        let referenceHeight = resolvedReferenceVideoHeight(
            renderWidth: safeWidth,
            sourceVideoWidth: sourceVideoWidth,
            sourceVideoHeight: sourceVideoHeight
        )
        let containerWidth = CGFloat(safeWidth)
        let containerHeight = CGFloat(referenceHeight)
        let contentHeight = SubtitleOverlayPresentationMetrics.overlayRenderHeight(
            settings: settings.normalized,
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
        let bottomInset = SubtitleOverlayPresentationMetrics.bottomInset(
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
        let borderSafety = SubtitleOverlayPresentationMetrics.borderWidth(
            baseBorderWidth: settings.normalized.borderWidth,
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
        let shadowSafety = max(
            abs(
                SubtitleOverlayPresentationMetrics.shadowOffset(
                    baseOffset: settings.normalized.shadowOffsetX,
                    containerWidth: containerWidth,
                    containerHeight: containerHeight
                )
            ),
            abs(
                SubtitleOverlayPresentationMetrics.shadowOffset(
                    baseOffset: settings.normalized.shadowOffsetY,
                    containerWidth: containerWidth,
                    containerHeight: containerHeight
                )
            )
        )
        let backgroundExtraHeight = settings.normalized.isBackgroundEnabled
            ? SubtitleOverlayPresentationMetrics.backgroundHeight(
                baseHeight: settings.normalized.backgroundHeight,
                containerWidth: containerWidth,
                containerHeight: containerHeight
            )
            : 0
        let stripHeight = evenDimension(
            max(
                64,
                contentHeight + Int(ceil(bottomInset + borderSafety + shadowSafety + backgroundExtraHeight))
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
        let safeWidth = evenDimension(max(2, renderWidth))
        let safeRenderHeight = evenDimension(max(2, renderHeight))
        let fallbackReferenceHeight = evenDimension(
            max(safeRenderHeight, Int((Double(safeWidth) * 9.0 / 16.0).rounded()))
        )
        return SubtitleOverlayLayoutPlan(
            renderWidth: safeWidth,
            referenceVideoHeight: fallbackReferenceHeight,
            renderHeight: safeRenderHeight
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
        return evenDimension(max(2, Int(derivedHeight.rounded())))
    }

    private nonisolated static func evenDimension(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value + 1
    }
}
