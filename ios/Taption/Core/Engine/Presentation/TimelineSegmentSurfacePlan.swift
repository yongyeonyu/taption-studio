import CoreGraphics
import Foundation

/// GPU-resident subtitle-segment geometry used during every timeline
/// presentation update.
///
/// IMPORTANT!! This is not a bitmap/page scale. Each visible segment owns a
/// retained CALayer whose screen-space position and bounds width are recomputed
/// from the exact project frame on every input update. Text and arrow children
/// keep identity transforms and therefore never grow or squash with zoom.
nonisolated enum TimelineSegmentSurfaceLayerPolicy {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isSurfaceFlagEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_SEGMENT_SURFACE_LAYER") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()

    /// The segment surface rides the spine render clock, so it requires
    /// the slice-1 spine to be on as well.
    nonisolated static var isEnabled: Bool {
        isSurfaceFlagEnabled && TimelineRenderSpinePolicy.isEnabled
    }
}

/// Persistent vector base for clip blocks and filenames. Gesture ownership
/// remains in SwiftUI/UIKit overlays; the base scene only presents immutable
/// frame geometry through retained Core Animation layers.
nonisolated enum TimelineClipSurfaceLayerPolicy {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isSurfaceFlagEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_CLIP_SURFACE_LAYER") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()

    nonisolated static var isEnabled: Bool {
        isSurfaceFlagEnabled && TimelineRenderSpinePolicy.isEnabled
    }
}

/// Stable scene-content revision for the persistent subtitle vector layer.
/// Preview frame ranges and text edits can change before the document's save
/// revision advances, so using only the model revision would make a drag
/// release-only by construction.
nonisolated enum TimelineSegmentSurfaceSnapshotVersion {
    private static let offsetBasis: UInt64 = 14_695_981_039_346_656_037
    private static let prime: UInt64 = 1_099_511_628_211

    static func resolve(
        segments: [TimelineSnapshot.Segment]
    ) -> UInt64 {
        var value = offsetBasis
        mix(UInt64(segments.count), into: &value)
        for segment in segments {
            for byte in segment.id.uuidString.utf8 {
                mix(UInt64(byte), into: &value)
            }
            for byte in segment.text.utf8 {
                mix(UInt64(byte), into: &value)
            }
            mix(
                UInt64(bitPattern: Int64(segment.startFrame)),
                into: &value
            )
            mix(
                UInt64(bitPattern: Int64(segment.endFrame)),
                into: &value
            )
            mix(segment.isGap ? 1 : 0, into: &value)
            mix(UInt64(segment.textTone.rawValue), into: &value)
        }
        return value
    }

    private static func mix(
        _ component: UInt64,
        into value: inout UInt64
    ) {
        value ^= component
        value &*= prime
    }
}

