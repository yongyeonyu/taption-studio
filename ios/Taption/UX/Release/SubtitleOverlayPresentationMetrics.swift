import CoreGraphics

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
        roundedPixel(
            CGFloat(baseFontSize) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            ),
            minimum: 1
        )
    }

    nonisolated static func lineSpacing(
        baseLineSpacing: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseLineSpacing) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        )
    }

    nonisolated static func borderWidth(
        baseBorderWidth: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseBorderWidth) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        )
    }

    nonisolated static func shadowOffset(
        baseOffset: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseOffset) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        )
    }

    nonisolated static func verticalOffset(
        baseOffset: Int,
        containerWidth _: CGFloat,
        containerHeight: CGFloat,
        referenceWidth _: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        guard containerHeight.isFinite, containerHeight > 0 else {
            return CGFloat(baseOffset)
        }
        // Position is a fraction of the video height, not a glyph metric.
        // Preserve the existing full-range travel contract while rounding the
        // resolved output position to a physical pixel.
        return roundedPixel(CGFloat(baseOffset) * (containerHeight / 720))
    }

    nonisolated static func backgroundMargin(
        baseMargin: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseMargin) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        )
    }

    nonisolated static func backgroundHeight(
        baseHeight: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseHeight) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        )
    }

    nonisolated static func backgroundCornerRadius(
        baseCornerRadius: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseCornerRadius) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        )
    }

    nonisolated static func manualBackgroundExtraWidth(
        baseWidth: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseWidth) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            )
        )
    }

    nonisolated static func avatarSize(
        baseFontSize: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil,
        referenceWidth: CGFloat = referenceVideoWidth
    ) -> CGFloat {
        roundedPixel(
            CGFloat(baseFontSize) * 1.48 * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight,
                referenceWidth: referenceWidth
            ),
            minimum: 1
        )
    }

    nonisolated static func overlayRenderHeight(
        settings: SubtitleStyleSettings,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> Int {
        let scaledFontSize = fontSize(
            baseFontSize: settings.normalized.fontSize,
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
        let baseHeight = scaledFontSize * 3.5
        let offsetValue = verticalOffset(
            baseOffset: max(0, settings.normalized.verticalOffset),
            containerWidth: containerWidth,
            containerHeight: containerHeight ?? baseHeight
        )
        return even(max(64, Int((baseHeight + offsetValue).rounded())))
    }

    nonisolated static func bottomInset(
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
            // Keep the build-137 safety floor when the player has not yet
            // published its fullscreen reference width. Without it the
            // source-pixel raster can place the final glyph row directly on
            // the video edge and the displayed subtitle is clipped.
            minimum: 12
        )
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
