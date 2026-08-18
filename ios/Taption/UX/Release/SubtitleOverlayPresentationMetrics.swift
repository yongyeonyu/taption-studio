import CoreGraphics
import TaptionSubtitlePolicy

enum SubtitleOverlayPresentationMetrics {
    /// Authored values are SwiftUI/Xcode points at 100% fullscreen on the
    /// 4K 16:9 reference canvas. Every other canvas is resolved from its
    /// horizontal width; height never applies a second aspect-ratio scale.
    nonisolated static let referenceVideoWidth: CGFloat = 3840
    nonisolated static let referenceVideoHeight: CGFloat = 2160

    /// Resolve a scalable authored measurement to a whole physical pixel.
    /// The minimum is explicit so signed offsets and zero-sized decorations
    /// keep their original sign/zero instead of being coerced to one pixel.
    nonisolated static func roundedPixel(
        _ value: CGFloat,
        minimum: CGFloat? = nil
    ) -> CGFloat {
        guard value.isFinite else { return minimum ?? 0 }
        let rounded = value.rounded()
        return minimum.map { max($0, rounded) } ?? rounded
    }

    nonisolated static func widthScale(
        for containerWidth: CGFloat,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        guard containerWidth.isFinite,
              containerWidth > 0,
              referenceWidth.isFinite,
              referenceWidth > 0 else { return 1 }
        return containerWidth / referenceWidth
    }

    nonisolated static func heightScale(for containerHeight: CGFloat) -> CGFloat {
        guard containerHeight.isFinite, containerHeight > 0 else { return 1 }
        return containerHeight / referenceVideoHeight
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
        guard bounds.width.isFinite,
              bounds.height.isFinite,
              bounds.width > 0,
              bounds.height > 0 else {
            return .zero
        }
        guard contentSize.width.isFinite,
              contentSize.height.isFinite,
              contentSize.width > 0,
              contentSize.height > 0 else {
            return bounds
        }
        let scale = min(bounds.width / contentSize.width, bounds.height / contentSize.height)
        let fittedSize = CGSize(
            width: contentSize.width * scale,
            height: contentSize.height * scale
        )
        return CGRect(
            x: bounds.midX - fittedSize.width / 2,
            y: bounds.midY - fittedSize.height / 2,
            width: fittedSize.width,
            height: fittedSize.height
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
        roundedPixel(
            26 * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            ),
            minimum: 1
        )
    }

    nonisolated static func textHorizontalMargin(
        containerWidth: CGFloat,
        containerHeight _: CGFloat? = nil
    ) -> CGFloat {
        max(0, (0.04 * containerWidth).rounded())
    }

    nonisolated static func bottomAlignedTextOriginY(
        renderHeight: CGFloat,
        textHeight: CGFloat,
        backgroundMargin: CGFloat,
        verticalOffset: CGFloat
    ) -> CGFloat {
        // CoreText ink (especially Korean descenders and an outline) can
        // extend beyond its suggested frame height by a few pixels. Preserve
        // the build-137 four-pixel clear strip at the video edge.
        let marginY = max(4, roundedPixel(backgroundMargin / 2))
        let restingY = renderHeight - textHeight - marginY
        // Positive values move toward the top of the video. Do not clamp the
        // origin to the render bounds: the style control must keep moving the
        // subtitle after it crosses either edge so it can leave the frame.
        return restingY - verticalOffset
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
            style: SubtitleRenderStyle(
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
            ),
            canvas: renderCanvas(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            ),
            surface: surface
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
            width: safeDimension(containerWidth),
            height: safeDimension(containerHeight),
            referenceWidth: safeDimension(referenceWidth),
            referenceHeight: safeDimension(referenceVideoHeight)
        )
    }

    nonisolated private static func safeDimension(_ value: CGFloat) -> Int {
        guard value.isFinite else { return 2 }
        let rounded = max(2, value.rounded())
        guard rounded < CGFloat(Int.max) else { return Int.max - 1 }
        return Int(rounded)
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

    nonisolated private static func even(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value + 1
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
