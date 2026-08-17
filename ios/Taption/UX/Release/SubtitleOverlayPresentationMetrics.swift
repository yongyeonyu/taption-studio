import CoreGraphics

enum SubtitleOverlayPresentationMetrics {
    private nonisolated static let baselineWidth: CGFloat = 1280
    private nonisolated static let baselineHeight: CGFloat = 720

    nonisolated static func widthScale(for containerWidth: CGFloat) -> CGFloat {
        guard containerWidth.isFinite, containerWidth > 0 else { return 1 }
        return max(0.24, containerWidth / baselineWidth)
    }

    nonisolated static func heightScale(for containerHeight: CGFloat) -> CGFloat {
        guard containerHeight.isFinite, containerHeight > 0 else { return 1 }
        return max(0.24, containerHeight / baselineHeight)
    }

    nonisolated static func presentationScale(
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        guard let containerHeight else {
            return widthScale(for: containerWidth)
        }
        guard containerWidth.isFinite,
              containerHeight.isFinite,
              containerWidth > 0,
              containerHeight > 0 else {
            return 1
        }
        // Authored subtitle dimensions are resolution-scaled from a 720px
        // short edge. Aspect-ratio changes alone never change the value.
        return max(0.24, min(containerWidth, containerHeight) / baselineHeight)
    }

    nonisolated static func screenPointFontSize(baseFontSize: Int) -> CGFloat {
        max(1, CGFloat(baseFontSize))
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
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        max(
            1.0,
            CGFloat(baseFontSize) * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight
            )
        )
    }

    nonisolated static func lineSpacing(
        baseLineSpacing: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        CGFloat(baseLineSpacing) * presentationScale(
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
    }

    nonisolated static func borderWidth(
        baseBorderWidth: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        CGFloat(baseBorderWidth) * presentationScale(
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
    }

    nonisolated static func shadowOffset(
        baseOffset: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        CGFloat(baseOffset) * presentationScale(
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
    }

    nonisolated static func verticalOffset(
        baseOffset: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat
    ) -> CGFloat {
        guard containerHeight.isFinite, containerHeight > 0 else {
            return CGFloat(baseOffset)
        }
        return CGFloat(baseOffset) * (containerHeight / baselineHeight)
    }

    nonisolated static func backgroundMargin(
        baseMargin: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        CGFloat(baseMargin) * presentationScale(
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
    }

    nonisolated static func backgroundCornerRadius(
        baseCornerRadius: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        CGFloat(baseCornerRadius) * presentationScale(
            containerWidth: containerWidth,
            containerHeight: containerHeight
        )
    }

    nonisolated static func manualBackgroundExtraWidth(
        baseWidth: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        CGFloat(baseWidth) * presentationScale(
            containerWidth: containerWidth,
            containerHeight: containerHeight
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
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        max(
            12,
            26 * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight
            )
        )
    }

    nonisolated static func outerHorizontalInset(
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        max(
            12,
            26 * presentationScale(
                containerWidth: containerWidth,
                containerHeight: containerHeight
            )
        )
    }

    nonisolated static func textHorizontalMargin(
        containerWidth: CGFloat,
        containerHeight: CGFloat? = nil
    ) -> CGFloat {
        max(
            0,
            0.04 * containerWidth * min(
                1.0,
                presentationScale(
                    containerWidth: containerWidth,
                    containerHeight: containerHeight
                ) / max(widthScale(for: containerWidth), 0.001)
            )
        )
    }

    nonisolated static func bottomAlignedTextOriginY(
        renderHeight: CGFloat,
        textHeight: CGFloat,
        backgroundMargin: CGFloat,
        verticalOffset: CGFloat
    ) -> CGFloat {
        let marginY = max(4, backgroundMargin / 2)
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
