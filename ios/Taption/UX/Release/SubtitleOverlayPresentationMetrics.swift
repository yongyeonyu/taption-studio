import CoreGraphics
import TaptionSubtitlePolicy

enum SubtitleOverlayPresentationMetrics {
    /// Authored values are SwiftUI/Xcode points at 100% fullscreen on the
    /// 4K 16:9 reference canvas. Every other canvas is resolved from its
    /// horizontal width; height never applies a second aspect-ratio scale.
    nonisolated static let referenceVideoWidth = SubtitlePresentationGeometry
        .referenceVideoWidth
    nonisolated static let referenceVideoHeight = SubtitlePresentationGeometry
        .referenceVideoHeight

    /// Resolve a scalable authored measurement to a whole physical pixel.
    /// The minimum is explicit so signed offsets and zero-sized decorations
    /// keep their original sign/zero instead of being coerced to one pixel.
    nonisolated static func roundedPixel(
        _ value: CGFloat,
        minimum: CGFloat? = nil
    ) -> CGFloat {
        SubtitlePresentationGeometry.roundedPixel(value, minimum: minimum)
    }

    nonisolated static func widthScale(
        for containerWidth: CGFloat,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        SubtitlePresentationGeometry.widthScale(
            for: containerWidth,
            referenceWidth: referenceWidth
        )
    }

    nonisolated static func heightScale(for containerHeight: CGFloat) -> CGFloat {
        SubtitlePresentationGeometry.heightScale(for: containerHeight)
    }

    nonisolated static func presentationScale(
        containerWidth: CGFloat,
        containerHeight _: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        widthScale(for: containerWidth, referenceWidth: referenceWidth)
    }

    nonisolated static func screenPointFontSize(baseFontSize: Int) -> CGFloat {
        roundedPixel(CGFloat(baseFontSize), minimum: 1)
    }

    nonisolated static func aspectFitRect(
        contentSize: CGSize,
        in bounds: CGRect
    ) -> CGRect {
        SubtitlePresentationGeometry.aspectFitRect(
            contentSize: contentSize,
            in: bounds
        )
    }

