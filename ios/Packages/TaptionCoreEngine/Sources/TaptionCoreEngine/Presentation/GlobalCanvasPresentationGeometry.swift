import CoreGraphics

/// Frame-exact geometry shared by the global overview viewport and playhead.
public enum GlobalCanvasPresentationGeometry {
    public static let viewportBoxLineWidth: CGFloat = 2
    public static let playheadLineWidth: CGFloat = 1.5
    public static let minimumViewportBoxWidth: CGFloat = 2

    public struct ViewportBox: Equatable, Sendable {
        public let pathRect: CGRect
        public let paintedMinX: CGFloat
        public let paintedMaxX: CGFloat
        public let baseMinX: CGFloat
        public let baseMaxX: CGFloat
        public let isMinimumWidthClamped: Bool

        public init(
            pathRect: CGRect,
            paintedMinX: CGFloat,
            paintedMaxX: CGFloat,
            baseMinX: CGFloat,
            baseMaxX: CGFloat,
            isMinimumWidthClamped: Bool
        ) {
            self.pathRect = pathRect
            self.paintedMinX = paintedMinX
            self.paintedMaxX = paintedMaxX
            self.baseMinX = baseMinX
            self.baseMaxX = baseMaxX
            self.isMinimumWidthClamped = isMinimumWidthClamped
        }
    }

    public static func x(
        forFrame frame: Int,
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> CGFloat {
        transform(canvasWidth: canvasWidth, totalFrames: totalFrames)
            .contentX(forFrame: frame)
    }

    public static func frame(
        atCanvasX x: CGFloat,
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        transform(canvasWidth: canvasWidth, totalFrames: totalFrames)
            .contentFrame(atContentX: x)
    }

    public static func unitPosition(
        forFrame frame: Int,
        totalFrames: Int
    ) -> Double {
        transform(canvasWidth: 1, totalFrames: totalFrames)
            .normalizedPosition(forFrame: frame)
    }

    public static func frame(
        atUnitPosition position: Double,
        totalFrames: Int
    ) -> Int {
        transform(canvasWidth: 1, totalFrames: totalFrames)
            .contentFrame(atContentX: CGFloat(position))
    }

    public static func playheadX(
        playheadFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> CGFloat {
        canvasBounds.minX + x(
            forFrame: playheadFrame,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
    }

    public static func viewportBox(
        startFrame: Int,
        endFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> ViewportBox {
        let baseMinX = canvasBounds.minX + x(
            forFrame: startFrame,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        let baseMaxX = max(
            baseMinX,
            canvasBounds.minX + x(
                forFrame: endFrame,
                canvasWidth: canvasBounds.width,
                totalFrames: totalFrames
            )
        )
        let baseWidth = baseMaxX - baseMinX
        let clampedWidth = min(
            max(minimumViewportBoxWidth, baseWidth),
            max(0, canvasBounds.width)
        )
        let strokeInset = viewportBoxLineWidth / 2
        let insetsStroke = clampedWidth > viewportBoxLineWidth * 2
        let edgeOutset = insetsStroke ? 0 : min(
            strokeInset,
            max(0, (canvasBounds.width - clampedWidth) / 2)
        )
        let minimumOriginX = canvasBounds.minX + edgeOutset
        let maximumOriginX = max(
            minimumOriginX,
            canvasBounds.maxX - clampedWidth - edgeOutset
        )
        let clampedOriginX = min(
            max(minimumOriginX, baseMinX),
            maximumOriginX
        )
        var rect = CGRect(
            x: clampedOriginX,
            y: canvasBounds.minY + 2,
            width: clampedWidth,
            height: max(1, canvasBounds.height - 5)
        )
        if insetsStroke {
            rect = rect.insetBy(dx: strokeInset, dy: 0).intersection(canvasBounds)
        }
        let paintedOutset = insetsStroke ? strokeInset : edgeOutset
        return ViewportBox(
            pathRect: rect,
            paintedMinX: rect.minX - paintedOutset,
            paintedMaxX: rect.maxX + paintedOutset,
            baseMinX: baseMinX,
            baseMaxX: baseMaxX,
            isMinimumWidthClamped: clampedWidth > baseWidth
        )
    }

    public static func playheadDeltaFrames(
        drawnX: CGFloat,
        playheadFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> Int {
        let recovered = frame(
            atCanvasX: drawnX - canvasBounds.minX,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        return recovered - FrameTimeQuantizer.clampedFrame(
            playheadFrame,
            totalFrames: max(1, totalFrames)
        )
    }

    public static func viewportBoxDeltaFrames(
        box: ViewportBox,
        startFrame: Int,
        endFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> Int {
        let recoveredStart = frame(
            atCanvasX: box.paintedMinX - canvasBounds.minX,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        let recoveredEnd = frame(
            atCanvasX: box.paintedMaxX - canvasBounds.minX,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        let clampedStart = FrameTimeQuantizer.clampedFrame(
            startFrame,
            totalFrames: max(1, totalFrames)
        )
        let clampedEnd = FrameTimeQuantizer.clampedFrame(
            endFrame,
            totalFrames: max(1, totalFrames)
        )
        return max(
            abs(recoveredStart - clampedStart),
            abs(recoveredEnd - clampedEnd)
        )
    }

    private static func transform(
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> PackagedTimelineFrameXTransform {
        PackagedTimelineFrameXTransform(
            contentWidth: max(0, canvasWidth),
            totalFrames: max(1, totalFrames)
        )
    }
}

/// Geometry-only marker hit test. The app retains marker identity lookup.
public enum GlobalCanvasMarkerHitPolicy {
    public static let horizontalHitRadius: CGFloat = 18

    public static func markerBandHeight(canvasHeight: CGFloat) -> CGFloat {
        max(12, min(18, canvasHeight * 0.3))
    }

    public static func nearestMarkerFrame(
        at location: CGPoint,
        canvasSize: CGSize,
        totalFrames: Int,
        markerFrames: [Int]
    ) -> Int? {
        guard canvasSize.width > 0,
              totalFrames > 0,
              location.y <= markerBandHeight(canvasHeight: canvasSize.height) + 3
        else {
            return nil
        }
        let transform = PackagedTimelineFrameXTransform(
            contentWidth: canvasSize.width,
            totalFrames: totalFrames
        )
        let eligible = markerFrames.filter { $0 >= 0 && $0 <= totalFrames }
        guard let nearest = eligible.min(by: {
            abs(transform.contentX(forFrame: $0) - location.x)
                < abs(transform.contentX(forFrame: $1) - location.x)
        }) else {
            return nil
        }
        let markerX = transform.contentX(forFrame: nearest)
        return abs(markerX - location.x) <= horizontalHitRadius ? nearest : nil
    }
}

/// Rate limit for healthy and violating frame-sync diagnostics.
public enum GlobalCanvasFrameSyncDiagnosticPolicy {
    public static let healthySampleInterval: Double = 1
    public static let violationSampleInterval: Double = 0.25

    public static func shouldLog(
        isViolation: Bool,
        now: Double,
        lastLoggedAt: Double?
    ) -> Bool {
        guard let lastLoggedAt else { return true }
        let interval = isViolation
            ? violationSampleInterval
            : healthySampleInterval
        return now - lastLoggedAt >= interval
    }
}
