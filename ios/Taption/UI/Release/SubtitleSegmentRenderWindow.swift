import CoreGraphics
import UIKit

struct SubtitleSegmentRenderBounds: Equatable, Sendable {
    let lowerContentX: CGFloat
    let upperContentX: CGFloat
}

enum SubtitleSegmentMaterializationDirection: Equatable, Sendable {
    case towardEarlierFrames
    case towardLaterFrames
    case stationary
}

enum SubtitleSegmentRenderWindow {
    static let playbackRetainedWindowViewportFactor: CGFloat = 8
    static let highZoomPlaybackRetainedWindowViewportFactor: CGFloat = 4
    static let highZoomPlaybackRetainedWindowScaleThreshold: CGFloat = 64
    static let playbackRetainedWindowPrewarmScaleThreshold: CGFloat = 16

    static func defaultMargin(
        forViewportWidth viewportWidth: CGFloat,
        idiom: UIUserInterfaceIdiom = UIDevice.current.userInterfaceIdiom
    ) -> CGFloat {
        let factor = CGFloat(TimelineRenderPerformanceTuning.subtitleRenderWindowMarginFactor)
        if idiom == .phone {
            return max(96, min(220, viewportWidth * min(0.18, factor)))
        }
        return max(240, min(720, viewportWidth * factor))
    }

    static func bounds(
        for layout: TimelineViewportLayout,
        margin: CGFloat? = nil
    ) -> SubtitleSegmentRenderBounds {
        let resolvedMargin = max(0, margin ?? defaultMargin(forViewportWidth: layout.viewportWidth))
        let visibleLeft = -layout.contentOffsetX
        let visibleRight = visibleLeft + layout.viewportWidth
        return SubtitleSegmentRenderBounds(
            lowerContentX: max(0, visibleLeft - resolvedMargin),
            upperContentX: min(layout.contentWidth, visibleRight + resolvedMargin)
        )
    }

    static func intersects(
        startFrame: Int,
        endFrame: Int,
        totalFrames: Int,
        layout: TimelineViewportLayout,
        margin: CGFloat? = nil
    ) -> Bool {
        let visibleRange = frameRange(
            for: layout,
            totalFrames: totalFrames,
            margin: margin
        )
        let lower = min(startFrame, endFrame)
        let upper = max(startFrame, endFrame)
        return upper >= visibleRange.lowerBound && lower <= visibleRange.upperBound
    }

    static func frameRange(
        for layout: TimelineViewportLayout,
        totalFrames: Int,
        margin: CGFloat? = nil
    ) -> ClosedRange<Int> {
        let resolvedTotalFrames = max(1, totalFrames)
        guard layout.contentWidth > 0 else {
            return 0...resolvedTotalFrames
        }
        let renderBounds = bounds(for: layout, margin: margin)
        let transform = TimelineFrameXTransform(
            contentWidth: layout.contentWidth,
            totalFrames: resolvedTotalFrames
        )
        let clampedLower = transform.contentFrame(
            atContentX: renderBounds.lowerContentX,
            rounding: .down
        )
        let clampedUpper = transform.contentFrame(
            atContentX: renderBounds.upperContentX,
            rounding: .up
        )
        return clampedLower...clampedUpper
    }