    nonisolated static func fontSize(
        baseFontSize: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(fontSize: baseFontSize),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).fontSize
    }

    nonisolated static func lineSpacing(
        baseLineSpacing: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(fontSize: 1, lineSpacing: baseLineSpacing),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).lineSpacing
    }

    nonisolated static func borderWidth(
        baseBorderWidth: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(fontSize: 1, borderWidth: baseBorderWidth),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).borderWidth
    }

    nonisolated static func shadowOffset(
        baseOffset: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(fontSize: 1, shadowOffsetX: baseOffset),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).shadowOffset.width
    }

    nonisolated static func verticalOffset(
        baseOffset: Int,
        containerWidth _: CGFloat,
        containerHeight: CGFloat,
        referenceWidth _: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(fontSize: 1, verticalOffset: baseOffset),
            containerWidth: 2,
            containerHeight: containerHeight,
            referenceWidth: 2
        ).verticalOffset
    }

    nonisolated static func backgroundMargin(
        baseMargin: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(fontSize: 1, backgroundMargin: baseMargin),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).backgroundMargin
    }

    nonisolated static func backgroundHeight(
        baseHeight: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(
                fontSize: 1,
                backgroundEnabled: true,
                backgroundHeight: baseHeight
            ),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).backgroundHeight
    }

    nonisolated static func backgroundCornerRadius(
        baseCornerRadius: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(
                fontSize: 1,
                backgroundEnabled: true,
                backgroundCornerRadius: baseCornerRadius
            ),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).backgroundCornerRadius
    }

    nonisolated static func manualBackgroundExtraWidth(
        baseWidth: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(
                fontSize: 1,
                backgroundEnabled: true,
                backgroundExtraWidth: baseWidth,
                backgroundWidthMode: .manual
            ),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).backgroundExtraWidth
    }

    nonisolated static func avatarSize(
        baseFontSize: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(
                fontSize: baseFontSize,
                exportedSpeakerDecoration: true,
                avatarSize: Int((CGFloat(baseFontSize) * 1.48).rounded())
            ),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).avatarSize
    }

    nonisolated static func overlayRenderHeight(
        settings: SubtitleStyleSettings,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> Int {
        let plan = renderPlan(
            settings: settings,
            containerWidth: containerWidth,
            containerHeight: containerHeight ?? referenceVideoHeight,
            referenceWidth: referenceWidth,
            surface: .subtitleVideo,
            includesSpeakerDecoration: true
        )
        return plan.rasterHeight(for: plan.fontSize * 3.5, lineCount: 2)
    }

    nonisolated static func bottomInset(
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        metricPlan(
            style: SubtitleRenderStyle(fontSize: 1),
            containerWidth: containerWidth,
            containerHeight: containerHeight,
            referenceWidth: referenceWidth
        ).bottomRasterMargin
    }

    nonisolated static func outerHorizontalInset(
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        SubtitlePresentationGeometry.outerHorizontalInset(
            containerWidth: containerWidth,
            referenceWidth: referenceWidth
        )
    }

    nonisolated static func textHorizontalMargin(
        containerWidth: CGFloat,
        containerHeight _: CGFloat? = nil
    ) -> CGFloat {
        SubtitlePresentationGeometry.textHorizontalMargin(
            containerWidth: containerWidth
        )
    }

    nonisolated static func bottomAlignedTextOriginY(
        renderHeight: CGFloat,
        textHeight: CGFloat,
        backgroundMargin: CGFloat,
        verticalOffset: CGFloat
    ) -> CGFloat {
        SubtitlePresentationGeometry.bottomAlignedTextOriginY(
            renderHeight: renderHeight,
            textHeight: textHeight,
            backgroundMargin: backgroundMargin,
            verticalOffset: verticalOffset
        )
    }

    nonisolated static func renderPlan(
        settings: SubtitleStyleSettings,
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        referenceWidth: CGFloat = referenceVideoWidth,
        surface: SubtitleRenderSurface,
        includesSpeakerDecoration: Bool
    ) -> SubtitleRenderPlan {
        let normalized = settings.normalized
        let topRasterMargin = max(
            32,
            normalized.borderWidth * 2
                + (normalized.isShadowEnabled ? abs(normalized.shadowOffsetY) : 0)
                + 8
        )
        return SubtitleRenderPlan(
            style: renderStyle(
                settings: normalized,
                includesSpeakerDecoration: includesSpeakerDecoration,
                topRasterMargin: topRasterMargin
            ),
            canvas: renderCanvas(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            ),
            surface: surface
        )
    }

    nonisolated static func renderStyle(
        settings: SubtitleStyleSettings,
        includesSpeakerDecoration: Bool
    ) -> SubtitleRenderStyle {
        let normalized = settings.normalized
        let topRasterMargin = max(
            32,
            normalized.borderWidth * 2
                + (normalized.isShadowEnabled ? abs(normalized.shadowOffsetY) : 0)
                + 8
        )
        return renderStyle(
            settings: normalized,
            includesSpeakerDecoration: includesSpeakerDecoration,
            topRasterMargin: topRasterMargin
        )
    }

    private nonisolated static func renderStyle(
        settings normalized: SubtitleStyleSettings,
        includesSpeakerDecoration: Bool,
        topRasterMargin: Int
    ) -> SubtitleRenderStyle {
        SubtitleRenderStyle(
            fontSize: normalized.fontSize,
            lineSpacing: normalized.lineSpacing,
            borderWidth: normalized.borderWidth,
            shadowOffsetX: normalized.isShadowEnabled ? normalized.shadowOffsetX : 0,
            shadowOffsetY: normalized.isShadowEnabled ? normalized.shadowOffsetY : 0,
            verticalOffset: normalized.verticalOffset,
            alignment: renderAlignment(normalized.alignment),
            backgroundEnabled: normalized.isBackgroundEnabled,
            backgroundMargin: normalized.backgroundMargin,
            backgroundHeight: normalized.backgroundHeight,
            backgroundCornerRadius: normalized.backgroundCornerRadius,
            backgroundExtraWidth: normalized.backgroundWidth,
            backgroundWidthMode: normalized.backgroundWidthMode == .fit ? .fit : .manual,
            exportedSpeakerDecoration: includesSpeakerDecoration,
            avatarSize: Int((CGFloat(normalized.fontSize) * 1.48).rounded()),
            topRasterMargin: topRasterMargin
        )
    }

    nonisolated private static func metricPlan(
        style: SubtitleRenderStyle,
        containerWidth: CGFloat,
        containerHeight: CGFloat?,
        referenceWidth: CGFloat
    ) -> SubtitleRenderPlan {
        SubtitleRenderPlan(
            style: style,
            canvas: renderCanvas(
                containerWidth: containerWidth,
                containerHeight: containerHeight ?? referenceVideoHeight,
                referenceWidth: referenceWidth
            ),
            surface: .player
        )
    }

    nonisolated private static func renderCanvas(
        containerWidth: CGFloat,
        containerHeight: CGFloat,
        referenceWidth: CGFloat
    ) -> SubtitleRenderCanvas {
        SubtitleRenderCanvas(
            width: SubtitlePresentationGeometry.safeDimension(containerWidth),
            height: SubtitlePresentationGeometry.safeDimension(containerHeight),
            referenceWidth: SubtitlePresentationGeometry.safeDimension(referenceWidth),
            referenceHeight: SubtitlePresentationGeometry.safeDimension(referenceVideoHeight)
        )
    }

    nonisolated private static func renderAlignment(
        _ alignment: SubtitleStyleAlignment
    ) -> SubtitleRenderAlignment {
        switch alignment {
        case .left: .left
        case .center: .center
        case .right: .right
        }
    }
}

enum SubtitleStyleVerticalPositionControlPolicy {
    nonisolated static let displayedRange = SubtitleStyleSettings.supportedVerticalOffsetRange

    /// Persisted offsets and the visible control both use positive-up video
    /// coordinates: increasing the displayed value moves text toward the top.
    nonisolated static func displayedValue(storedOffset: Int) -> Int {
        clamped(storedOffset)
    }

    nonisolated static func storedOffset(displayedValue: Int) -> Int {
        clamped(displayedValue)
    }

    private nonisolated static func clamped(_ value: Int) -> Int {
        min(displayedRange.upperBound, max(displayedRange.lowerBound, value))
    }
}
