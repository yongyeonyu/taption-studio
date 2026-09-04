import CoreGraphics
import Foundation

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

    /// Returns the inclusive frame envelope covered by the viewport.
    ///
    /// The lower edge rounds down and the upper edge rounds up, matching the
    /// subtitle and waveform viewport contracts. Viewport movement remains an
    /// input to this pure calculation; no UI or cache state is retained here.
    public func visibleFrameRange(
        viewportWidth: CGFloat,
        contentOffsetX: CGFloat
    ) -> ClosedRange<Int> {
        guard contentWidth > 0 else {
            return 0...totalFrames
        }
        let visibleLeft = -contentOffsetX
        let visibleRight = visibleLeft + viewportWidth
        let lower = contentFrame(
            atContentX: visibleLeft,
            rounding: .down
        )
        let upper = contentFrame(
            atContentX: visibleRight,
            rounding: .up
        )
        return lower...upper
    }

    /// Expands a visible frame envelope by viewport-sized frame spans.
    ///
    /// Padding is applied after the edge rounding above and is clamped to the
    /// same inclusive `[0, totalFrames]` domain as every other frame lookup.
    public func visibleFrameRangeWithViewportPadding(
        viewportWidth: CGFloat,
        contentOffsetX: CGFloat,
        precedingViewportPaddingCount: CGFloat = 1,
        followingViewportPaddingCount: CGFloat = 1
    ) -> ClosedRange<Int> {
        let visibleRange = visibleFrameRange(
            viewportWidth: viewportWidth,
            contentOffsetX: contentOffsetX
        )
        let viewportFrameSpan = max(
            1,
            visibleRange.upperBound - visibleRange.lowerBound
        )
        let precedingPaddingFrames = max(
            0,
            Int(
                Foundation.ceil(
                    CGFloat(viewportFrameSpan)
                        * precedingViewportPaddingCount
                )
            )
        )
        let followingPaddingFrames = max(
            0,
            Int(
                Foundation.ceil(
                    CGFloat(viewportFrameSpan)
                        * followingViewportPaddingCount
                )
            )
        )
        let lower = FrameTimeQuantizer.clampedFrame(
            visibleRange.lowerBound - precedingPaddingFrames,
            totalFrames: totalFrames
        )
        let upper = FrameTimeQuantizer.clampedFrame(
            visibleRange.upperBound + followingPaddingFrames,
            totalFrames: totalFrames
        )
        return lower...max(lower, upper)
    }

    public func contentDelta(forFrameDelta frameDelta: Int) -> CGFloat {
        frameToContentScale * CGFloat(frameDelta)
    }

    public func frameDelta(forContentDelta contentDelta: CGFloat) -> CGFloat {
        guard contentDelta.isFinite else { return 0 }
        return contentDelta * contentToFrameScale
    }
}
