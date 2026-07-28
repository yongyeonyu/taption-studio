import CoreGraphics

nonisolated enum TimelineCanvasPixelAlignmentPolicy {
    static func pixelAlignedRect(
        _ rect: CGRect,
        displayScale: CGFloat
    ) -> CGRect {
        guard rect.minX.isFinite,
              rect.minY.isFinite,
              rect.maxX.isFinite,
              rect.maxY.isFinite else {
            return .zero
        }
        let scale = max(displayScale, 1)
        let minimumPixel = 1 / scale
        let minX = pixelAlignedValue(rect.minX, displayScale: scale)
        let minY = pixelAlignedValue(rect.minY, displayScale: scale)
        let maxX = pixelAlignedValue(rect.maxX, displayScale: scale)
        let maxY = pixelAlignedValue(rect.maxY, displayScale: scale)
        return CGRect(
            x: minX,
            y: minY,
            width: max(minimumPixel, maxX - minX),
            height: max(minimumPixel, maxY - minY)
        )
    }

    static func pixelAlignedStrokeCenter(
        _ value: CGFloat,
        lineWidth: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        guard value.isFinite else { return 0 }
        let scale = max(displayScale, 1)
        let resolvedLineWidth = max(1 / scale, lineWidth)
        let alignedLeadingEdge = pixelAlignedValue(
            value - resolvedLineWidth / 2,
            displayScale: scale
        )
        return alignedLeadingEdge + resolvedLineWidth / 2
    }

    static func pixelAlignedValue(
        _ value: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        guard value.isFinite else { return 0 }
        let scale = max(displayScale, 1)
        return (value * scale).rounded() / scale
    }
}
