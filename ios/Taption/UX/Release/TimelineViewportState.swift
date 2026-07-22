import CoreGraphics
import Foundation

nonisolated enum TimelineSelectionFollowBehavior: Equatable, Sendable {
    case center
    case keepVisible(edgeInset: CGFloat)
}

nonisolated struct TimelineViewportState: Equatable, Sendable {
    private(set) var contentOffsetX: CGFloat
    var panStartContentOffsetX: CGFloat
    var isPlaybackCenterLocked: Bool
    private(set) var isPanInteractionActive: Bool
    private var previousNaturalPlaybackScreenX: CGFloat?
    /// True while a project-restored offset is authoritative: the load-time
    /// automatic recenters (canvas appear, async media-metadata arrival) must
    /// yield to the saved offset instead of re-centering on the playhead.
    /// User gestures are unaffected — they overwrite the offset directly.
    /// Consumed when the async metadata recenter would have fired (the last
    /// automatic writer of the load window), so later media swaps recenter
    /// normally.
    var holdsRestoredOffset: Bool

    init(contentOffsetX: CGFloat = 0, holdsRestoredOffset: Bool = false) {
        self.contentOffsetX = contentOffsetX
        self.panStartContentOffsetX = contentOffsetX
        self.isPlaybackCenterLocked = false
        self.isPanInteractionActive = false
        self.previousNaturalPlaybackScreenX = nil
        self.holdsRestoredOffset = holdsRestoredOffset
    }

    var isSettledAtFit: Bool {
        contentOffsetX == 0
            && panStartContentOffsetX == 0
            && !isPlaybackCenterLocked
            && !isPanInteractionActive
            && previousNaturalPlaybackScreenX == nil
    }

    mutating func beginPan(resolvedContentOffsetX: CGFloat) {
        let trace = TimelineDragPerformanceTrace.begin("viewport_state_begin_pan")
        releasePlaybackFollow()
        let resolvedOffset = Self.clampedFinite(resolvedContentOffsetX)
        panStartContentOffsetX = resolvedOffset
        contentOffsetX = resolvedOffset
        isPanInteractionActive = true
        TimelineDragPerformanceTrace.end(
            trace,
            fields: ["content_offset_x": .double(Double(contentOffsetX))]
        )
    }

    mutating func updatePan(
        translationX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat
    ) {
        let trace = TimelineDragPerformanceTrace.begin("viewport_state_update_pan")
        contentOffsetX = Self.resolvedContentOffset(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            requestedContentOffsetX: panStartContentOffsetX + translationX,
            playheadContentX: playheadContentX,
            keepsPlayheadVisible: false
        )
        TimelineDragPerformanceTrace.end(
            trace,
            fields: [
                "translation_x": .double(Double(translationX)),
                "content_offset_x": .double(Double(contentOffsetX))
            ]
        )
    }

    mutating func endPan(
        translationX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat
    ) {
        let trace = TimelineDragPerformanceTrace.begin("viewport_state_end_pan")
        updatePan(
            translationX: translationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            playheadContentX: playheadContentX
        )
        panStartContentOffsetX = contentOffsetX
        isPanInteractionActive = false
        TimelineDragPerformanceTrace.end(
            trace,
            fields: ["content_offset_x": .double(Double(contentOffsetX))]
        )
    }

    mutating func cancelPan() {
        let trace = TimelineDragPerformanceTrace.begin("viewport_state_cancel_pan")
        panStartContentOffsetX = contentOffsetX
        isPanInteractionActive = false
        TimelineDragPerformanceTrace.end(trace)
    }

    func trackpadFocusFrame(
        panTranslationX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        Self.trackpadFocusFrame(
            panStartContentOffsetX: panStartContentOffsetX,
            resolvedContentOffsetX: contentOffsetX,
            panTranslationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
    }

    func settledTrackpadFocusFrame(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        let clampedOffset = Self.clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedContentWidth,
            requestedContentOffsetX: contentOffsetX
        )
        let centerX = resolvedViewportWidth / 2
        let focusViewportX = centerX

        let contentX = max(0, min(resolvedContentWidth, focusViewportX - clampedOffset))
        let resolvedTotalFrames = max(1, totalFrames)
        let frame = Int((contentX / max(resolvedContentWidth, 1) * CGFloat(resolvedTotalFrames)).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)
    }

    /// Nudges the viewport by a small offset delta without resetting the pan
    /// gesture anchor. Used by continuous drivers (e.g. drag-edge
    /// auto-scroll) that apply per-tick deltas outside of a user pan gesture.
    @discardableResult
    mutating func nudgeContentOffset(
        by delta: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) -> CGFloat {
        guard delta.isFinite, delta != 0 else { return 0 }
        let previousOffset = contentOffsetX
        releasePlaybackFollow()
        contentOffsetX = Self.clampedContentOffset(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            requestedContentOffsetX: contentOffsetX + delta
        )
        panStartContentOffsetX = contentOffsetX
        return contentOffsetX - previousOffset
    }

    mutating func resetToFit() {
        guard !isSettledAtFit else { return }
        releasePlaybackFollow()
        contentOffsetX = 0
        panStartContentOffsetX = 0
        isPanInteractionActive = false
    }

    mutating func releasePlaybackFollow() {
        isPlaybackCenterLocked = false
        previousNaturalPlaybackScreenX = nil
    }

    mutating func followPlayheadCentered(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat,
        displayScale: CGFloat = 0
    ) {
        let newOffset = Self.pixelAlignedContentOffset(
            Self.centeredPlaybackContentOffset(
                viewportWidth: viewportWidth,
                contentWidth: contentWidth,
                playheadContentX: playheadContentX
            ),
            displayScale: displayScale
        )
        guard contentOffsetX != newOffset else { return }
        contentOffsetX = newOffset
        panStartContentOffsetX = contentOffsetX
        isPlaybackCenterLocked = true
        previousNaturalPlaybackScreenX = playheadContentX + contentOffsetX
    }

    /// Page-jump playback follow (owner-approved commercial-NLE candidate):
    /// leaves the viewport still while the playhead is inside the safe band
    /// and only re-scrolls when it reaches a band edge, jumping so the
    /// playhead lands back at the leading inset. Returns true when a jump was
    /// applied. See [[TimelinePlaybackFollowPolicy]].
    @discardableResult
    mutating func followPlayheadPageJump(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat,
        displayScale: CGFloat = 0
    ) -> Bool {
        guard let jumpOffset = TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            currentContentOffsetX: contentOffsetX,
            playheadContentX: playheadContentX
        ) else {
            // Still inside the safe band: keep the current offset but hold the
            // playback-follow lock so releasing playback persists this frame.
            isPlaybackCenterLocked = true
            previousNaturalPlaybackScreenX = playheadContentX + contentOffsetX
            return false
        }
        let newOffset = Self.pixelAlignedContentOffset(jumpOffset, displayScale: displayScale)
        contentOffsetX = newOffset
        panStartContentOffsetX = newOffset
        isPlaybackCenterLocked = true
        previousNaturalPlaybackScreenX = playheadContentX + newOffset
        return true
    }

    mutating func centerOnContentX(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        contentX: CGFloat
    ) {
        releasePlaybackFollow()
        contentOffsetX = Self.centeredContentOffset(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            contentX: contentX
        )
        panStartContentOffsetX = contentOffsetX
    }

    mutating func centerOnScaledContentX(
        viewportWidth: CGFloat,
        oldContentWidth: CGFloat,
        newContentWidth: CGFloat,
        contentX: CGFloat
    ) {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedNewContentWidth = max(resolvedViewportWidth, newContentWidth)
        guard resolvedNewContentWidth > resolvedViewportWidth else {
            resetToFit()
            return
        }

        let resolvedOldContentWidth = max(1, Self.clampedFinite(oldContentWidth))
        let anchorRatio = max(0, min(1, Self.clampedFinite(contentX) / resolvedOldContentWidth))
        centerOnContentX(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedNewContentWidth,
            contentX: resolvedNewContentWidth * anchorRatio
        )
    }

    mutating func centerOnScaledContentX(
        viewportWidth: CGFloat,
        oldContentWidth: CGFloat,
        newContentWidth: CGFloat,
        contentX: CGFloat,
        contentScreenX: CGFloat
    ) {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedNewContentWidth = max(resolvedViewportWidth, newContentWidth)
        guard resolvedNewContentWidth > resolvedViewportWidth else {
            resetToFit()
            return
        }

        let resolvedOldContentWidth = max(1, Self.clampedFinite(oldContentWidth))
        let anchorRatio = max(0, min(1, Self.clampedFinite(contentX) / resolvedOldContentWidth))
        let newContentX = resolvedNewContentWidth * anchorRatio
        releasePlaybackFollow()
        contentOffsetX = Self.clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedNewContentWidth,
            requestedContentOffsetX: Self.clampedFinite(contentScreenX) - newContentX
        )
        panStartContentOffsetX = contentOffsetX
    }

    mutating func centerOnFrame(
        _ frame: Int,
        totalFrames: Int,
        viewportWidth: CGFloat,
        contentWidth: CGFloat
    ) {
        let resolvedTotalFrames = max(1, totalFrames)
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        guard resolvedContentWidth > resolvedViewportWidth else {
            resetToFit()
            return
        }

        let clampedFrame = FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)
        let contentX = resolvedContentWidth * CGFloat(clampedFrame) / CGFloat(resolvedTotalFrames)
        centerOnContentX(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedContentWidth,
            contentX: contentX
        )
    }

    mutating func revealContentRange(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        startContentX: CGFloat,
        endContentX: CGFloat,
        edgeInset: CGFloat
    ) {
        releasePlaybackFollow()
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        guard resolvedContentWidth > resolvedViewportWidth else {
            resetToFit()
            return
        }

        let inset = max(0, min(resolvedViewportWidth / 2, edgeInset))
        let leftLimit = inset
        let rightLimit = max(leftLimit, resolvedViewportWidth - inset)
        let startX = min(startContentX, endContentX)
        let endX = max(startContentX, endContentX)
        var requestedOffset = contentOffsetX
        let rangeWidth = max(0, endX - startX)

        if rangeWidth >= rightLimit - leftLimit {
            let visibleCenter = (leftLimit + rightLimit) / 2
            requestedOffset += visibleCenter - (startX + rangeWidth / 2 + requestedOffset)
        } else {
            let leftScreenX = startX + requestedOffset
            let rightScreenX = endX + requestedOffset
            if leftScreenX < leftLimit {
                requestedOffset += leftLimit - leftScreenX
            } else if rightScreenX > rightLimit {
                requestedOffset -= rightScreenX - rightLimit
            }
        }

        contentOffsetX = Self.clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedContentWidth,
            requestedContentOffsetX: requestedOffset
        )
        panStartContentOffsetX = contentOffsetX
    }

    mutating func followPlayheadNaturally(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat
    ) {
        let result = Self.naturalPlaybackFollowResult(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            currentContentOffsetX: contentOffsetX,
            playheadContentX: playheadContentX,
            previousPlayheadScreenX: previousNaturalPlaybackScreenX,
            isCenterLocked: isPlaybackCenterLocked
        )
        contentOffsetX = result.contentOffsetX
        panStartContentOffsetX = result.contentOffsetX
        isPlaybackCenterLocked = result.locksCenter
        previousNaturalPlaybackScreenX = playheadContentX + result.contentOffsetX
    }

    func naturalPlaybackContentOffset(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat
    ) -> CGFloat {
        Self.naturalPlaybackContentOffset(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            currentContentOffsetX: contentOffsetX,
            playheadContentX: playheadContentX,
            previousPlayheadScreenX: previousNaturalPlaybackScreenX,
            isCenterLocked: isPlaybackCenterLocked
        )
    }

    static func naturalPlaybackContentOffset(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        currentContentOffsetX: CGFloat,
        playheadContentX: CGFloat,
        previousPlayheadScreenX: CGFloat? = nil,
        isCenterLocked: Bool = false
    ) -> CGFloat {
        naturalPlaybackFollowResult(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            currentContentOffsetX: currentContentOffsetX,
            playheadContentX: playheadContentX,
            previousPlayheadScreenX: previousPlayheadScreenX,
            isCenterLocked: isCenterLocked
        ).contentOffsetX
    }

    static func centeredPlaybackContentOffset(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        playheadContentX: CGFloat
    ) -> CGFloat {
        centeredContentOffset(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            contentX: playheadContentX
        )
    }

    static func pixelAlignedContentOffset(
        _ contentOffsetX: CGFloat,
        displayScale: CGFloat
    ) -> CGFloat {
        guard contentOffsetX.isFinite else { return 0 }
        let scale = max(0, displayScale)
        guard scale >= 1 else { return contentOffsetX }
        return (contentOffsetX * scale).rounded() / scale
    }

    static func centeredContentOffset(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        contentX: CGFloat
    ) -> CGFloat {
        let resolvedViewportWidth = max(1, viewportWidth)
        let requestedOffset = resolvedViewportWidth / 2 - contentX
        return clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: contentWidth,
            requestedContentOffsetX: requestedOffset
        )
    }

    static func resolvedContentOffset(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        requestedContentOffsetX: CGFloat,
        playheadContentX: CGFloat,
        keepsPlayheadVisible: Bool = true
    ) -> CGFloat {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        guard resolvedContentWidth > resolvedViewportWidth else {
            return 0
        }

        var offset = clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedContentWidth,
            requestedContentOffsetX: requestedContentOffsetX
        )

        guard keepsPlayheadVisible else {
            return offset
        }

        let visibleInset = max(0, min(36, resolvedViewportWidth * 0.12))
        let leftEdge = visibleInset
        let rightEdge = max(leftEdge, resolvedViewportWidth - visibleInset)
        let playheadScreenX = playheadContentX + offset

        if playheadScreenX < leftEdge {
            offset += leftEdge - playheadScreenX
        } else if playheadScreenX > rightEdge {
            offset -= playheadScreenX - rightEdge
        }

        return clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedContentWidth,
            requestedContentOffsetX: offset
        )
    }

    static func clampedContentOffset(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        requestedContentOffsetX: CGFloat
    ) -> CGFloat {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        let halfWidth = resolvedViewportWidth / 2
        let lowerBound = halfWidth - resolvedContentWidth
        let upperBound = halfWidth
        let finiteOffset = clampedFinite(requestedContentOffsetX)
        return min(upperBound, max(lowerBound, finiteOffset))
    }

    static func trackpadFocusFrame(
        panStartContentOffsetX: CGFloat,
        resolvedContentOffsetX: CGFloat,
        panTranslationX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        let clampedPanStartOffset = clampedContentOffset(
            viewportWidth: resolvedViewportWidth,
            contentWidth: resolvedContentWidth,
            requestedContentOffsetX: panStartContentOffsetX
        )
        let startFocusViewportX = resolvedViewportWidth / 2

        let startContentX = startFocusViewportX - clampedPanStartOffset
        let contentX = max(0, min(resolvedContentWidth, startContentX - panTranslationX))
        let resolvedTotalFrames = max(1, totalFrames)
        let frame = Int((contentX / max(resolvedContentWidth, 1) * CGFloat(resolvedTotalFrames)).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)
    }

    private static func clampedFinite(_ value: CGFloat) -> CGFloat {
        value.isFinite ? value : 0
    }

    private static func naturalPlaybackFollowResult(
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        currentContentOffsetX: CGFloat,
        playheadContentX: CGFloat,
        previousPlayheadScreenX: CGFloat?,
        isCenterLocked: Bool
    ) -> (contentOffsetX: CGFloat, locksCenter: Bool) {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedContentWidth = max(resolvedViewportWidth, contentWidth)
        guard resolvedContentWidth > resolvedViewportWidth else {
            return (0, false)
        }

        return (
            centeredPlaybackContentOffset(
                viewportWidth: resolvedViewportWidth,
                contentWidth: resolvedContentWidth,
                playheadContentX: playheadContentX
            ),
            true
        )
    }
}