nonisolated enum TimelineSegmentVectorSurfacePlan {
    struct Geometry: Equatable, Sendable {
        let screenRect: CGRect
        let isVisible: Bool
    }

    /// One input-sample projection shared by every subtitle/clip segment. The
    /// frame-to-X transform and fixed-center offset are computed once per
    /// drag/playback/pinch callback, never once per block.
    struct Projection: Equatable, Sendable {
        let totalFrames: Int
        let transform: TimelineFrameXTransform
        let contentOffsetX: CGFloat
        let visibleBounds: CGRect
        let topY: CGFloat
        let height: CGFloat

        /// The two projected edges of one frame-domain segment.
        ///
        /// IMPORTANT!! This is the single arithmetic definition of subtitle
        /// placement. `geometry(startFrame:endFrame:)` and the whole-document
        /// flat pass (`TimelineSegmentFlatGeometryBuffer.project`) both call it,
        /// so the object-walking and flat-array producers are bit-identical by
        /// construction rather than by convention.
        func edgeX(
            startFrame: Int,
            endFrame: Int
        ) -> (minimumX: CGFloat, maximumX: CGFloat) {
            let lower = min(totalFrames, max(0, startFrame))
            let upper = min(totalFrames, max(lower, endFrame))
            return (
                contentOffsetX + transform.contentX(forFrame: lower),
                contentOffsetX + transform.contentX(forFrame: upper)
            )
        }

        /// Screen geometry for a pair of already-projected edges.
        func geometry(minimumX: CGFloat, maximumX: CGFloat) -> Geometry {
            let rect = CGRect(
                x: minimumX,
                y: topY,
                width: max(1, maximumX - minimumX),
                height: height
            )
            return Geometry(
                screenRect: rect,
                isVisible: rect.intersects(visibleBounds)
            )
        }

        func geometry(startFrame: Int, endFrame: Int) -> Geometry {
            let edges = edgeX(startFrame: startFrame, endFrame: endFrame)
            return geometry(
                minimumX: edges.minimumX,
                maximumX: edges.maximumX
            )
        }

        /// Exact frame-domain window represented by the viewport plus vector
        /// overscan. It lets the CALayer host binary-search the immutable
        /// subtitle snapshot instead of scanning hundreds of off-screen rows
        /// on every physical pinch sample.
        var visibleFrameRange: ClosedRange<Int> {
            let lowerContentX = visibleBounds.minX - contentOffsetX
            let upperContentX = visibleBounds.maxX - contentOffsetX
            let lowerFrame = transform.contentFrame(
                atContentX: lowerContentX,
                rounding: .down
            )
            let upperFrame = transform.contentFrame(
                atContentX: upperContentX,
                rounding: .up
            )
            return min(lowerFrame, upperFrame)...max(lowerFrame, upperFrame)
        }
    }

    /// One document-change preparation pass. Gesture callbacks consume this
    /// ordering with a binary search and allocate no candidate arrays.
    static func orderedForVisibility(
        _ segments: [TimelineSnapshot.Segment]
    ) -> [TimelineSnapshot.Segment] {
        func sortsBefore(
            _ lhs: TimelineSnapshot.Segment,
            _ rhs: TimelineSnapshot.Segment
        ) -> Bool {
            let lhsStart = min(lhs.startFrame, lhs.endFrame)
            let rhsStart = min(rhs.startFrame, rhs.endFrame)
            if lhsStart != rhsStart {
                return lhsStart < rhsStart
            }
            return max(lhs.startFrame, lhs.endFrame)
                < max(rhs.startFrame, rhs.endFrame)
        }
        guard segments.count > 1 else { return segments }
        for index in 1..<segments.count
        where sortsBefore(segments[index], segments[index - 1]) {
            return segments.sorted(by: sortsBefore)
        }
        return segments
    }

    /// Returns only segments intersecting the current frame window. `segments`
    /// must use `orderedForVisibility(_:)`; work is O(log n + visible), not
    /// O(all subtitles), and the returned range is a stack value.
    static func visibleSegmentIndexRange(
        segments: [TimelineSnapshot.Segment],
        frameRange: ClosedRange<Int>
    ) -> ClosedRange<Int>? {
        guard !segments.isEmpty else { return nil }
        let lowerFrame = min(frameRange.lowerBound, frameRange.upperBound)
        let upperFrame = max(frameRange.lowerBound, frameRange.upperBound)

        var low = 0
        var high = segments.count
        while low < high {
            let middle = (low + high) / 2
            let start = min(
                segments[middle].startFrame,
                segments[middle].endFrame
            )
            if start > lowerFrame {
                high = middle
            } else {
                low = middle + 1
            }
        }
        var startIndex = max(0, low - 1)
        while startIndex > 0 {
            let previous = segments[startIndex - 1]
            guard max(previous.startFrame, previous.endFrame) >= lowerFrame else {
                break
            }
            startIndex -= 1
        }
        while startIndex < segments.count {
            let segment = segments[startIndex]
            if max(segment.startFrame, segment.endFrame) >= lowerFrame {
                break
            }
            startIndex += 1
        }
        guard startIndex < segments.count else { return nil }

        low = startIndex
        high = segments.count
        while low < high {
            let middle = (low + high) / 2
            let start = min(
                segments[middle].startFrame,
                segments[middle].endFrame
            )
            if start > upperFrame {
                high = middle
            } else {
                low = middle + 1
            }
        }
        let endIndex = min(segments.count - 1, low - 1)
        guard endIndex >= startIndex else { return nil }
        return startIndex...endIndex
    }

    /// - Parameter sharedContentOffsetX: The horizontal projection the render
    ///   clock already published for this tick, i.e. the exact value every
    ///   retained page (`waveform_panel`, `waveform_clip_overlay`,
    ///   `subtitle_frame_track`) translates by.
    ///
    ///   IMPORTANT!! Owner contract, build 666: "룰러랑 자막세그먼트는 싱크가
    ///   맞게 움직이는데 클립세그먼트는 혼자 떨어져서 뒤늦게 따라옴." The clip
    ///   boxes are drawn by this vector surface, and it was the ONLY timeline
    ///   surface that re-derived its own translation here instead of consuming
    ///   the published one. Re-deriving reproduces the shared projection only
    ///   while three separate inputs agree: the render clock's `contentWidth`,
    ///   the width the SwiftUI page was materialized at, and the frame the
    ///   continuous `contentOffsetX` was sampled from (which is a TIME, not the
    ///   nearest-quantized `projectFrame`). Any one of them drifting moves this
    ///   lane alone. Consuming the published projection removes the second
    ///   transform instead of trying to keep two in step.
    ///
    ///   Fail-closed: `nil`, non-finite, or any scaled pinch projection keeps
    ///   the frame-derived offset, because during pinch the published value
    ///   belongs to the unscaled base width.
    static func projection(
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        projectFrame: Int,
        topY: CGFloat,
        height: CGFloat,
        overscan: CGFloat = 64,
        sharedContentOffsetX: CGFloat? = nil
    ) -> Projection {
        let resolvedTotalFrames = max(1, totalFrames)
        let resolvedContentWidth = max(1, contentWidth)
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedHeight = max(1, height)
        let clampedProjectFrame = min(
            resolvedTotalFrames,
            max(0, projectFrame)
        )
        let transform = TimelineFrameXTransform(
            contentWidth: resolvedContentWidth,
            totalFrames: resolvedTotalFrames
        )
        let frameDerivedContentOffsetX =
            resolvedViewportWidth / 2
            - transform.contentX(forFrame: clampedProjectFrame)
        let contentOffsetX: CGFloat = {
            guard let sharedContentOffsetX,
                  sharedContentOffsetX.isFinite else {
                return frameDerivedContentOffsetX
            }
            return sharedContentOffsetX
        }()
        let resolvedOverscan = max(0, overscan)
        return Projection(
            totalFrames: resolvedTotalFrames,
            transform: transform,
            contentOffsetX: contentOffsetX,
            visibleBounds: CGRect(
                x: -resolvedOverscan,
                y: topY,
                width: resolvedViewportWidth + resolvedOverscan * 2,
                height: resolvedHeight
            ),
            topY: topY,
            height: resolvedHeight
        )
    }

    /// Projects a frame-domain segment directly into the viewport for an input
    /// sample. No ancestor layer scale participates in this calculation.
    static func geometry(
        startFrame: Int,
        endFrame: Int,
        totalFrames: Int,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        projectFrame: Int,
        topY: CGFloat,
        height: CGFloat,
        overscan: CGFloat = 64
    ) -> Geometry {
        projection(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            projectFrame: projectFrame,
            topY: topY,
            height: height,
            overscan: overscan
        ).geometry(startFrame: startFrame, endFrame: endFrame)
    }
}

