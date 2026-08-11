import Combine
import CoreGraphics

/// Stable materialization owner for timeline pan/zoom movement.
///
/// The visible viewport is always contained. During movement the window is
/// owned by `SubtitleSegmentPanPrefetchWindowPolicy` (owner 2026-07-26:
/// segments stay continuously visible while dragging): reuse while the
/// visible range stays inside, velocity/direction-biased prefetch plus a
/// continuity union on escape. The same adaptive 5–10 page runway stays warm
/// while settled, so the first fast drag does not synchronously build its
/// cache after touch-down.
final class SubtitleSegmentMaterializationWindowCache: ObservableObject {
    private var lastCenterFrame: Int?
    private var lastDirection = SubtitleSegmentMaterializationDirection.stationary
    private var retainedMovementRange: ClosedRange<Int>?
    private var lastRetainedPageResolution:
        TimelineRetainedContentLayerResolution?
    private var lastRetainedPacketRange: ClosedRange<Int>?

    /// `maximumWindowViewportSpans` defaults to the live tier/byte-budget
    /// runway; callers that must be deterministic (tests, diagnostics harness)
    /// pass an explicit span instead of reading the governor.
    func resolve(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        isMovementInFlight: Bool,
        cacheSheddingLevel: AdaptiveCacheSheddingLevel = .none,
        maximumWindowViewportSpans: Double? = nil
    ) -> ClosedRange<Int> {
        let trace = TimelineDragPerformanceTrace.begin("materialization_window_resolve")
        let resolvedMaximumWindowViewportSpans = maximumWindowViewportSpans
            ?? SubtitleSegmentPanPrefetchWindowPolicy
                .currentMaximumWindowViewportSpans(
                    cacheSheddingLevel: cacheSheddingLevel
                )
        let resolvedTotalFrames = max(1, totalFrames)
        let visibleRange = layout.visibleFrameRange(totalFrames: resolvedTotalFrames)
        let centerFrame = (visibleRange.lowerBound + visibleRange.upperBound) / 2
        let centerFrameDelta = lastCenterFrame.map { centerFrame - $0 } ?? 0
        if centerFrameDelta > 0 {
            lastDirection = .towardLaterFrames
        } else if centerFrameDelta < 0 {
            lastDirection = .towardEarlierFrames
        }
        lastCenterFrame = centerFrame

        // PERF-001: the canvas already resolved one immutable retained-page
        // packet for every lane. Reusing its canonical frame interval here is
        // the atomic cross-lane path; only tests/legacy layouts without a
        // packet continue through the independent prefetch policy below.
        if let retainedPageResolution = layout.retainedPageResolution {
            let lowerFrame = min(
                resolvedTotalFrames,
                max(0, retainedPageResolution.frameRange.lowerBound)
            )
            let upperFrame = min(
                resolvedTotalFrames,
                max(lowerFrame, retainedPageResolution.frameRange.upperBound)
            )
            let resolvedRange = lowerFrame...upperFrame
            let didRefill = Self.didRefillRetainedPage(
                previous: lastRetainedPageResolution,
                candidate: retainedPageResolution
            )
            let evictedRange = didRefill ? lastRetainedPacketRange : nil
            retainedMovementRange = resolvedRange
            lastRetainedPageResolution = retainedPageResolution
            lastRetainedPacketRange = resolvedRange
            TimelineDragPerformanceTrace.end(
                trace,
                fields: [
                    "visible_lower_frame": .int(visibleRange.lowerBound),
                    "visible_upper_frame": .int(visibleRange.upperBound),
                    "materialized_lower_frame": .int(resolvedRange.lowerBound),
                    "materialized_upper_frame": .int(resolvedRange.upperBound),
                    "movement_in_flight": .bool(isMovementInFlight),
                    "resident_page_refilled": .bool(didRefill),
                    "resident_page_reused": .bool(!didRefill),
                    "resident_viewport_span_count": .double(
                        Double(resolvedRange.count)
                            / Double(max(1, visibleRange.count))
                    ),
                    "resident_viewport_target_span_count": .double(
                        Double(retainedPageResolution.residentViewportCount)
                    ),
                    "retained_page_generation": .int(
                        Int(clamping: retainedPageResolution.generation)
                    ),
                    "retained_frame_lower": .int(resolvedRange.lowerBound),
                    "retained_frame_upper": .int(resolvedRange.upperBound),
                    "retained_page_packet": .bool(true),
                    "evicted_lower_frame": .int(
                        evictedRange?.lowerBound ?? -1
                    ),
                    "evicted_upper_frame": .int(
                        evictedRange?.upperBound ?? -1
                    ),
                    "refilled_lower_frame": .int(
                        didRefill ? resolvedRange.lowerBound : -1
                    ),
                    "refilled_upper_frame": .int(
                        didRefill ? resolvedRange.upperBound : -1
                    ),
                    "cache_shedding_level": .int(cacheSheddingLevel.rawValue)
                ]
            )
            return resolvedRange
        }

        lastRetainedPageResolution = nil
        lastRetainedPacketRange = nil

        let resolvedRange: ClosedRange<Int>
        let resolution = SubtitleSegmentPanPrefetchWindowPolicy.movementWindow(
            visibleRange: visibleRange,
            previousWindow: retainedMovementRange,
            direction: isMovementInFlight ? lastDirection : .stationary,
            recentCenterFrameDelta: isMovementInFlight ? centerFrameDelta : 0,
            totalFrames: resolvedTotalFrames,
            maximumWindowViewportSpans: resolvedMaximumWindowViewportSpans
        )
        resolvedRange = resolution.range
        retainedMovementRange = resolution.range

        TimelineDragPerformanceTrace.end(
            trace,
            fields: [
                "visible_lower_frame": .int(visibleRange.lowerBound),
                "visible_upper_frame": .int(visibleRange.upperBound),
                "materialized_lower_frame": .int(resolvedRange.lowerBound),
                "materialized_upper_frame": .int(resolvedRange.upperBound),
                "movement_in_flight": .bool(isMovementInFlight),
                "resident_page_refilled": .bool(
                    resolution.didRefillDirectionalPage
                ),
                "resident_page_reused": .bool(
                    resolution.reusedPreviousWindow
                ),
                "resident_viewport_span_count": .double(
                    Double(resolvedRange.count)
                        / Double(max(1, visibleRange.count))
                ),
                "resident_viewport_target_span_count": .double(
                    resolvedMaximumWindowViewportSpans
                ),
                "retained_page_generation": .int(0),
                "retained_frame_lower": .int(resolvedRange.lowerBound),
                "retained_frame_upper": .int(resolvedRange.upperBound),
                "retained_page_packet": .bool(false),
                "evicted_lower_frame": .int(
                    resolution.evictedRange?.lowerBound ?? -1
                ),
                "evicted_upper_frame": .int(
                    resolution.evictedRange?.upperBound ?? -1
                ),
                "refilled_lower_frame": .int(
                    resolution.refilledRange?.lowerBound ?? -1
                ),
                "refilled_upper_frame": .int(
                    resolution.refilledRange?.upperBound ?? -1
                ),
                "cache_shedding_level": .int(cacheSheddingLevel.rawValue)
            ]
        )
        return resolvedRange
    }

    nonisolated static func didRefillRetainedPage(
        previous: TimelineRetainedContentLayerResolution?,
        candidate: TimelineRetainedContentLayerResolution
    ) -> Bool {
        previous != candidate
    }
}
