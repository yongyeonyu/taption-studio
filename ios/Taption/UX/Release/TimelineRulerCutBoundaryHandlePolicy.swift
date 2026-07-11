import CoreGraphics
import Foundation

/// A single draggable cut-boundary handle placed on the timeline ruler.
///
/// `x` is a viewport (on-screen) coordinate: it already includes
/// `contentOffsetX`, so it can be compared directly against a gesture's touch
/// location. `frame` is the source frame the handle is anchored to and `kind`
/// reuses ``TimelineCutBoundaryCandidate/Kind`` so an `.exact` (user/verified)
/// boundary stays distinguishable from a `.detected` (provisional) one.
nonisolated struct TimelineRulerCutBoundaryHandle: Equatable, Sendable {
    let frame: Int
    let x: CGFloat
    let kind: TimelineCutBoundaryCandidate.Kind

    /// An `.exact` boundary is user-authored / verified and must not be deleted
    /// or silently overwritten by an added boundary.
    var isProtected: Bool {
        kind == .exact
    }
}

/// Pure hit-testing / coordinate policy for the timeline ruler's cut-boundary
/// handles (manual-VAD cut boundaries, STT alignment).
///
/// This is a behavior-preserving seam that the ruler view can call. It has no
/// UIKit/SwiftUI, no `ContentViewModel`, and no side effects — every function is
/// a pure static transform.
///
/// Two coordinate contracts are used, matching the two that already exist in the
/// app:
///
/// 1. **frame → x (render / ruler)** — the same mapping the ruler and boundary
///    snapping use, delegated to
///    ``SubtitleSegmentDragPreviewPolicy/contentX(frame:totalFrames:contentWidth:)``.
///    The per-frame scale is `pointsPerFrame = contentWidth / totalFrames`.
///
/// 2. **x → frame (drag / STT alignment)** — a time-anchored mapping so a
///    dragged handle resolves through the *source fps* (`FrameClockSync`),
///    matching how STT/VAD times (seconds) become frames. The per-second scale
///    is `pointsPerSecond`. The two contracts agree when
///    `pointsPerSecond == pointsPerFrame * fps`
///    (i.e. `pointsPerSecond == contentWidth * fps / totalFrames`).
nonisolated enum TimelineRulerCutBoundaryHandlePolicy {
    static let defaultHitRadius: CGFloat = 22

    // MARK: - 1. Handle x-positions

    /// Points of content width per frame for the ruler's frame → x contract.
    /// Equivalent scale to ``SubtitleSegmentDragPreviewPolicy/contentX(frame:totalFrames:contentWidth:)``.
    static func pointsPerFrame(contentWidth: CGFloat, totalFrames: Int) -> CGFloat {
        let frames = CGFloat(max(1, totalFrames))
        guard contentWidth.isFinite, contentWidth > 0 else { return 0 }
        return contentWidth / frames
    }

    /// The viewport x-positions of every cut-boundary handle in `store`, each
    /// tagged with its source frame and kind.
    ///
    /// Frame → content-x reuses the exact snapping/ruler mapping and then adds
    /// `contentOffsetX` to land in viewport (touch) coordinates. Handles are
    /// returned in the store's frame order (ascending, deduplicated).
    static func handles(
        for store: TimelineCutBoundaryCandidateStore,
        contentWidth: CGFloat,
        contentOffsetX: CGFloat,
        totalFrames: Int
    ) -> [TimelineRulerCutBoundaryHandle] {
        let resolvedTotalFrames = max(1, totalFrames)
        let resolvedOffset = contentOffsetX.isFinite ? contentOffsetX : 0
        return store.candidates.map { candidate in
            let frame = FrameClockSync.clampedFrame(candidate.frame, totalFrames: resolvedTotalFrames)
            let contentX = SubtitleSegmentDragPreviewPolicy.contentX(
                frame: frame,
                totalFrames: resolvedTotalFrames,
                contentWidth: contentWidth
            )
            return TimelineRulerCutBoundaryHandle(
                frame: frame,
                x: contentX + resolvedOffset,
                kind: candidate.kind
            )
        }
    }

    // MARK: - 2. Hit-testing

    /// The handle nearest to viewport x `x`, within `radius` points, or `nil`.
    ///
    /// On an exact distance tie the protected (`.exact`) handle wins, mirroring
    /// the boundary-snapping priority where exact outranks detected.
    static func nearestHandle(
        toX x: CGFloat,
        in handles: [TimelineRulerCutBoundaryHandle],
        radius: CGFloat
    ) -> TimelineRulerCutBoundaryHandle? {
        guard x.isFinite, radius.isFinite, radius >= 0 else { return nil }
        var best: TimelineRulerCutBoundaryHandle?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        var bestPriority = Int.min
        for handle in handles {
            let distance = abs(handle.x - x)
            guard distance <= radius else { continue }
            let priority = self.priority(handle.kind)
            if distance < bestDistance || (distance == bestDistance && priority > bestPriority) {
                best = handle
                bestDistance = distance
                bestPriority = priority
            }
        }
        return best
    }

    /// Regions where the parent UIKit scrub overlay must return `false` from
    /// hit-testing so the ruler pin's SwiftUI drag gesture can receive the
    /// touch. Rects use viewport coordinates, matching `TouchView.point`.
    static func scrubExclusionRects(
        handles: [TimelineRulerCutBoundaryHandle],
        rulerHeight: CGFloat,
        viewportSize: CGSize,
        hitRadius: CGFloat = defaultHitRadius
    ) -> [CGRect] {
        guard rulerHeight.isFinite,
              viewportSize.width.isFinite,
              viewportSize.height.isFinite,
              hitRadius.isFinite,
              rulerHeight > 0,
              viewportSize.width > 0,
              viewportSize.height > 0,
              hitRadius >= 0 else {
            return []
        }
        let height = min(rulerHeight, viewportSize.height)
        return handles.compactMap { handle in
            let rect = CGRect(
                x: handle.x - hitRadius,
                y: 0,
                width: hitRadius * 2,
                height: height
            )
            guard rect.maxX >= 0,
                  rect.minX <= viewportSize.width else {
                return nil
            }
            return rect
        }
    }

    static func rulerScrubExclusionRect(
        rulerHeight: CGFloat,
        viewportSize: CGSize
    ) -> CGRect? {
        guard rulerHeight > 0, viewportSize.width > 0, viewportSize.height > 0 else {
            return nil
        }
        return CGRect(
            x: 0,
            y: 0,
            width: viewportSize.width,
            height: min(rulerHeight, viewportSize.height)
        )
    }

    // MARK: - 3. Drag x → frame (source-fps aware)

    /// Convert a drag's viewport x to a source frame, clamped to
    /// `[0, totalFrames]`.
    ///
    /// The conversion goes viewport-x → content-x (`- contentOffsetX`) →
    /// seconds (`/ pointsPerSecond`) → frame via ``FrameClockSync/frame(for:fps:mode:)``
    /// so the result uses the clip's real fps. This is what makes it correct for
    /// non-30-fps clips: the same x + `pointsPerSecond` yields a different frame
    /// for a 24-fps clip than for a 60-fps clip.
    static func frame(
        forDragX dragX: CGFloat,
        contentOffsetX: CGFloat = 0,
        pointsPerSecond: Double,
        fps: Double,
        totalFrames: Int
    ) -> Int {
        let resolvedTotalFrames = max(0, totalFrames)
        guard dragX.isFinite,
              contentOffsetX.isFinite,
              pointsPerSecond.isFinite,
              pointsPerSecond > 0 else {
            return 0
        }
        let contentX = Double(dragX - contentOffsetX)
        let time = contentX / pointsPerSecond
        let frame = FrameClockSync.frame(for: time, fps: fps, mode: .nearest)
        return FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)
    }

    // MARK: - 4. Add / delete gating (exact boundaries are protected)

    /// Whether `handle` may be deleted. `.exact` (user/verified) handles are
    /// protected and can never be deleted.
    static func canDelete(_ handle: TimelineRulerCutBoundaryHandle) -> Bool {
        canDelete(kind: handle.kind)
    }

    /// Whether a handle of `kind` may be deleted. `.exact` is protected.
    static func canDelete(kind: TimelineCutBoundaryCandidate.Kind) -> Bool {
        kind != .exact
    }

    /// Whether a new cut boundary may be added at `frame`.
    ///
    /// Returns `false` when `frame` is out of `[0, totalFrames]` or when adding
    /// would duplicate/overwrite an existing `.exact` boundary. `.exact` frames
    /// are protected: an add is refused if any exact boundary sits within
    /// `minimumExactSeparation` frames (default `0` → refuse only an exact
    /// same-frame collision). Detected boundaries never block an add — the store
    /// deduplicates those on merge.
    static func canAddBoundary(
        atFrame frame: Int,
        in store: TimelineCutBoundaryCandidateStore,
        totalFrames: Int,
        minimumExactSeparation: Int = 0
    ) -> Bool {
        let resolvedTotalFrames = max(0, totalFrames)
        guard frame >= 0, frame <= resolvedTotalFrames else { return false }
        let separation = max(0, minimumExactSeparation)
        let exactFrames = store.exactFrames
        if separation == 0 {
            return !exactFrames.contains(frame)
        }
        for exactFrame in exactFrames where abs(exactFrame - frame) <= separation {
            return false
        }
        return true
    }

    // MARK: - Private

    private static func priority(_ kind: TimelineCutBoundaryCandidate.Kind) -> Int {
        switch kind {
        case .exact:
            return 2
        case .detected:
            return 1
        }
    }
}
