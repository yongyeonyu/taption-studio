import CoreGraphics

enum SubtitleOverlayPresentationMetrics {
    nonisolated static func widthScale(for containerWidth: CGFloat) -> CGFloat {
        let baselineWidth: CGFloat = 1280
        guard containerWidth.isFinite, containerWidth > 0 else { return 1 }
        return max(0.24, containerWidth / baselineWidth)
    }

    nonisolated static func fontSize(baseFontSize: Int, containerWidth: CGFloat) -> CGFloat {
        max(12, CGFloat(baseFontSize) * widthScale(for: containerWidth))
    }

    nonisolated static func lineSpacing(baseLineSpacing: Int, containerWidth: CGFloat) -> CGFloat {
        CGFloat(baseLineSpacing) * widthScale(for: containerWidth)
    }

    nonisolated static func borderWidth(baseBorderWidth: Int, containerWidth: CGFloat) -> CGFloat {
        CGFloat(baseBorderWidth) * widthScale(for: containerWidth)
    }

    nonisolated static func shadowOffset(baseOffset: Int, containerWidth: CGFloat) -> CGFloat {
        CGFloat(baseOffset) * widthScale(for: containerWidth)
    }

    nonisolated static func verticalOffset(
        baseOffset: Int,
        containerWidth: CGFloat,
        containerHeight: CGFloat
    ) -> CGFloat {
        let heightBaseline: CGFloat = 720
        let heightScale = max(0.24, containerHeight / heightBaseline)
        return CGFloat(baseOffset) * heightScale
    }

    nonisolated static func backgroundMargin(baseMargin: Int, containerWidth: CGFloat) -> CGFloat {
        CGFloat(baseMargin) * widthScale(for: containerWidth)
    }

    nonisolated static func backgroundCornerRadius(baseCornerRadius: Int, containerWidth: CGFloat) -> CGFloat {
        CGFloat(baseCornerRadius) * widthScale(for: containerWidth)
    }

    nonisolated static func manualBackgroundExtraWidth(baseWidth: Int, containerWidth: CGFloat) -> CGFloat {
        CGFloat(baseWidth) * widthScale(for: containerWidth)
    }

    nonisolated static func overlayRenderHeight(settings: SubtitleStyleSettings, containerWidth: CGFloat) -> Int {
        let scaledFontSize = fontSize(
            baseFontSize: settings.normalized.fontSize,
            containerWidth: containerWidth
        )
        return even(max(64, Int((scaledFontSize * 3.5).rounded())))
    }

    nonisolated static func bottomInset(containerWidth: CGFloat) -> CGFloat {
        max(12, 26 * widthScale(for: containerWidth))
    }

    nonisolated static func outerHorizontalInset(containerWidth: CGFloat) -> CGFloat {
        max(12, containerWidth * 0.04)
    }

    nonisolated static func textHorizontalMargin(containerWidth: CGFloat) -> CGFloat {
        containerWidth * 0.04
    }

    nonisolated static func bottomAlignedTextOriginY(
        renderHeight: CGFloat,
        textHeight: CGFloat,
        backgroundMargin: CGFloat,
        verticalOffset: CGFloat
    ) -> CGFloat {
        let marginY = max(4, backgroundMargin / 2)
        let restingY = renderHeight - textHeight - marginY
        let shiftedY = restingY - verticalOffset
        return max(0, min(shiftedY, max(0, renderHeight - textHeight)))
    }

    nonisolated private static func even(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value + 1
    }
}
