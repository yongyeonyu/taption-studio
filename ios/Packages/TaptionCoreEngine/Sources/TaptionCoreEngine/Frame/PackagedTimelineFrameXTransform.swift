import CoreGraphics

/// Linear frame ↔ content-space mapping shared by every timeline surface.
///
/// Scroll offset is deliberately not part of this value, so viewport movement
/// cannot invalidate frame geometry. Integer frames remain the source of truth.
public struct PackagedTimelineFrameXTransform: Equatable, Sendable {
    public let contentWidth: CGFloat
    public let totalFrames: Int

    private let frameToContentScale: CGFloat
    private let contentToFrameScale: CGFloat

    public init(contentWidth: CGFloat, totalFrames: Int) {
        let safeContentWidth = contentWidth.isFinite ? max(0, contentWidth) : 0
        let safeTotalFrames = max(1, totalFrames)
        self.contentWidth = safeContentWidth
        self.totalFrames = safeTotalFrames
        frameToContentScale = safeContentWidth / CGFloat(safeTotalFrames)
        contentToFrameScale = safeContentWidth > 0
            ? CGFloat(safeTotalFrames) / safeContentWidth
            : 0
    }

    public var pointsPerFrame: CGFloat { frameToContentScale }

    public func contentX(forFrame frame: Int) -> CGFloat {
        frameToContentScale * CGFloat(
            FrameTimeQuantizer.clampedFrame(frame, totalFrames: totalFrames)
        )
    }

    public func contentX(forFrame frame: Double) -> CGFloat {
        guard frame.isFinite else { return 0 }
        return frameToContentScale
            * CGFloat(min(max(0, frame), Double(totalFrames)))
    }

    public func normalizedPosition(forFrame frame: Int) -> Double {
        let clampedFrame = FrameTimeQuantizer.clampedFrame(
            frame,
            totalFrames: totalFrames
        )
        return Double(clampedFrame) / Double(totalFrames)
    }

    public func unclampedContentX(forFrame frame: Int) -> CGFloat {
        frameToContentScale * CGFloat(frame)
    }

    public func contentFrame(
        atContentX contentX: CGFloat,
        rounding rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero
    ) -> Int {
        guard contentX.isFinite, self.contentWidth > 0 else { return 0 }
        let clampedX = min(max(0, contentX), self.contentWidth)
        let frame = Int((clampedX * contentToFrameScale).rounded(rule))
        return FrameTimeQuantizer.clampedFrame(
            frame,
            totalFrames: totalFrames
        )
    }

    public func viewportFrame(
        atViewportX viewportX: CGFloat,
        contentOffsetX: CGFloat,
        rounding rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero
    ) -> Int {
        guard viewportX.isFinite, contentOffsetX.isFinite else { return 0 }
        return contentFrame(
            atContentX: viewportX - contentOffsetX,
            rounding: rule
        )
    }

    public func contentDelta(forFrameDelta frameDelta: Int) -> CGFloat {
        frameToContentScale * CGFloat(frameDelta)
    }

    public func frameDelta(forContentDelta contentDelta: CGFloat) -> CGFloat {
        guard contentDelta.isFinite else { return 0 }
        return contentDelta * contentToFrameScale
    }
}