    static func visibleFrameRangeWithViewportPadding(
        for layout: TimelineViewportLayout,
        totalFrames: Int,
        viewportPaddingCount: CGFloat = 1
    ) -> ClosedRange<Int> {
        visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: totalFrames,
            precedingViewportPaddingCount: viewportPaddingCount,
            followingViewportPaddingCount: viewportPaddingCount
        )
    }

    static func visibleFrameRangeWithViewportPadding(
        for layout: TimelineViewportLayout,
        totalFrames: Int,
        precedingViewportPaddingCount: CGFloat,
        followingViewportPaddingCount: CGFloat
    ) -> ClosedRange<Int> {
        let resolvedTotalFrames = max(1, totalFrames)
        let visibleFrameRange = layout.visibleFrameRange(totalFrames: resolvedTotalFrames)
        let viewportFrameSpan = max(1, visibleFrameRange.upperBound - visibleFrameRange.lowerBound)
        let precedingPaddingFrames = max(
            0,
            Int(ceil(CGFloat(viewportFrameSpan) * precedingViewportPaddingCount))
        )
        let followingPaddingFrames = max(
            0,
            Int(ceil(CGFloat(viewportFrameSpan) * followingViewportPaddingCount))
        )
        let lower = FrameClockSync.clampedFrame(
            visibleFrameRange.lowerBound - precedingPaddingFrames,
            totalFrames: resolvedTotalFrames
        )
        let upper = FrameClockSync.clampedFrame(
            visibleFrameRange.upperBound + followingPaddingFrames,
            totalFrames: resolvedTotalFrames
        )
        return lower...max(lower, upper)
    }

    /// Continuous zoom navigation must not pre-materialize off-screen edit
    /// bodies. It uses only the actual viewport; the one-screen warm margin is
    /// restored when the zoom settles.
    static func materializationFrameRange(
        for layout: TimelineViewportLayout,
        totalFrames: Int,
        isMovementInFlight: Bool,
        lastMovementDirection: SubtitleSegmentMaterializationDirection = .stationary
    ) -> ClosedRange<Int> {
        materializationFrameRange(
            visibleFrameRange: layout.visibleFrameRange(totalFrames: max(1, totalFrames)),
            for: layout,
            totalFrames: totalFrames,
            isMovementInFlight: isMovementInFlight,
            lastMovementDirection: lastMovementDirection
        )
    }

    static func materializationFrameRange(
        visibleFrameRange: ClosedRange<Int>,
        for layout: TimelineViewportLayout,
        totalFrames: Int,
        isMovementInFlight: Bool,
        lastMovementDirection: SubtitleSegmentMaterializationDirection = .stationary
    ) -> ClosedRange<Int> {
        if isMovementInFlight {
            return visibleFrameRange
        }
        let directionalPadding: (preceding: CGFloat, following: CGFloat)
        switch lastMovementDirection {
        case .towardEarlierFrames:
            directionalPadding = (1.5, 0.5)
        case .towardLaterFrames:
            directionalPadding = (0.5, 1.5)
        case .stationary:
            directionalPadding = (1, 1)
        }
        return visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: totalFrames,
            precedingViewportPaddingCount: directionalPadding.preceding,
            followingViewportPaddingCount: directionalPadding.following
        )
    }

    static func retainedPlaybackFrameRange(
        containing frameRange: ClosedRange<Int>,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> ClosedRange<Int> {
        let resolvedTotalFrames = max(1, totalFrames)
        let requestedLower = FrameClockSync.clampedFrame(
            min(frameRange.lowerBound, frameRange.upperBound),
            totalFrames: resolvedTotalFrames
        )
        let requestedUpper = FrameClockSync.clampedFrame(
            max(frameRange.lowerBound, frameRange.upperBound),
            totalFrames: resolvedTotalFrames
        )
        let requestedRange = requestedLower...max(requestedLower, requestedUpper)
        guard layout.contentWidth > 0, layout.viewportWidth > 0 else {
            return requestedRange
        }

        let transform = TimelineFrameXTransform(
            contentWidth: layout.contentWidth,
            totalFrames: resolvedTotalFrames
        )
        let viewportFrameSpan = max(
            1,
            transform.contentFrame(
                atContentX: layout.viewportWidth,
                rounding: .up
            )
        )
        let retainedSpan = max(
            viewportFrameSpan,
            Int(ceil(CGFloat(viewportFrameSpan) * playbackRetainedWindowViewportFactor(for: layout)))
        )
        let centerFrame = (requestedRange.lowerBound + requestedRange.upperBound) / 2
        let tileIndex = max(0, centerFrame / retainedSpan)
        var lower = max(0, tileIndex * retainedSpan)
        var upper = min(resolvedTotalFrames, ((tileIndex + 1) * retainedSpan) - 1)
        if requestedRange.lowerBound < lower {
            lower = max(0, lower - retainedSpan)
        }
        if requestedRange.upperBound > upper {
            upper = min(resolvedTotalFrames, upper + retainedSpan)
        }
        // `frameRange` can intentionally be the complete timeline at a
        // block-visible overview zoom. A retained playback tile is only an
        // expansion cache; it must never shrink that requested render truth.
        // Shrinking it used to leave the middle tile plus the separately
        // pinned selected subtitle, so every neighboring block/text vanished.
        return min(lower, requestedRange.lowerBound)...max(upper, requestedRange.upperBound)
    }

    static func playbackRetainedWindowViewportFactor(
        for layout: TimelineViewportLayout
    ) -> CGFloat {
        guard layout.viewportWidth > 0, layout.contentWidth.isFinite else {
            return playbackRetainedWindowViewportFactor
        }
        let contentScale = layout.contentWidth / layout.viewportWidth
        guard contentScale >= highZoomPlaybackRetainedWindowScaleThreshold else {
            return playbackRetainedWindowViewportFactor
        }
        return highZoomPlaybackRetainedWindowViewportFactor
    }

    static func prewarmsRetainedPlaybackWindow(
        for layout: TimelineViewportLayout
    ) -> Bool {
        guard layout.viewportWidth > 0, layout.contentWidth.isFinite else {
            return false
        }
        return layout.contentWidth / layout.viewportWidth >= playbackRetainedWindowPrewarmScaleThreshold
    }

    static func visibleBlockIndexRange(
        count: Int,
        lowerBoundFrame: Int,
        upperBoundFrame: Int,
        startFrameAt: (Int) -> Int,
        endFrameAt: (Int) -> Int
    ) -> ClosedRange<Int>? {
        let trace = TimelineDragPerformanceTrace.begin("visible_block_index_range")
        defer {
            TimelineDragPerformanceTrace.end(
                trace,
                fields: [
                    "block_count": .int(count),
                    "lower_frame": .int(lowerBoundFrame),
                    "upper_frame": .int(upperBoundFrame)
                ]
            )
        }
        guard count > 0 else { return nil }
        let lower = min(lowerBoundFrame, upperBoundFrame)
        let upper = max(lowerBoundFrame, upperBoundFrame)

        let firstGreaterThanLower = firstStartFrameGreaterThan(
            count: count,
            threshold: lower,
            startFrameAt: startFrameAt
        )
        var start = max(0, firstGreaterThanLower - 1)

        // Walk backward only while previous blocks still overlap the lower bound.
        while start > 0, endFrameAt(start - 1) >= lower {
            start -= 1
        }

        // Skip any non-overlapping rows before the visible region.
        while start < count, endFrameAt(start) < lower {
            start += 1
        }
        guard start < count else { return nil }

        let firstGreaterThanUpper = firstStartFrameGreaterThan(
            count: count,
            threshold: upper,
            startFrameAt: startFrameAt
        )
        var end = min(count - 1, firstGreaterThanUpper - 1)
        guard end >= start else { return nil }

        // Ensure rows whose start is inside the window and are adjacent to the boundary are included.
        while end + 1 < count, startFrameAt(end + 1) <= upper {
            end += 1
        }
        return start...end
    }

    private static func firstStartFrameGreaterThan(
        count: Int,
        threshold: Int,
        startFrameAt: (Int) -> Int
    ) -> Int {
        var low = 0
        var high = count
        while low < high {
            let mid = (low + high) / 2
            if startFrameAt(mid) > threshold {
                high = mid
            } else {
                low = mid + 1
            }
        }
        return low
    }
}

enum SubtitleTimelineSegmentMaterializationPolicy {
    /// Interactive edit bodies (segment blocks, boundary handles, per-segment
    /// SwiftUI text) materialize only within the strict edit-zoom window. Text
    /// was decoupled from this (see `materializesText`), so this gates edit
    /// bodies only — hence the name.
    static func materializesEditBodies(allowsTimelineEditing: Bool) -> Bool {
        allowsTimelineEditing
    }

    /// AISS parity: text eligibility is owned by each block's on-screen pixel
    /// width, not by a second time/zoom threshold. Keep the cached text overview
    /// available whenever subtitle blocks are visible; the width/focus LOD still
    /// avoids unreadable or dense per-block text work.
    static func allowsTextOverview(showsTimelineSegmentBlocks: Bool) -> Bool {
        showsTimelineSegmentBlocks
    }

    static func materializesText(allowsTextOverview: Bool) -> Bool {
        allowsTextOverview
    }
}