/// Which far side of the retained overscan window must refill after the visible
/// viewport crossed the bounded margin threshold.
nonisolated enum TimelineViewportOverscanRefillSide: Equatable, Sendable {
    case none
    case leading
    case trailing
}

/// PR20 rev429: a bounded three-viewport overscan window for retained timeline
/// render data (waveform columns, clip geometry, subtitle geometry). It
/// precomputes ONE viewport of frames to the left, the current viewport, and ONE
/// viewport to the right, so a drag can translate the retained content instead of
/// rebuilding it; the far side is refilled only after the visible viewport crosses
/// a bounded margin threshold.
///
/// Pure value type — geometry only, no allocation of the actual render data. It is
/// the precompute *plan*; wiring it into `SubtitleSegmentRenderWindow`, the
/// waveform column cache and the clip-strip cache is the render-integration step
/// (an OPEN device-perf gate). Callers keep the existing visible-frame math
/// (`TimelineViewportLayout.visibleFrameRange`) as the input so the retained union
/// always contains the exact visible range.
nonisolated struct TimelineViewportOverscanWindow: Equatable, Sendable {
    let totalFrames: Int
    /// Inclusive visible bounds (as returned by `layout.visibleFrameRange`).
    let visibleLowerFrame: Int
    let visibleUpperFrame: Int
    /// Frames spanned by one viewport — the per-side overscan amount.
    let viewportFrameSpan: Int
    /// Inclusive retained bounds: the union of leading + current + trailing.
    let retainedLowerFrame: Int
    let retainedUpperFrame: Int

    /// Precomputed leading (left) overscan frame count, 0 at the timeline start.
    var leadingFrameCount: Int { max(0, visibleLowerFrame - retainedLowerFrame) }
    /// Precomputed trailing (right) overscan frame count, 0 at the timeline end.
    var trailingFrameCount: Int { max(0, retainedUpperFrame - visibleUpperFrame) }
    var retainedFrameCount: Int { max(0, retainedUpperFrame - retainedLowerFrame) }

    /// The retained union as an inclusive range (safe even when the window
    /// collapses to a single frame on a degenerate timeline).
    var retainedFrameRange: ClosedRange<Int> {
        retainedLowerFrame...max(retainedLowerFrame, retainedUpperFrame)
    }

    /// Whether the retained union already reaches the timeline start / end, in
    /// which case that side can never be refilled further.
    var reachesTimelineStart: Bool { retainedLowerFrame <= 0 }
    var reachesTimelineEnd: Bool { retainedUpperFrame >= totalFrames }

    /// Build the three-viewport window from the current visible frame range.
    /// `overscanViewportMultiple: 1` yields the left-one / current / right-one
    /// layout; the multiple is bounded so a pathological caller cannot request an
    /// unbounded precompute.
    static func make(
        visibleFrameRange: ClosedRange<Int>,
        totalFrames: Int,
        overscanViewportMultiple: Int = 1
    ) -> TimelineViewportOverscanWindow {
        let resolvedTotal = max(1, totalFrames)
        let lower = max(0, min(resolvedTotal, visibleFrameRange.lowerBound))
        let upper = max(lower, min(resolvedTotal, visibleFrameRange.upperBound))
        let span = max(1, upper - lower)
        let multiple = min(4, max(0, overscanViewportMultiple))
        let retainedLower = max(0, lower - span * multiple)
        let retainedUpper = min(resolvedTotal, upper + span * multiple)
        return TimelineViewportOverscanWindow(
            totalFrames: resolvedTotal,
            visibleLowerFrame: lower,
            visibleUpperFrame: upper,
            viewportFrameSpan: span,
            retainedLowerFrame: retainedLower,
            retainedUpperFrame: retainedUpper
        )
    }

    /// Given a NEW visible range translated within this retained window, decide
    /// whether a far side must refill. The window is refilled only once the
    /// remaining precomputed margin on a side drops below
    /// `thresholdFraction * viewportFrameSpan` — so a drag that stays inside the
    /// retained union translates content with no refill. Never refills past the
    /// timeline start / end. Returns the closer under-threshold side first.
    func refillSide(
        forVisibleFrameRange newVisibleFrameRange: ClosedRange<Int>,
        thresholdFraction: Double = 0.5
    ) -> TimelineViewportOverscanRefillSide {
        let lower = max(0, min(totalFrames, newVisibleFrameRange.lowerBound))
        let upper = max(lower, min(totalFrames, newVisibleFrameRange.upperBound))
        let fraction = min(1, max(0, thresholdFraction.isFinite ? thresholdFraction : 0.5))
        let threshold = Int((Double(viewportFrameSpan) * fraction).rounded())
        let leadingMargin = lower - retainedLowerFrame
        let trailingMargin = retainedUpperFrame - upper
        let canRefillLeading = retainedLowerFrame > 0 && leadingMargin < threshold
        let canRefillTrailing = retainedUpperFrame < totalFrames && trailingMargin < threshold
        if canRefillLeading && (!canRefillTrailing || leadingMargin <= trailingMargin) {
            return .leading
        }
        if canRefillTrailing {
            return .trailing
        }
        return .none
    }
}