/// Stable 64-bit invalidation token for the retained/vector clip pair. This is
/// presentation identity only; project timing remains exact `Int` frame data.
/// A deterministic token lets both pages swap on the same document boundary
/// without rebuilding either one for ordinary drag/playback samples.
nonisolated enum TimelineClipSurfaceSnapshotVersion {
    private static let offsetBasis: UInt64 = 14_695_981_039_346_656_037
    private static let prime: UInt64 = 1_099_511_628_211

    static func resolve(
        clips: [TimelineSnapshot.Clip],
        isPlaying: Bool
    ) -> UInt64 {
        var value = offsetBasis
        mix(isPlaying ? 1 : 0, into: &value)
        mix(UInt64(clips.count), into: &value)
        for clip in clips {
            for byte in clip.id.utf8 {
                mix(UInt64(byte), into: &value)
            }
            for byte in clip.title.utf8 {
                mix(UInt64(byte), into: &value)
            }
            mix(
                UInt64(bitPattern: Int64(clip.startFrame)),
                into: &value
            )
            mix(
                UInt64(bitPattern: Int64(clip.endFrame)),
                into: &value
            )
            mix(clip.isSelected ? 1 : 0, into: &value)
            mix(clip.deletesTrailingBoundary ? 1 : 0, into: &value)
        }
        return value
    }

    private static func mix(_ component: UInt64, into value: inout UInt64) {
        value ^= component
        value &*= prime
    }
}

/// Prepared clip lookup used by the persistent vector presenter. Clip timing
/// stays in exact Int project frames, while a binary search limits every
/// playback/drag/pinch callback to the visible nodes.
nonisolated enum TimelineClipVectorSurfacePlan {
    static func orderedForVisibility(
        _ clips: [TimelineSnapshot.Clip]
    ) -> [TimelineSnapshot.Clip] {
        clips.sorted { lhs, rhs in
            let lhsStart = min(lhs.startFrame, lhs.endFrame)
            let rhsStart = min(rhs.startFrame, rhs.endFrame)
            if lhsStart != rhsStart {
                return lhsStart < rhsStart
            }
            return max(lhs.startFrame, lhs.endFrame)
                < max(rhs.startFrame, rhs.endFrame)
        }
    }

    static func visibleClipIndexRange(
        clips: [TimelineSnapshot.Clip],
        frameRange: ClosedRange<Int>
    ) -> ClosedRange<Int>? {
        guard !clips.isEmpty else { return nil }
        let lowerFrame = min(frameRange.lowerBound, frameRange.upperBound)
        let upperFrame = max(frameRange.lowerBound, frameRange.upperBound)

        var low = 0
        var high = clips.count
        while low < high {
            let middle = (low + high) / 2
            let start = min(
                clips[middle].startFrame,
                clips[middle].endFrame
            )
            if start > lowerFrame {
                high = middle
            } else {
                low = middle + 1
            }
        }
        var startIndex = max(0, low - 1)
        while startIndex > 0 {
            let previous = clips[startIndex - 1]
            guard max(previous.startFrame, previous.endFrame)
                    >= lowerFrame else {
                break
            }
            startIndex -= 1
        }
        while startIndex < clips.count {
            let clip = clips[startIndex]
            if max(clip.startFrame, clip.endFrame) >= lowerFrame {
                break
            }
            startIndex += 1
        }
        guard startIndex < clips.count else { return nil }

        low = startIndex
        high = clips.count
        while low < high {
            let middle = (low + high) / 2
            let start = min(
                clips[middle].startFrame,
                clips[middle].endFrame
            )
            if start > upperFrame {
                high = middle
            } else {
                low = middle + 1
            }
        }
        let endIndex = min(clips.count - 1, low - 1)
        guard endIndex >= startIndex else { return nil }
        return startIndex...endIndex
    }
}

/// Pure geometry/decision core for the retained segment surface: which
/// fill rects to rasterize at a base content width, and when the retained
/// raster must be rebuilt versus reused via an x-scale transform.
/// Device-free; the CALayer wiring and raster capture live in the host.
nonisolated enum TimelineSegmentSurfaceRasterPlan {
    nonisolated struct FillRect: Equatable, Sendable {
        let id: UUID
        let rect: CGRect
        let isGap: Bool
    }

    /// Raster width cap in points. The retained single surface is a
    /// LOW-ZOOM lever: past this content width a whole-track raster could
    /// not stay crisp, so the surface deactivates and the legacy per-block
    /// path owns rendering.
    static let maxRasterWidth: CGFloat = 8_192

    /// Whether the retained surface can represent the track at this
    /// content width (low-zoom activation window).
    static func supportsSurface(currentContentWidth: CGFloat) -> Bool {
        currentContentWidth.isFinite &&
            currentContentWidth > 0 &&
            currentContentWidth <= maxRasterWidth
    }

    /// Fill rects for every segment at `contentWidth`, in content
    /// coordinates with the track's vertical extent `[0, height)`.
    static func fillRects(
        segments: [TimelineSnapshot.Segment],
        totalFrames: Int,
        contentWidth: CGFloat,
        height: CGFloat
    ) -> [FillRect] {
        guard totalFrames > 0, contentWidth > 0, height > 0 else { return [] }
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        var rects: [FillRect] = []
        rects.reserveCapacity(segments.count)
        for segment in segments {
            let lower = min(max(0, segment.startFrame), totalFrames)
            let upper = min(max(lower, segment.endFrame), totalFrames)
            let minX = transform.contentX(forFrame: lower)
            let maxX = transform.contentX(forFrame: upper)
            rects.append(
                FillRect(
                    id: segment.id,
                    rect: CGRect(x: minX, y: 0, width: max(0, maxX - minX), height: height),
                    isGap: segment.isGap
                )
            )
        }
        return rects
    }

    nonisolated enum RasterDecision: Equatable, Sendable {
        /// Keep the retained raster; reposition with this x-scale.
        case reuse(scaleX: CGFloat)
        /// Capture a fresh raster at the current geometry.
        case reraster
    }

    /// Reuse-vs-reraster for the retained surface. Document mutations
    /// always re-raster; otherwise the crispness-bounded scale reuse of
    /// #6 lever A applies (drift capped at `maxScaleDrift`).
    static func rasterDecision(
        baseDocumentVersion: UInt64?,
        currentDocumentVersion: UInt64,
        baseContentWidth: CGFloat,
        currentContentWidth: CGFloat,
        maxScaleDrift: CGFloat
    ) -> RasterDecision {
        guard let baseDocumentVersion,
              baseDocumentVersion == currentDocumentVersion else {
            return .reraster
        }
        guard baseContentWidth.isFinite, baseContentWidth > 0,
              currentContentWidth.isFinite, currentContentWidth > 0 else {
            return .reraster
        }
        let scaleX = currentContentWidth / baseContentWidth
        let drift = max(scaleX, 1 / scaleX)
        guard drift.isFinite, maxScaleDrift >= 1, drift <= maxScaleDrift else {
            return .reraster
        }
        return .reuse(scaleX: scaleX)
    }
}
