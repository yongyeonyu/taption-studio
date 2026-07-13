import SwiftUI
import Combine
import UIKit

struct SegmentTimelineChromeStyle {
    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat
    let usesDashedStroke: Bool
}

nonisolated struct SegmentTimelineStaticRenderSignature: Equatable {
    struct Block: Equatable {
        let id: UUID
        let rect: CGRect
        let isGap: Bool
    }

    let blocks: [Block]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let usesWhiteMode: Bool

    var c104StableDiagnosticsID: String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        Self.append("blocks:\(blocks.count)", to: &hash)
        for block in blocks {
            Self.append(block.id.uuidString, to: &hash)
            Self.append(Self.roundedRectKey(block.rect), to: &hash)
            Self.append(block.isGap ? "gap" : "subtitle", to: &hash)
        }
        for id in mergePreviewCandidateSegmentIDs.map(\.uuidString).sorted() {
            Self.append("merge:\(id)", to: &hash)
        }
        Self.append(usesWhiteMode ? "white" : "normal", to: &hash)
        return String(hash, radix: 16)
    }

    static func == (
        lhs: SegmentTimelineStaticRenderSignature,
        rhs: SegmentTimelineStaticRenderSignature
    ) -> Bool {
        lhs.blocks == rhs.blocks &&
            lhs.mergePreviewCandidateSegmentIDs == rhs.mergePreviewCandidateSegmentIDs &&
            lhs.usesWhiteMode == rhs.usesWhiteMode
    }

    static func make(
        renderBlocks: [SegmentTimelineRenderBlock],
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        usesWhiteMode: Bool
    ) -> SegmentTimelineStaticRenderSignature {
        SegmentTimelineStaticRenderSignature(
            blocks: renderBlocks.map { block in
                Block(
                    id: block.id,
                    rect: block.rect,
                    isGap: block.segment.isGap
                )
            },
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
        )
    }

    private static func append(_ value: String, to hash: inout UInt64) {
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        hash ^= 0xff
        hash = hash &* 1_099_511_628_211
    }

    private static func roundedRectKey(_ rect: CGRect) -> String {
        [
            rounded(rect.minX),
            rounded(rect.minY),
            rounded(rect.width),
            rounded(rect.height)
        ]
            .map(String.init)
            .joined(separator: ",")
    }

    private static func rounded(_ value: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int((Double(value) * 10).rounded())
    }
}

nonisolated enum SegmentTimelineStaticRenderCacheRebuildReason: String, Equatable {
    case firstRender = "first_render"
    case geometry = "geometry"
    case selection = "selection"
    case mergePreview = "merge_preview"
    case palette = "palette"
    /// Periodic summary emitted while a run of viewport-window-only signature
    /// changes (a scrub/drag scrolling the visible block subset over unchanged
    /// content) is being coalesced off the interaction hot path. Not a rebuild
    /// — it carries the coalesced count so a captured log stays observable
    /// without a synchronous diagnostics write per movement tick.
    case viewportGeometryCoalesced = "viewport_geometry_coalesced"
}

nonisolated enum SegmentTimelineStaticRenderCachePolicy {
    static func shouldRecordRebuild(
        signature: SegmentTimelineStaticRenderSignature,
        contentWidth: CGFloat
    ) -> Bool {
        contentWidth.isFinite && contentWidth > 1 && !signature.blocks.isEmpty
    }

    static func rebuildReason(
        previous: SegmentTimelineStaticRenderSignature?,
        current: SegmentTimelineStaticRenderSignature
    ) -> SegmentTimelineStaticRenderCacheRebuildReason? {
        guard let previous else { return .firstRender }
        guard previous != current else { return nil }
        if previous.blocks != current.blocks {
            return .geometry
        }
        if previous.mergePreviewCandidateSegmentIDs != current.mergePreviewCandidateSegmentIDs {
            return .mergePreview
        }
        if previous.usesWhiteMode != current.usesWhiteMode {
            return .palette
        }
        return .geometry
    }

    /// Content-width snapped to whole milli-points — the zoom authority for
    /// `rebuildEmission`. A sub-milli-point width delta is an imperceptible
    /// fraction of a device pixel (it maps to the same content-x for every
    /// frame), so it is treated as the same zoom. Matches the frame-x cache
    /// signature tolerance.
    static func contentWidthMillis(_ contentWidth: CGFloat) -> Int64 {
        guard contentWidth.isFinite else { return 0 }
        return Int64((Double(contentWidth) * 1_000).rounded())
    }

    /// Splits a static-signature change into a genuine rebuild (an edit, a
    /// zoom, or a palette/merge change — must be recorded) versus a pure
    /// viewport-window change (the visible block subset scrolled while the
    /// drawn content is byte-identical) that can be coalesced off the
    /// interaction hot path.
    ///
    /// A `.geometry` reason fires whenever the ordered visible block array
    /// differs. During a scrub/drag the dominant cause is not a content change
    /// but the render window sliding so a different SUBSET of blocks is
    /// sampled. Two independent authorities decide which it is:
    ///
    /// - `contentRevision` is the block-collection revision. It is bumped only
    ///   when the subtitle list / timing / drag-preview mutates, and never on
    ///   pan, scroll, or zoom — so an unchanged revision proves the subtitle
    ///   content and every block's frame range are identical.
    /// - `contentWidthMillis` captures zoom. Unchanged width proves every frame
    ///   maps to the same content-x, so any block that is visible in both
    ///   frames has the identical rect.
    ///
    /// When a `.geometry` delta occurs with BOTH unchanged, the block array can
    /// only differ because a different visible window was sampled: every
    /// retained per-block raster is identical and re-emitting a rebuild log
    /// line per tick is redundant. Anything else (revision changed ⇒ real edit;
    /// width changed ⇒ zoom; first render / merge / palette) is genuine and
    /// always emits. This is a pure diagnostics/coalescing decision — it never
    /// gates a raster, so no visible surface is ever skipped.
    static func rebuildEmission(
        previous: SegmentTimelineStaticRenderSignature?,
        current: SegmentTimelineStaticRenderSignature,
        previousContentRevision: UInt64?,
        currentContentRevision: UInt64,
        previousContentWidthMillis: Int64?,
        currentContentWidthMillis: Int64
    ) -> SegmentTimelineStaticRenderRebuildEmission {
        guard let reason = rebuildReason(previous: previous, current: current) else {
            return .none
        }
        // First render, merge-preview and palette changes are always genuine;
        // only a pure block-geometry delta is a coalescing candidate.
        guard reason == .geometry else { return .emit(reason) }
        if let previousContentRevision,
           previousContentRevision == currentContentRevision,
           let previousContentWidthMillis,
           previousContentWidthMillis == currentContentWidthMillis {
            return .coalesceViewportGeometry
        }
        return .emit(.geometry)
    }
}

/// Outcome of classifying one static-signature change for diagnostics
/// recording. See `SegmentTimelineStaticRenderCachePolicy.rebuildEmission`.
nonisolated enum SegmentTimelineStaticRenderRebuildEmission: Equatable {
    /// Signatures are equal; nothing to record.
    case none
    /// The visible block window scrolled while the drawn content is unchanged;
    /// coalesce (count it, no synchronous hot-path log line).
    case coalesceViewportGeometry
    /// A genuine content / zoom / palette / merge change; emit with this reason.
    case emit(SegmentTimelineStaticRenderCacheRebuildReason)
}

/// Movement-coalescing policy for the subtitle static render surface.
///
/// A `.geometry` rebuild reason fires whenever any block rect shifts. During a
/// viewport pan/zoom/scroll the block *identities* and their order are
/// unchanged — only their absolute rects scale/translate — so the already
/// rasterized surface can be retained and re-placed with a viewport transform
/// instead of rebuilt every movement step (the dominant `reason=geometry`
/// churn at low zoom). A structural change (blocks added/removed/reordered, or
/// a gap flipping to/from a subtitle) genuinely changes what must be drawn and
/// always rebuilds. The retained surface is rebuilt once movement settles so
/// the final frame is crisp at the resting scale.
///
/// This is the pure decision core; applying the viewport transform to the
/// retained surface and detecting movement/settle is the render-path wiring.
nonisolated enum SegmentTimelineStaticRenderCoalescingPolicy {
    /// Classifies how the block geometry changed between two static signatures.
    nonisolated enum GeometryChangeClass: String, Equatable, Sendable {
        /// Block identities, order, gap flags, and rects are all unchanged.
        case none
        /// Same ordered block identities and gap flags; only rects shifted
        /// (a pan/zoom/scroll viewport transform).
        case transformOnly
        /// Block set, order, or gap flags changed (an edit/mutation); the
        /// retained surface cannot be reused.
        case structural
    }

    nonisolated enum Decision: String, Equatable, Sendable {
        /// Rebuild the static render surface now.
        case rebuild
        /// Keep the last static surface and re-place it with a viewport
        /// transform; defer the rebuild until movement settles.
        case retain
    }

    static func geometryChangeClass(
        previous: SegmentTimelineStaticRenderSignature?,
        current: SegmentTimelineStaticRenderSignature
    ) -> GeometryChangeClass {
        guard let previous else { return .structural }
        let previousBlocks = previous.blocks
        let currentBlocks = current.blocks
        guard previousBlocks.count == currentBlocks.count else { return .structural }
        var sawRectShift = false
        for (lhs, rhs) in zip(previousBlocks, currentBlocks) {
            if lhs.id != rhs.id || lhs.isGap != rhs.isGap {
                return .structural
            }
            if lhs.rect != rhs.rect {
                sawRectShift = true
            }
        }
        return sawRectShift ? .transformOnly : .none
    }

    static func decision(
        reason: SegmentTimelineStaticRenderCacheRebuildReason?,
        geometryChangeClass: GeometryChangeClass,
        isViewportMovementInFlight: Bool
    ) -> Decision {
        // No rebuild reason: the surface already matches, keep it.
        guard let reason else { return .retain }
        // Coalesce only a pure viewport transform while movement is in flight.
        // Structural geometry, first render, merge-preview, and palette changes
        // must rebuild; a settled transform rebuilds once for a crisp frame.
        guard reason == .geometry,
              geometryChangeClass == .transformOnly,
              isViewportMovementInFlight else {
            return .rebuild
        }
        return .retain
    }
}

/// Transform-decoupled static render surface projection (#6 lever A).
///
/// The static subtitle surface is laid out in content coordinates where every
/// block rect is `contentWidth * frame / totalFrames` — exactly linear in
/// `contentWidth`. So a surface rasterized once at a base content width maps
/// onto any other zoom level by a single scale about the content origin
/// (`x = 0`), with no per-block drift. Pan is already handled by the viewport
/// content offset, so the surface's own transform carries only the zoom scale.
///
/// This lets the render core rasterize the static text/chrome once and reposition
/// it with a cheap layer transform across zoom/pan, re-rasterizing only when the
/// intrinsic layout actually changes (structural) or the accumulated scale drift
/// would make the upscaled/downscaled raster look soft (a crispness LOD bound).
///
/// This is the pure geometry/decision core; applying the transform to the
/// retained layer, capturing the base raster, and tuning the crispness bound on
/// device are the render-path wiring.
nonisolated enum SegmentTimelineStaticSurfaceTransformPolicy {
    /// Affine that repositions a base-rasterized static surface onto the current
    /// viewport. `scaleX` is anchored at content `x = 0`; `translateX` stays 0
    /// because pan is applied through the viewport content offset, not the
    /// surface transform.
    nonisolated struct ViewportTransform: Equatable, Sendable {
        let scaleX: CGFloat
        let translateX: CGFloat

        static let identity = ViewportTransform(scaleX: 1, translateX: 0)
    }

    nonisolated enum Projection: Equatable, Sendable {
        /// Reuse the retained base surface, repositioned by this transform.
        case reuse(ViewportTransform)
        /// Rebuild the base surface at the current geometry.
        case reraster
    }

    /// Exact affine mapping a surface rasterized at `baseContentWidth` onto
    /// `currentContentWidth`. Non-finite/non-positive inputs fall back to
    /// identity (the caller should re-raster in that degenerate case).
    static func viewportTransform(
        baseContentWidth: CGFloat,
        currentContentWidth: CGFloat
    ) -> ViewportTransform {
        guard baseContentWidth.isFinite, baseContentWidth > 0,
              currentContentWidth.isFinite, currentContentWidth > 0 else {
            return .identity
        }
        return ViewportTransform(
            scaleX: currentContentWidth / baseContentWidth,
            translateX: 0
        )
    }

    /// Decide whether the retained base surface can be reused with a transform or
    /// must be re-rasterized.
    ///
    /// - `geometryChangeClass` is measured against the surface's BASE signature
    ///   (captured at the last raster), not the immediately previous frame, so a
    ///   long-lived base stays reusable across many transform-only steps.
    /// - `maxScaleDriftForCrispReuse` bounds `max(scale, 1/scale)`; beyond it the
    ///   surface is re-rastered at the new scale to stay crisp. Pass a value the
    ///   device proof tunes (e.g. reuse within half…double, re-raster past it).
    static func projection(
        geometryChangeClass: SegmentTimelineStaticRenderCoalescingPolicy.GeometryChangeClass,
        baseContentWidth: CGFloat,
        currentContentWidth: CGFloat,
        maxScaleDriftForCrispReuse: CGFloat
    ) -> Projection {
        guard geometryChangeClass != .structural else { return .reraster }
        guard baseContentWidth.isFinite, baseContentWidth > 0,
              currentContentWidth.isFinite, currentContentWidth > 0 else {
            return .reraster
        }
        let transform = viewportTransform(
            baseContentWidth: baseContentWidth,
            currentContentWidth: currentContentWidth
        )
        let drift = max(transform.scaleX, 1 / transform.scaleX)
        guard drift.isFinite,
              maxScaleDriftForCrispReuse >= 1,
              drift <= maxScaleDriftForCrispReuse else {
            return .reraster
        }
        return .reuse(transform)
    }
}

/// Zoom-aware geometry quantization for the static render signature (#6 lever C).
///
/// The static signature currently distinguishes block rects at full CGFloat
/// precision, so an imperceptible sub-pixel rect shift during low-zoom movement
/// still reads as a `.geometry` change. Snapping rect x-edges to a bucket sized
/// by how many content points map to one on-screen pixel lets sub-bucket
/// movement compare equal, collapsing invisible churn. The vertical layout is
/// zoom-invariant, so only x is quantized. This is an LOD polish lever — its
/// win is bounded to the sub-perceptible fraction after levers A/D — and the
/// bucket size is a device-tuned visual tradeoff.
nonisolated enum SegmentTimelineStaticRenderQuantizationPolicy {
    /// Content-space quantization bucket in points: half a device pixel worth of
    /// content, given `contentPointsPerScreenPixel` (= visible content width /
    /// viewport width at the current zoom). Never below `minimumBucket`.
    static func quantizationBucket(
        contentPointsPerScreenPixel: CGFloat,
        minimumBucket: CGFloat
    ) -> CGFloat {
        let floorBucket = max(0, minimumBucket.isFinite ? minimumBucket : 0)
        guard contentPointsPerScreenPixel.isFinite, contentPointsPerScreenPixel > 0 else {
            return floorBucket
        }
        return max(floorBucket, contentPointsPerScreenPixel * 0.5)
    }

    /// Snaps a value to the bucket grid so sub-bucket differences compare equal.
    static func quantize(_ value: CGFloat, bucket: CGFloat) -> CGFloat {
        guard bucket.isFinite, bucket > 0, value.isFinite else { return value }
        return (value / bucket).rounded() * bucket
    }

    /// Quantizes a rect's x-edges to the bucket grid, preserving vertical layout.
    static func quantizedRect(_ rect: CGRect, bucket: CGFloat) -> CGRect {
        guard bucket.isFinite, bucket > 0 else { return rect }
        let minX = quantize(rect.minX, bucket: bucket)
        let maxX = quantize(rect.maxX, bucket: bucket)
        return CGRect(x: minX, y: rect.minY, width: max(0, maxX - minX), height: rect.height)
    }
}

/// Low-zoom block coalescing for the static render surface (#6 lever E).
///
/// At low zoom many adjacent blocks render narrower than a pixel, where their
/// text is illegible and each still contributes a primitive and geometry
/// sensitivity. Merging maximal runs of adjacent same-kind (gap/subtitle)
/// sub-pixel blocks into one aggregate fill reduces block count, geometry
/// churn, and glyph raster work. Blocks at or above the render-width threshold
/// pass through untouched, and a kind boundary (gap↔subtitle) always splits a
/// run so fill coloring stays correct. LOD polish — the threshold is a
/// device-tuned visual tradeoff.
nonisolated enum SegmentTimelineLowZoomBlockCoalescingPolicy {
    nonisolated struct AggregateBlock: Equatable, Sendable {
        /// Source block ids merged into this aggregate (single id when unmerged).
        let ids: [UUID]
        let rect: CGRect
        let isGap: Bool
    }

    static func coalesce(
        blocks: [SegmentTimelineStaticRenderSignature.Block],
        minRenderWidth: CGFloat,
        maxVisualGap: CGFloat = 0,
        preservedIDs: Set<UUID> = []
    ) -> [AggregateBlock] {
        guard !blocks.isEmpty else { return [] }
        guard minRenderWidth.isFinite, minRenderWidth > 0 else {
            return blocks.map { AggregateBlock(ids: [$0.id], rect: $0.rect, isGap: $0.isGap) }
        }

        var aggregates: [AggregateBlock] = []
        aggregates.reserveCapacity(blocks.count)

        var runIDs: [UUID] = []
        var runMinX: CGFloat = 0
        var runMaxX: CGFloat = 0
        var runMinY: CGFloat = 0
        var runMaxY: CGFloat = 0
        var runIsGap = false

        func flushRun() {
            guard !runIDs.isEmpty else { return }
            aggregates.append(
                AggregateBlock(
                    ids: runIDs,
                    rect: CGRect(
                        x: runMinX,
                        y: runMinY,
                        width: max(0, runMaxX - runMinX),
                        height: max(0, runMaxY - runMinY)
                    ),
                    isGap: runIsGap
                )
            )
            runIDs = []
        }

        let resolvedMaxVisualGap = maxVisualGap.isFinite ? max(0, maxVisualGap) : 0
        for block in blocks {
            let isSubThreshold = block.rect.width <= minRenderWidth
            if !isSubThreshold || preservedIDs.contains(block.id) {
                flushRun()
                aggregates.append(AggregateBlock(ids: [block.id], rect: block.rect, isGap: block.isGap))
                continue
            }
            let touchesRun = block.rect.minX <= runMaxX + resolvedMaxVisualGap
            if !runIDs.isEmpty, touchesRun, runIsGap == block.isGap {
                runIDs.append(block.id)
                runMinX = min(runMinX, block.rect.minX)
                runMaxX = max(runMaxX, block.rect.maxX)
                runMinY = min(runMinY, block.rect.minY)
                runMaxY = max(runMaxY, block.rect.maxY)
            } else {
                flushRun()
                runIDs = [block.id]
                runMinX = block.rect.minX
                runMaxX = block.rect.maxX
                runMinY = block.rect.minY
                runMaxY = block.rect.maxY
                runIsGap = block.isGap
            }
        }
        flushRun()
        return aggregates
    }
}

/// Dark-flag wiring for the movement-coalescing levers A (transform-
/// decoupled static surface) and D (static rebuild coalescing) on the
/// static fill surface pipeline (#6).
///
/// Launch-frozen, default OFF (`AISS_NLE_STATIC_SURFACE_TRANSFORM=1` to
/// enable) until connected-iPad proof: while a zoom gesture is in flight
/// the retained base raster is repositioned by an exact x-scale instead
/// of re-rasterizing every pinch step.
nonisolated enum SegmentTimelineStaticSurfaceTransformWiring {
    nonisolated static let defaultIsEnabled = false

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_STATIC_SURFACE_TRANSFORM") else {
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

    /// Reuse the base raster within half…double scale; past that the
    /// stretch would look soft, so re-raster (ledger-suggested first
    /// value; device lane tunes).
    static let maxScaleDriftForCrispReuse: CGFloat = 2
}

/// Low-zoom LOD levers C (quantization) and E (block coalescing) on the STATIC
/// render pipeline (#6). Applies only to the static signature/fill/canvas
/// inputs — interaction and text paths keep exact per-segment geometry.
///
/// Default ON (owner approved 2026-07-10) after connected-iPad paired proof:
/// DEX-099 caches improved, DEX-100 analyzer + visual parity PASS at 320
/// subtitles. `AISS_NLE_LOW_ZOOM_LOD=0` force-disables (launch-frozen).
nonisolated enum SegmentTimelineLowZoomLODWiring {
    nonisolated static let defaultIsEnabled = true

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_LOW_ZOOM_LOD") else {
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

    /// Blocks narrower than one device pixel are merged (lever E);
    /// first-wiring value, device lane tunes.
    static func coalescingMinRenderWidth(
        displayScale: CGFloat,
        lodCoalescingMultiplier: CGFloat = 1
    ) -> CGFloat {
        let scale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        let multiplier = lodCoalescingMultiplier.isFinite
            ? max(1, lodCoalescingMultiplier)
            : 1
        return multiplier / scale
    }

    /// LOD-transformed copy of the static render blocks: x-edges snapped
    /// to half-device-pixel buckets (lever C), then adjacent same-kind
    /// sub-pixel runs merged into one aggregate block carrying the first
    /// source block's identity/segment (lever E).
    static func staticRenderBlocks(
        renderBlocks: [SegmentTimelineRenderBlock],
        displayScale: CGFloat,
        disablesCoalescing: Bool,
        lodCoalescingMultiplier: CGFloat = 1,
        visualGroupingMaxGap: CGFloat = 0,
        preservedIDs: Set<UUID> = []
    ) -> [SegmentTimelineRenderBlock] {
        guard !renderBlocks.isEmpty else { return renderBlocks }
        let scale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        let bucket = SegmentTimelineStaticRenderQuantizationPolicy.quantizationBucket(
            contentPointsPerScreenPixel: 1 / scale,
            minimumBucket: 0
        )
        let quantized = renderBlocks.map { block in
            SegmentTimelineRenderBlock(
                id: block.id,
                segment: block.segment,
                rect: SegmentTimelineStaticRenderQuantizationPolicy.quantizedRect(block.rect, bucket: bucket)
            )
        }
        guard !disablesCoalescing else { return quantized }

        let signatureBlocks = quantized.map { block in
            SegmentTimelineStaticRenderSignature.Block(
                id: block.id,
                rect: block.rect,
                isGap: block.segment.isGap
            )
        }
        let aggregates = SegmentTimelineLowZoomBlockCoalescingPolicy.coalesce(
            blocks: signatureBlocks,
            minRenderWidth: max(
                coalescingMinRenderWidth(
                    displayScale: scale,
                    lodCoalescingMultiplier: lodCoalescingMultiplier
                ),
                visualGroupingMaxGap
            ),
            maxVisualGap: visualGroupingMaxGap,
            preservedIDs: preservedIDs
        )
        guard aggregates.count < quantized.count else { return quantized }

        var blocksByID = [UUID: SegmentTimelineRenderBlock](minimumCapacity: quantized.count)
        for block in quantized {
            blocksByID[block.id] = block
        }
        return aggregates.compactMap { aggregate in
            guard let firstID = aggregate.ids.first,
                  let representative = blocksByID[firstID] else { return nil }
            return SegmentTimelineRenderBlock(
                id: firstID,
                segment: representative.segment,
                rect: aggregate.rect
            )
        }
    }
}

/// Mirrors AI Subtitle Studio's ultra-dense timeline aggregation contract.
/// This is presentation-only: source subtitle ids, text, timings, cut edges,
/// hit testing and editing remain owned by the ungrouped model/layout paths.
nonisolated enum SegmentTimelineReadOnlyVisualGroupingPolicy {
    static let maximumDevicePixelGap: CGFloat = 4

    static func isEnabled(
        allowsTimelineEditing: Bool,
        visibleBlockCount: Int,
        pixelsPerSecond: CGFloat
    ) -> Bool {
        guard !allowsTimelineEditing else { return false }
        let count = max(0, visibleBlockCount)
        let density = pixelsPerSecond.isFinite ? max(0, pixelsPerSecond) : 0
        return count >= 180
            || (count >= 72 && density < 24)
            || (count >= 32 && density < 10)
    }

    static func maximumPointGap(displayScale: CGFloat) -> CGFloat {
        let scale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        return maximumDevicePixelGap / scale
    }
}

nonisolated enum SegmentTimelineStaticRenderDiagnostics {
    static func fields(
        reason: SegmentTimelineStaticRenderCacheRebuildReason,
        rebuildCount: Int,
        signature: SegmentTimelineStaticRenderSignature,
        contentWidth: CGFloat,
        isPlaying: Bool = false,
        retainedPlaybackWindow: Bool = false,
        coalescedViewportGeometryCount: Int = 0,
        surfaceRole: String = "subtitle_frame_track"
    ) -> [String: AutomationLogValue] {
        [
            "reason": .string(reason.rawValue),
            "surface_role": .string(surfaceRole),
            "static_rebuild_count": .int(max(0, rebuildCount)),
            "visible_block_count": .int(signature.blocks.count),
            "content_width": .double(round2(Double(contentWidth))),
            "is_playing": .bool(isPlaying),
            "retained_playback_window": .bool(retainedPlaybackWindow),
            // Count of viewport-window-only signature changes (scrub/drag
            // scrolling the visible subset over unchanged content) coalesced
            // since the previous emitted record — the redundant per-tick
            // rebuilds this record replaces.
            "coalesced_viewport_geometry_count": .int(max(0, coalescedViewportGeometryCount)),
            "active_subtitle_id_present": .bool(signature.activeSubtitleID != nil),
            "selected_subtitle_id_present": .bool(signature.selectedSubtitleID != nil),
            "editing_subtitle_id_present": .bool(signature.editingSubtitleID != nil),
            "dynamic_selection_excluded_from_static_signature": .bool(true),
            "merge_preview_count": .int(signature.mergePreviewCandidateSegmentIDs.count),
            "uses_white_mode": .bool(signature.usesWhiteMode),
            "status": .string("ok")
        ]
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

nonisolated struct SegmentTimelineTextLayoutDiagnostics: Equatable {
    static let zero = SegmentTimelineTextLayoutDiagnostics(
        staticTextBlockCount: 0,
        editingTextBlockCount: 0,
        visibleTextLineCount: 0,
        visibleTextCharacterCount: 0,
        usesEquatableStaticTextReuse: false,
        usesRetainedDisplayLineCache: false
    )

    let staticTextBlockCount: Int
    let editingTextBlockCount: Int
    let visibleTextLineCount: Int
    let visibleTextCharacterCount: Int
    let usesEquatableStaticTextReuse: Bool
    let usesRetainedDisplayLineCache: Bool
    let displayLineCacheLookupCount: Int
    let displayLineCacheHitCount: Int
    let displayLineCacheMissCount: Int

    nonisolated init(
        staticTextBlockCount: Int,
        editingTextBlockCount: Int,
        visibleTextLineCount: Int,
        visibleTextCharacterCount: Int,
        usesEquatableStaticTextReuse: Bool,
        usesRetainedDisplayLineCache: Bool = false,
        displayLineCacheLookupCount: Int = 0,
        displayLineCacheHitCount: Int = 0,
        displayLineCacheMissCount: Int = 0
    ) {
        self.staticTextBlockCount = staticTextBlockCount
        self.editingTextBlockCount = editingTextBlockCount
        self.visibleTextLineCount = visibleTextLineCount
        self.visibleTextCharacterCount = visibleTextCharacterCount
        self.usesEquatableStaticTextReuse = usesEquatableStaticTextReuse
        self.usesRetainedDisplayLineCache = usesRetainedDisplayLineCache
        self.displayLineCacheLookupCount = displayLineCacheLookupCount
        self.displayLineCacheHitCount = displayLineCacheHitCount
        self.displayLineCacheMissCount = displayLineCacheMissCount
    }
}

nonisolated struct SegmentTimelineDynamicOverlayDiagnostics: Equatable {
    static let zero = SegmentTimelineDynamicOverlayDiagnostics(
        dynamicFillOverlayCount: 0,
        subtitleTailOverlayCount: 0,
        playheadOverlayCount: 0,
        frameTimeWidgetOverlayCount: 0,
        subtitlePreviewWidgetOverlayCount: 0
    )

    let dynamicFillOverlayCount: Int
    let subtitleTailOverlayCount: Int
    let playheadOverlayCount: Int
    let frameTimeWidgetOverlayCount: Int
    let subtitlePreviewWidgetOverlayCount: Int

    var totalDynamicOverlayCount: Int {
        [
            dynamicFillOverlayCount,
            subtitleTailOverlayCount,
            playheadOverlayCount,
            frameTimeWidgetOverlayCount,
            subtitlePreviewWidgetOverlayCount
        ].reduce(0) { $0 + max(0, $1) }
    }

    func stabilityKey() -> String {
        return [
            "c106-overlay-owner-v1",
            dynamicFillOverlayCount > 0 ? "dynamic-fill-owner" : "dynamic-fill-idle",
            subtitleTailOverlayCount >= 0 ? "tail-owner" : "tail-idle",
            playheadOverlayCount > 0 ? "playhead-owner" : "playhead-idle",
            frameTimeWidgetOverlayCount > 0 ? "frame-time-owner" : "frame-time-idle",
            subtitlePreviewWidgetOverlayCount > 0 ? "subtitle-preview-owner" : "subtitle-preview-idle"
        ].joined(separator: ":")
    }
}

nonisolated struct SegmentTimelineRetainedStaticTextLayerDiagnostics: Equatable {
    static let zero = SegmentTimelineRetainedStaticTextLayerDiagnostics(
        isActive: false,
        primitiveCount: 0,
        swiftUIStaticTextBodyCount: 0,
        skippedInteractiveTextBodyCount: 0,
        displayLineCount: 0,
        rasterCacheLookupCount: 0,
        rasterCacheHitCount: 0,
        rasterCacheMissCount: 0,
        rasterCacheFallbackRenderCount: 0,
        rasterCacheEvictionCount: 0,
        stabilityKey: "idle"
    )

    let isActive: Bool
    let primitiveCount: Int
    let swiftUIStaticTextBodyCount: Int
    let skippedInteractiveTextBodyCount: Int
    let displayLineCount: Int
    let rasterCacheLookupCount: Int
    let rasterCacheHitCount: Int
    let rasterCacheMissCount: Int
    let rasterCacheFallbackRenderCount: Int
    let rasterCacheEvictionCount: Int
    let stabilityKey: String
    let compositedSurfaceCount: Int
    let compositedSurfaceDrawCount: Int
    let compositedSurfaceSourceTileCount: Int
    let surfaceCacheLookupCount: Int
    let surfaceCacheHitCount: Int
    let surfaceCacheMissCount: Int
    let surfaceCacheRebuildCount: Int
    let surfaceCacheFallbackRenderCount: Int
    let surfaceCacheEvictionCount: Int
    let surfaceCacheStabilityKey: String

    init(
        isActive: Bool,
        primitiveCount: Int,
        swiftUIStaticTextBodyCount: Int,
        skippedInteractiveTextBodyCount: Int,
        displayLineCount: Int,
        rasterCacheLookupCount: Int,
        rasterCacheHitCount: Int,
        rasterCacheMissCount: Int,
        rasterCacheFallbackRenderCount: Int,
        rasterCacheEvictionCount: Int,
        stabilityKey: String,
        compositedSurfaceCount: Int = 0,
        compositedSurfaceDrawCount: Int = 0,
        compositedSurfaceSourceTileCount: Int = 0,
        surfaceCacheLookupCount: Int = 0,
        surfaceCacheHitCount: Int = 0,
        surfaceCacheMissCount: Int = 0,
        surfaceCacheRebuildCount: Int = 0,
        surfaceCacheFallbackRenderCount: Int = 0,
        surfaceCacheEvictionCount: Int = 0,
        surfaceCacheStabilityKey: String = "idle"
    ) {
        self.isActive = isActive
        self.primitiveCount = primitiveCount
        self.swiftUIStaticTextBodyCount = swiftUIStaticTextBodyCount
        self.skippedInteractiveTextBodyCount = skippedInteractiveTextBodyCount
        self.displayLineCount = displayLineCount
        self.rasterCacheLookupCount = rasterCacheLookupCount
        self.rasterCacheHitCount = rasterCacheHitCount
        self.rasterCacheMissCount = rasterCacheMissCount
        self.rasterCacheFallbackRenderCount = rasterCacheFallbackRenderCount
        self.rasterCacheEvictionCount = rasterCacheEvictionCount
        self.stabilityKey = stabilityKey
        self.compositedSurfaceCount = compositedSurfaceCount
        self.compositedSurfaceDrawCount = compositedSurfaceDrawCount
        self.compositedSurfaceSourceTileCount = compositedSurfaceSourceTileCount
        self.surfaceCacheLookupCount = surfaceCacheLookupCount
        self.surfaceCacheHitCount = surfaceCacheHitCount
        self.surfaceCacheMissCount = surfaceCacheMissCount
        self.surfaceCacheRebuildCount = surfaceCacheRebuildCount
        self.surfaceCacheFallbackRenderCount = surfaceCacheFallbackRenderCount
        self.surfaceCacheEvictionCount = surfaceCacheEvictionCount
        self.surfaceCacheStabilityKey = surfaceCacheStabilityKey
    }

    var hasCompositedSurfaceCache: Bool {
        compositedSurfaceCount > 0 &&
            surfaceCacheFallbackRenderCount == 0
    }

    var isCompositedSurfaceActive: Bool {
        hasCompositedSurfaceCache && compositedSurfaceDrawCount > 0
    }

    var tileDrawReductionCount: Int {
        max(0, primitiveCount - effectiveStaticTextDrawCount)
    }

    var tileDrawReductionRatio: Double {
        guard primitiveCount > 0 else { return 0 }
        return Double(tileDrawReductionCount) / Double(primitiveCount)
    }

    var effectiveStaticTextDrawCount: Int {
        hasCompositedSurfaceCache ? compositedSurfaceDrawCount : primitiveCount
    }
}

nonisolated struct SegmentTimelineStaticFillSurfaceDiagnostics: Equatable {
    static let zero = SegmentTimelineStaticFillSurfaceDiagnostics(
        isActive: false,
        sourcePrimitiveCount: 0,
        surfaceCount: 0,
        surfaceDrawCount: 0,
        cacheLookupCount: 0,
        cacheHitCount: 0,
        cacheMissCount: 0,
        cacheRebuildCount: 0,
        cacheFallbackRenderCount: 0,
        cacheEvictionCount: 0,
        stabilityKey: "idle"
    )

    let isActive: Bool
    let sourcePrimitiveCount: Int
    let surfaceCount: Int
    let surfaceDrawCount: Int
    let cacheLookupCount: Int
    let cacheHitCount: Int
    let cacheMissCount: Int
    let cacheRebuildCount: Int
    let cacheFallbackRenderCount: Int
    let cacheEvictionCount: Int
    let stabilityKey: String

    var effectiveDrawCount: Int {
        isActive && cacheFallbackRenderCount == 0 ? surfaceDrawCount : sourcePrimitiveCount
    }

    var skippedPrimitiveDrawCount: Int {
        max(0, sourcePrimitiveCount - effectiveDrawCount)
    }

    var drawReductionRatio: Double {
        guard sourcePrimitiveCount > 0 else { return 0 }
        return Double(skippedPrimitiveDrawCount) / Double(sourcePrimitiveCount)
    }

    var ownerCandidate: String {
        guard sourcePrimitiveCount > 0 else { return "none" }
        guard cacheFallbackRenderCount == 0 else {
            return "static_canvas_cache_churn"
        }
        guard isActive, skippedPrimitiveDrawCount > 0 else {
            return "static_canvas_fill_primitives"
        }
        return "viewport_page_static_canvas_cache"
    }
}

nonisolated struct SegmentTimelineViewportStaticFillSurfacePruningDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportStaticFillSurfacePruningDiagnostics(
        resolvedSurfaceCount: 0,
        drawnSurfaceCount: 0,
        viewportMinX: 0,
        viewportMaxX: 0
    )

    let resolvedSurfaceCount: Int
    let drawnSurfaceCount: Int
    let viewportMinX: CGFloat
    let viewportMaxX: CGFloat

    var isActive: Bool {
        resolvedSurfaceCount > drawnSurfaceCount
    }

    var prunedSurfaceCount: Int {
        max(0, resolvedSurfaceCount - drawnSurfaceCount)
    }

    var prunedSurfaceRatio: Double {
        guard resolvedSurfaceCount > 0 else { return 0 }
        return Double(prunedSurfaceCount) / Double(resolvedSurfaceCount)
    }

    var ownerCandidate: String {
        guard resolvedSurfaceCount > 0 else { return "none" }
        return isActive
            ? "viewport_static_canvas_surface_pruning"
            : "static_canvas_surface_pruning_not_needed"
    }
}

nonisolated struct SegmentTimelineViewportStaticTextSurfacePruningDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportStaticTextSurfacePruningDiagnostics(
        resolvedSurfaceCount: 0,
        drawnSurfaceCount: 0,
        viewportMinX: 0,
        viewportMaxX: 0
    )

    let resolvedSurfaceCount: Int
    let drawnSurfaceCount: Int
    let viewportMinX: CGFloat
    let viewportMaxX: CGFloat

    var isActive: Bool {
        resolvedSurfaceCount > drawnSurfaceCount
    }

    var prunedSurfaceCount: Int {
        max(0, resolvedSurfaceCount - drawnSurfaceCount)
    }

    var prunedSurfaceRatio: Double {
        guard resolvedSurfaceCount > 0 else { return 0 }
        return Double(prunedSurfaceCount) / Double(resolvedSurfaceCount)
    }

    var ownerCandidate: String {
        guard resolvedSurfaceCount > 0 else { return "none" }
        return isActive
            ? "viewport_static_text_surface_pruning"
            : "static_text_surface_pruning_not_needed"
    }
}

nonisolated struct SegmentTimelineViewportStaticTextSourceWindow: Equatable, Sendable {
    let minX: CGFloat
    let maxX: CGFloat

    var width: CGFloat {
        max(0, maxX - minX)
    }

    func intersects(_ rect: CGRect) -> Bool {
        rect.maxX >= minX && rect.minX <= maxX
    }
}

nonisolated enum SegmentTimelineViewportStaticTextSourcePruningPolicy {
    static func sourceWindow(
        viewportMinX: CGFloat,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        viewportPaddingCount: CGFloat = 1
    ) -> SegmentTimelineViewportStaticTextSourceWindow {
        let resolvedContentWidth = max(0, contentWidth)
        let resolvedViewportWidth = max(1, min(max(1, viewportWidth), max(1, resolvedContentWidth)))
        let resolvedPadding = max(0, viewportPaddingCount) * resolvedViewportWidth
        let clampedViewportMinX = min(max(0, viewportMinX), max(0, resolvedContentWidth))
        let minX = max(0, clampedViewportMinX - resolvedPadding)
        let maxX = min(
            resolvedContentWidth,
            clampedViewportMinX + resolvedViewportWidth + resolvedPadding
        )
        return SegmentTimelineViewportStaticTextSourceWindow(
            minX: minX,
            maxX: max(minX, maxX)
        )
    }

    static func keepsStaticTextSource(
        segmentID: UUID,
        rect: CGRect,
        criticalSegmentIDs: Set<UUID>,
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow
    ) -> Bool {
        criticalSegmentIDs.contains(segmentID) || sourceWindow.intersects(rect)
    }
}

nonisolated struct SegmentTimelineViewportStaticTextSourcePruningDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportStaticTextSourcePruningDiagnostics(
        baselineStaticTextBlockCount: 0,
        preparedStaticTextBlockCount: 0,
        criticalPreservedStaticTextBlockCount: 0,
        viewportMinX: 0,
        viewportMaxX: 0
    )

    let baselineStaticTextBlockCount: Int
    let preparedStaticTextBlockCount: Int
    let criticalPreservedStaticTextBlockCount: Int
    let viewportMinX: CGFloat
    let viewportMaxX: CGFloat

    var isActive: Bool {
        baselineStaticTextBlockCount > preparedStaticTextBlockCount
    }

    var skippedStaticTextBlockCount: Int {
        max(0, baselineStaticTextBlockCount - preparedStaticTextBlockCount)
    }

    var skippedStaticTextBlockRatio: Double {
        guard baselineStaticTextBlockCount > 0 else { return 0 }
        return Double(skippedStaticTextBlockCount) / Double(baselineStaticTextBlockCount)
    }

    var ownerCandidate: String {
        guard baselineStaticTextBlockCount > 0 else { return "none" }
        return isActive
            ? "viewport_static_text_source_pruning"
            : "static_text_source_pruning_not_needed"
    }
}

nonisolated struct SegmentTimelinePrimitivePressureDiagnostics: Equatable {
    static let zero = SegmentTimelinePrimitivePressureDiagnostics(
        staticRenderPrimitiveCount: 0,
        interactiveSegmentPrimitiveCount: 0,
        chromeOverlayPrimitiveCount: 0,
        localizedPlaybackPrimitiveCount: 0,
        dynamicOverlayPrimitiveCount: 0,
        playheadTailPrimitiveCount: 0,
        retainedStaticGeometryPrimitiveCount: 0,
        retainedStaticGeometryFrameSpan: 0,
        staticGeometryRetainedDuringPlayback: false,
        dynamicOverlaySeparatedFromStaticGeometry: true
    )

    let staticRenderPrimitiveCount: Int
    let interactiveSegmentPrimitiveCount: Int
    let chromeOverlayPrimitiveCount: Int
    let localizedPlaybackPrimitiveCount: Int
    let dynamicOverlayPrimitiveCount: Int
    let playheadTailPrimitiveCount: Int
    let retainedStaticGeometryPrimitiveCount: Int
    let retainedStaticGeometryFrameSpan: Int
    let staticGeometryRetainedDuringPlayback: Bool
    let dynamicOverlaySeparatedFromStaticGeometry: Bool

    var visibleDensityCount: Int {
        max(0, staticRenderPrimitiveCount)
    }

    var staticLikePrimitiveCount: Int {
        max(0, staticRenderPrimitiveCount)
            + max(0, interactiveSegmentPrimitiveCount)
            + max(0, chromeOverlayPrimitiveCount)
    }

    var dynamicPrimitiveCount: Int {
        max(0, dynamicOverlayPrimitiveCount)
            + max(0, localizedPlaybackPrimitiveCount)
            + max(0, playheadTailPrimitiveCount)
    }

    var totalPrimitiveCount: Int {
        staticLikePrimitiveCount + dynamicPrimitiveCount
    }

    var primitivePressureScore: Double {
        let density = max(1, visibleDensityCount)
        let rawScore = Double(totalPrimitiveCount) / Double(density)
        return (rawScore * 100).rounded() / 100
    }

    var primitivePressureViolationCount: Int {
        dynamicOverlaySeparatedFromStaticGeometry ? 0 : 1
    }

    var ownerCandidate: String {
        if !staticGeometryRetainedDuringPlayback && staticRenderPrimitiveCount > 0 {
            return "retained_static_geometry"
        }
        if dynamicPrimitiveCount > staticLikePrimitiveCount {
            return "dynamic_primitive_pressure"
        }
        if visibleDensityCount >= 64,
           staticLikePrimitiveCount >= max(1, dynamicPrimitiveCount) * 4 {
            return "dense_subtitle_track_primitives"
        }
        return "none"
    }
}

nonisolated struct SegmentTimelineDensePrimitiveReducerDiagnostics: Equatable {
    static let zero = SegmentTimelineDensePrimitiveReducerDiagnostics(
        isActive: false,
        visibleBlockCount: 0,
        baselineInteractiveSegmentPrimitiveCount: 0,
        baselineChromeOverlayPrimitiveCount: 0,
        interactionCriticalSegmentCount: 0,
        trackHitTestOverlayPrimitiveCount: 0
    )

    let isActive: Bool
    let visibleBlockCount: Int
    let baselineInteractiveSegmentPrimitiveCount: Int
    let baselineChromeOverlayPrimitiveCount: Int
    let interactionCriticalSegmentCount: Int
    let trackHitTestOverlayPrimitiveCount: Int

    var baselineStaticPrimitiveCount: Int {
        max(0, visibleBlockCount)
            + max(0, baselineInteractiveSegmentPrimitiveCount)
            + max(0, baselineChromeOverlayPrimitiveCount)
    }

    func skippedInteractiveSegmentPrimitiveCount(actual: Int) -> Int {
        max(0, baselineInteractiveSegmentPrimitiveCount - max(0, actual))
    }

    func hitTestOnlyPrimitiveCount(actualInteractivePrimitiveCount: Int) -> Int {
        let overlayCount = max(0, trackHitTestOverlayPrimitiveCount)
        if overlayCount > 0 {
            return overlayCount
        }
        return skippedInteractiveSegmentPrimitiveCount(actual: actualInteractivePrimitiveCount)
    }

    func inputHitTestPrimitiveCount(actualInteractivePrimitiveCount: Int) -> Int {
        max(0, actualInteractivePrimitiveCount)
            + hitTestOnlyPrimitiveCount(actualInteractivePrimitiveCount: actualInteractivePrimitiveCount)
    }

    func inputHitTestCoverageCount(actualInteractivePrimitiveCount: Int) -> Int {
        max(0, actualInteractivePrimitiveCount)
            + skippedInteractiveSegmentPrimitiveCount(actual: actualInteractivePrimitiveCount)
    }

    func inputHitTestPreservationViolationCount(actualInteractivePrimitiveCount: Int) -> Int {
        guard isActive else { return 0 }
        return inputHitTestCoverageCount(actualInteractivePrimitiveCount: actualInteractivePrimitiveCount) >= max(0, visibleBlockCount) ? 0 : 1
    }

    func skippedChromeOverlayPrimitiveCount(actual: Int) -> Int {
        max(0, baselineChromeOverlayPrimitiveCount - max(0, actual))
    }

    func reductionCount(actualStaticPrimitiveCount: Int) -> Int {
        max(0, baselineStaticPrimitiveCount - max(0, actualStaticPrimitiveCount))
    }

    func reductionRatio(actualStaticPrimitiveCount: Int) -> Double {
        let baseline = max(1, baselineStaticPrimitiveCount)
        let ratio = Double(reductionCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount)) / Double(baseline)
        return (ratio * 1_000).rounded() / 1_000
    }

    func violationCount(actualStaticPrimitiveCount: Int) -> Int {
        guard isActive else { return 0 }
        return reductionCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount) > 0 ? 0 : 1
    }

    func ownerCandidate(actualStaticPrimitiveCount: Int) -> String {
        guard isActive else { return "not_active" }
        if violationCount(actualStaticPrimitiveCount: actualStaticPrimitiveCount) > 0 {
            return "dense_subtitle_track_primitives"
        }
        return "dense_subtitle_track_primitives_reduced"
    }
}

nonisolated enum SegmentTimelineDenseHitTestOverlayPolicy {
    static func isActive(
        isReducerActive: Bool,
        hitTestOnlyTargetCount: Int
    ) -> Bool {
        isReducerActive && hitTestOnlyTargetCount > 0
    }

    static func targetIndex(
        atContentX contentX: CGFloat,
        targetCount: Int,
        isGapAt: (Int) -> Bool,
        startXAt: (Int) -> CGFloat,
        widthAt: (Int) -> CGFloat,
        visualXAt: (Int) -> CGFloat,
        visualWidthAt: (Int) -> CGFloat
    ) -> Int? {
        guard targetCount > 0 else { return nil }
        for index in 0..<targetCount {
            let targetX = isGapAt(index) ? startXAt(index) : visualXAt(index)
            let targetWidth = max(1, isGapAt(index) ? widthAt(index) : visualWidthAt(index))
            if contentX >= targetX && contentX <= targetX + targetWidth {
                return index
            }
        }
        return nil
    }

    static func localX(
        forContentX contentX: CGFloat,
        isGap: Bool,
        startX: CGFloat,
        width: CGFloat,
        visualX: CGFloat,
        visualWidth: CGFloat
    ) -> CGFloat {
        let targetX = isGap ? startX : visualX
        let targetWidth = max(1, isGap ? width : visualWidth)
        return min(max(contentX - targetX, 0), targetWidth)
    }

    static func tapFrame(
        localX: CGFloat,
        width: CGFloat,
        startFrame: Int,
        endFrame: Int
    ) -> Int {
        let boundedX = min(max(localX, 0), max(width, 1))
        let frameSpan = max(1, endFrame - startFrame)
        let offsetFrame = Int((boundedX / max(width, 1) * CGFloat(frameSpan)).rounded())
        let frame = startFrame + offsetFrame
        let upperPlayableFrame = max(startFrame, endFrame - 1)
        return min(max(frame, startFrame), upperPlayableFrame)
    }
}

nonisolated enum SegmentTimelineDensePrimitiveReducerPolicy {
    static let denseVisibleBlockThreshold = 32

    /// Idle activation additionally requires blocks too narrow for
    /// per-block gestures (long-press merge, boundary arrows) to be
    /// meaningful; above this average width the per-view path keeps
    /// full interaction fidelity.
    static let idleDenseMaxAveragePointsPerBlock: CGFloat = 12

    static func isActive(
        isPlaying: Bool,
        usesLocalizedPlaybackVisualTransaction: Bool,
        visibleBlockCount: Int,
        staticTextBlockCount: Int,
        editingTextBlockCount: Int
    ) -> Bool {
        isPlaying &&
            usesLocalizedPlaybackVisualTransaction &&
            visibleBlockCount >= denseVisibleBlockThreshold &&
            staticTextBlockCount == 0 &&
            editingTextBlockCount == 0
    }

    /// c114 idle extension: the reducer originally engaged only during
    /// playback, so an idle fit-zoom timeline still materialized every
    /// visible block as an interactive SwiftUI subtree (gestures + UIKit
    /// tap recognizer + chrome overlay each), which is the dominant jank
    /// source with hundreds of segments. Interaction-critical segments
    /// (selection, editing, drags) stay per-view via the same critical-ID
    /// partition as the playback path.
    static func isActiveAtIdle(
        isPlaying: Bool,
        isSubtitleEditModeActive: Bool,
        hasActiveTrackGesture: Bool,
        showsBoundaryArrowHandles: Bool,
        visibleBlockCount: Int,
        staticTextBlockCount: Int,
        editingTextBlockCount: Int,
        viewportWidth: CGFloat
    ) -> Bool {
        // Edit mode no longer disables the idle dense reducer (owner directive
        // 20260708: fit-zoom edit-mode entry lagged and delayed the keyboard
        // because every sub-pixel segment still mounted a full interactive
        // view). Interaction-critical segments (selected/editing/handles/
        // merge) keep full per-block views via the same critical partition,
        // and the C137 hit-test overlay already routes edit-mode taps to
        // editing-focus transfer. The editing text block only exempts the
        // gate in edit mode because that block is interaction-critical and
        // keeps its text field; outside edit mode editing text still
        // disables the reducer.
        guard !isPlaying,
              !hasActiveTrackGesture,
              !showsBoundaryArrowHandles,
              staticTextBlockCount == 0,
              isSubtitleEditModeActive || editingTextBlockCount == 0,
              visibleBlockCount >= denseVisibleBlockThreshold,
              viewportWidth > 0
        else { return false }
        return viewportWidth / CGFloat(visibleBlockCount) <= idleDenseMaxAveragePointsPerBlock
    }

    static func keepsPerBlockPrimitive(
        isReducerActive: Bool,
        segmentID: UUID,
        criticalSegmentIDs: Set<UUID>
    ) -> Bool {
        !isReducerActive || criticalSegmentIDs.contains(segmentID)
    }

    static func needsHitTestOnlyPrimitive(
        isReducerActive: Bool,
        segmentID: UUID,
        criticalSegmentIDs: Set<UUID>
    ) -> Bool {
        isReducerActive && !criticalSegmentIDs.contains(segmentID)
    }
}

nonisolated struct SegmentTimelineViewportOverdrawDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportOverdrawDiagnostics(
        viewportWidth: 0,
        contentWidth: 0,
        contentOffsetX: 0,
        fullWidthTimelineLayerCount: 0
    )

    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let contentOffsetX: CGFloat
    let fullWidthTimelineLayerCount: Int

    var isActive: Bool {
        viewportWidth > 1 && contentWidth > viewportWidth && fullWidthTimelineLayerCount > 0
    }

    var visibleContentStartX: CGFloat {
        min(max(0, -contentOffsetX), max(0, contentWidth))
    }

    var visibleContentEndX: CGFloat {
        min(max(visibleContentStartX, visibleContentStartX + viewportWidth), max(0, contentWidth))
    }

    var visibleContentWidth: CGFloat {
        max(0, visibleContentEndX - visibleContentStartX)
    }

    var contentToViewportWidthRatio: Double {
        Double(max(0, contentWidth)) / Double(max(1, viewportWidth))
    }

    var fullWidthLayerExcessWidth: CGFloat {
        max(0, contentWidth - viewportWidth)
    }

    var fullWidthLayerDrawAreaRatio: Double {
        contentToViewportWidthRatio * Double(max(0, fullWidthTimelineLayerCount))
    }

    var ownerCandidate: String {
        guard isActive else { return "none" }
        if contentToViewportWidthRatio >= 20 && fullWidthTimelineLayerCount >= 3 {
            return "full_width_timeline_layers"
        }
        return "viewport_overdraw_watch"
    }
}

nonisolated struct SegmentTimelineViewportLayerClipDiagnostics: Equatable {
    static let zero = SegmentTimelineViewportLayerClipDiagnostics(
        viewportWidth: 0,
        contentWidth: 0,
        contentOffsetX: 0,
        sourceFullWidthTimelineLayerCount: 0,
        clippedTimelineLayerCount: 0,
        hitTestOverlayPreserved: true
    )

    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let contentOffsetX: CGFloat
    let sourceFullWidthTimelineLayerCount: Int
    let clippedTimelineLayerCount: Int
    let hitTestOverlayPreserved: Bool

    var isActive: Bool {
        viewportWidth > 1 &&
            contentWidth > viewportWidth &&
            sourceFullWidthTimelineLayerCount > 0 &&
            clippedTimelineLayerCount > 0
    }

    var layerOriginX: CGFloat {
        let maximumOriginX = max(0, contentWidth - layerWidth)
        return min(max(0, -contentOffsetX), maximumOriginX)
    }

    var layerWidth: CGFloat {
        let maxContentWidth = max(1, contentWidth)
        return max(1, min(max(1, viewportWidth), maxContentWidth))
    }

    var fullWidthTimelineLayerCountAfter: Int {
        guard isActive else {
            return max(0, sourceFullWidthTimelineLayerCount - clippedTimelineLayerCount)
        }
        return 0
    }

    var layerWidthReductionRatio: Double {
        guard contentWidth > 1 else { return 0 }
        return max(
            0,
            min(1, Double(max(0, contentWidth - layerWidth)) / Double(contentWidth))
        )
    }

    var viewportLayerDrawAreaRatio: Double {
        Double(max(0, clippedTimelineLayerCount)) *
            Double(max(1, layerWidth)) / Double(max(1, viewportWidth))
    }

    var fullWidthDrawAreaReductionRatio: Double {
        let baseline = Double(max(0, sourceFullWidthTimelineLayerCount)) *
            Double(max(1, contentWidth)) / Double(max(1, viewportWidth))
        guard baseline > 0 else { return 0 }
        return max(0, min(1, (baseline - viewportLayerDrawAreaRatio) / baseline))
    }

    var visibleContentCoverageRatio: Double {
        let contentRight = max(0, contentWidth)
        let visibleWidth = max(1, min(layerOriginX + viewportWidth, contentRight) - layerOriginX)
        return max(0, min(1, Double(layerWidth) / Double(visibleWidth)))
    }

    var ownerCandidate: String {
        guard isActive else { return "none" }
        return fullWidthTimelineLayerCountAfter == 0
            ? "viewport_layer_clipping_applied"
            : "full_width_layers_remaining"
    }
}

nonisolated struct SegmentTimelineVisibleLayoutPrecomputeDiagnostics {
    static let zero = SegmentTimelineVisibleLayoutPrecomputeDiagnostics(
        isActive: false,
        lookupCount: 0,
        hitCount: 0,
        missCount: 0,
        cacheHit: false,
        blockCount: 0,
        retainedFrameSpan: 0
    )

    let isActive: Bool
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let cacheHit: Bool
    let blockCount: Int
    let retainedFrameSpan: Int
}

nonisolated enum SegmentTimelineRenderPacketDiagnostics {
    static func fields(
        reason: String,
        sampleIndex: Int,
        renderBlocks: [SegmentTimelineRenderBlock],
        contentWidth: CGFloat,
        currentFrame: Int,
        totalFrames: Int,
        sourceFPS: Double,
        observerFPS: Int,
        displayFPS: Int,
        isPlaying: Bool,
        retainedPlaybackWindow: Bool,
        isC103VisibleRangeFilteringActive: Bool = false,
        visibleSubtitleRenderNodeCount: Int? = nil,
        subtitleRenderNodeSkippedCount: Int? = nil,
        frameTimeWidgetSyncSampleCount: Int? = nil,
        renderFrameRange: ClosedRange<Int>? = nil,
        retainedRenderWindowState: String = "unknown",
        retainedRenderWindowCacheHit: Bool = false,
        staticRenderSignatureID: String? = nil,
        textLayoutDiagnostics: SegmentTimelineTextLayoutDiagnostics = .zero,
        dynamicOverlayDiagnostics: SegmentTimelineDynamicOverlayDiagnostics = .zero,
        retainedStaticTextLayerDiagnostics: SegmentTimelineRetainedStaticTextLayerDiagnostics = .zero,
        primitivePressureDiagnostics: SegmentTimelinePrimitivePressureDiagnostics = .zero,
        densePrimitiveReducerDiagnostics: SegmentTimelineDensePrimitiveReducerDiagnostics = .zero,
        viewportStaticTextSourcePruningDiagnostics: SegmentTimelineViewportStaticTextSourcePruningDiagnostics = .zero,
        viewportStaticTextSurfacePruningDiagnostics: SegmentTimelineViewportStaticTextSurfacePruningDiagnostics = .zero,
        viewportOverdrawDiagnostics: SegmentTimelineViewportOverdrawDiagnostics = .zero,
        viewportLayerClipDiagnostics: SegmentTimelineViewportLayerClipDiagnostics = .zero,
        staticFillSurfaceDiagnostics: SegmentTimelineStaticFillSurfaceDiagnostics = .zero,
        viewportStaticFillSurfacePruningDiagnostics: SegmentTimelineViewportStaticFillSurfacePruningDiagnostics = .zero,
        visibleLayoutPrecomputeDiagnostics: SegmentTimelineVisibleLayoutPrecomputeDiagnostics = .zero,
        surfaceRole: String = "subtitle_frame_track"
    ) -> [String: AutomationLogValue] {
        let windowLower = max(0, renderFrameRange?.lowerBound ?? 0)
        let windowUpper = max(windowLower, renderFrameRange?.upperBound ?? windowLower)
        let stableSignatureID = staticRenderSignatureID ?? "unavailable"
        let stableKey = [
            "\(windowLower)",
            "\(windowUpper)",
            "\(renderBlocks.count)",
            "\(Int(Double(contentWidth).rounded()))",
            stableSignatureID
        ].joined(separator: ":")
        let dynamicOverlayStabilityKey = dynamicOverlayDiagnostics.stabilityKey()
        let c114ReductionRatio = densePrimitiveReducerDiagnostics.reductionRatio(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114ViolationCount = densePrimitiveReducerDiagnostics.violationCount(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114InteractiveReductionCount = densePrimitiveReducerDiagnostics.skippedInteractiveSegmentPrimitiveCount(
            actual: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114HitTestOnlyPrimitiveCount = densePrimitiveReducerDiagnostics.hitTestOnlyPrimitiveCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestPrimitiveCount = densePrimitiveReducerDiagnostics.inputHitTestPrimitiveCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestCoverageCount = densePrimitiveReducerDiagnostics.inputHitTestCoverageCount(
            actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
        )
        let c114InputHitTestPreservationViolationCount = densePrimitiveReducerDiagnostics
            .inputHitTestPreservationViolationCount(
                actualInteractivePrimitiveCount: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
            )
        let c114ChromeReductionCount = densePrimitiveReducerDiagnostics.skippedChromeOverlayPrimitiveCount(
            actual: primitivePressureDiagnostics.chromeOverlayPrimitiveCount
        )
        let c114StaticReductionCount = densePrimitiveReducerDiagnostics.reductionCount(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c114ReducedStaticPrimitivePressureScore = round2(
            Double(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)) /
                Double(max(1, primitivePressureDiagnostics.visibleDensityCount))
        )
        let c114OwnerCandidate = densePrimitiveReducerDiagnostics.ownerCandidate(
            actualStaticPrimitiveCount: primitivePressureDiagnostics.staticLikePrimitiveCount
        )
        let c117CompositorOwnerCandidate: String = {
            if staticFillSurfaceDiagnostics.ownerCandidate == "viewport_page_static_canvas_cache" {
                return "static_canvas_surface_cache"
            }
            if retainedStaticTextLayerDiagnostics.primitiveCount > 0 {
                return "retained_static_text_compositor"
            }
            if dynamicOverlayDiagnostics.totalDynamicOverlayCount > 6 {
                return "dynamic_overlay_fanout"
            }
            if primitivePressureDiagnostics.staticRenderPrimitiveCount > 0 {
                return "static_fill_compositor"
            }
            return "none"
        }()
        let c122EffectiveStaticCanvasDrawCount = staticFillSurfaceDiagnostics.sourcePrimitiveCount > 0
            ? staticFillSurfaceDiagnostics.effectiveDrawCount
            : primitivePressureDiagnostics.staticRenderPrimitiveCount
        return [
            "reason": .string(reason),
            "surface_role": .string(surfaceRole),
            "render_packet_sample_index": .int(max(1, sampleIndex)),
            "timeline_render_backend": .string("swiftui"),
            "render_backend": .string("swiftui"),
            "visible_segment_count": .int(renderBlocks.count),
            "content_width": .double(round2(Double(contentWidth))),
            "current_frame": .int(max(0, currentFrame)),
            "total_frames": .int(max(0, totalFrames)),
            "source_fps": .double(round2(sourceFPS)),
            "observer_fps": .int(observerFPS),
            "display_hz": .int(displayFPS),
            "display_fps": .int(displayFPS),
            "is_playing": .bool(isPlaying),
            "retained_playback_window": .bool(retainedPlaybackWindow),
            "is_c103_visible_range_filtering_active": .bool(isC103VisibleRangeFilteringActive),
            "visible_subtitle_render_node_count": .int(max(0, visibleSubtitleRenderNodeCount ?? renderBlocks.count)),
            "subtitle_render_node_skipped_count": .int(max(0, subtitleRenderNodeSkippedCount ?? 0)),
            "frame_time_widget_sync_sample_count": .int(max(0, frameTimeWidgetSyncSampleCount ?? sampleIndex)),
            "c104_render_window_lower_frame": .int(windowLower),
            "c104_render_window_upper_frame": .int(windowUpper),
            "c104_render_window_frame_span": .int(max(0, windowUpper - windowLower)),
            "c104_retained_render_window_state": .string(retainedRenderWindowState),
            "c104_retained_render_window_cache_hit": .bool(retainedRenderWindowCacheHit),
            "c104_static_render_signature_id": .string(stableSignatureID),
            "c104_render_packet_stability_key": .string(stableKey),
            "is_c132_retained_visible_window_layout_cache_active": .bool(
                visibleLayoutPrecomputeDiagnostics.isActive
            ),
            "c132_retained_visible_window_layout_cache_lookup_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.lookupCount)
            ),
            "c132_retained_visible_window_layout_cache_hit_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.hitCount)
            ),
            "c132_retained_visible_window_layout_cache_miss_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.missCount)
            ),
            "c132_retained_visible_window_layout_cache_hit": .bool(
                visibleLayoutPrecomputeDiagnostics.cacheHit
            ),
            "c132_retained_visible_window_layout_cache_block_count": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.blockCount)
            ),
            "c132_retained_visible_window_layout_cache_frame_span": .int(
                max(0, visibleLayoutPrecomputeDiagnostics.retainedFrameSpan)
            ),
            "c105_text_measurement_static_block_count": .int(max(0, textLayoutDiagnostics.staticTextBlockCount)),
            "c105_text_measurement_editing_block_count": .int(max(0, textLayoutDiagnostics.editingTextBlockCount)),
            "c105_text_measurement_line_count": .int(max(0, textLayoutDiagnostics.visibleTextLineCount)),
            "c105_text_measurement_character_count": .int(max(0, textLayoutDiagnostics.visibleTextCharacterCount)),
            "c105_static_text_equatable_reuse_active": .bool(textLayoutDiagnostics.usesEquatableStaticTextReuse),
            "c105_measurement_separated_from_packet_reuse": .bool(textLayoutDiagnostics.usesEquatableStaticTextReuse),
            "is_c115_text_measurement_cache_active": .bool(textLayoutDiagnostics.usesRetainedDisplayLineCache),
            "c115_text_measurement_cache_hit_count": .int(max(0, textLayoutDiagnostics.displayLineCacheHitCount)),
            "c115_text_measurement_cache_miss_count": .int(max(0, textLayoutDiagnostics.displayLineCacheMissCount)),
            "is_c115_visible_text_layout_cache_active": .bool(textLayoutDiagnostics.usesRetainedDisplayLineCache),
            "c115_visible_text_layout_cache_lookup_count": .int(max(0, textLayoutDiagnostics.displayLineCacheLookupCount)),
            "c115_visible_text_layout_cache_hit_count": .int(max(0, textLayoutDiagnostics.displayLineCacheHitCount)),
            "c115_visible_text_layout_cache_miss_count": .int(max(0, textLayoutDiagnostics.displayLineCacheMissCount)),
            "c115_visible_text_layout_cache_hit_ratio": .double(
                round2(
                    Double(max(0, textLayoutDiagnostics.displayLineCacheHitCount)) /
                        Double(max(1, textLayoutDiagnostics.displayLineCacheLookupCount))
                )
            ),
            "is_c116_retained_static_text_layer_active": .bool(
                retainedStaticTextLayerDiagnostics.isActive
            ),
            "c116_retained_static_text_layer_primitive_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.primitiveCount)
            ),
            "c116_static_text_layer_display_line_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.displayLineCount)
            ),
            "c116_swiftui_static_text_body_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.swiftUIStaticTextBodyCount)
            ),
            "c116_static_text_layer_skipped_interactive_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.skippedInteractiveTextBodyCount)
            ),
            "c116_static_text_layer_reduced_swiftui_text_body_count": .int(
                max(
                    0,
                    textLayoutDiagnostics.staticTextBlockCount -
                        retainedStaticTextLayerDiagnostics.swiftUIStaticTextBodyCount
                )
            ),
            "c116_static_text_raster_layer_cache_lookup_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheLookupCount)
            ),
            "c116_static_text_raster_layer_cache_hit_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheHitCount)
            ),
            "c116_static_text_raster_layer_cache_miss_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheMissCount)
            ),
            "c116_static_text_raster_layer_rebuild_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheMissCount)
            ),
            "c116_static_text_raster_layer_fallback_render_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheFallbackRenderCount)
            ),
            "c116_static_text_raster_layer_eviction_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.rasterCacheEvictionCount)
            ),
            "c116_static_text_raster_layer_stability_key": .string(
                retainedStaticTextLayerDiagnostics.stabilityKey
            ),
            "is_c119_static_text_surface_cache_active": .bool(
                retainedStaticTextLayerDiagnostics.isCompositedSurfaceActive
            ),
            "c119_static_text_source_tile_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.compositedSurfaceSourceTileCount)
            ),
            "c119_static_text_composited_surface_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.compositedSurfaceCount)
            ),
            "c119_static_text_composited_draw_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.effectiveStaticTextDrawCount)
            ),
            "c119_static_text_tile_draw_reduction_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.tileDrawReductionCount)
            ),
            "c119_static_text_tile_draw_reduction_ratio": .double(
                round2(retainedStaticTextLayerDiagnostics.tileDrawReductionRatio)
            ),
            "c119_static_text_surface_cache_lookup_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheLookupCount)
            ),
            "c119_static_text_surface_cache_hit_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheHitCount)
            ),
            "c119_static_text_surface_cache_miss_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheMissCount)
            ),
            "c119_static_text_surface_cache_rebuild_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheRebuildCount)
            ),
            "c119_static_text_surface_cache_fallback_render_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheFallbackRenderCount)
            ),
            "c119_static_text_surface_cache_eviction_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.surfaceCacheEvictionCount)
            ),
            "c119_static_text_surface_cache_stability_key": .string(
                retainedStaticTextLayerDiagnostics.surfaceCacheStabilityKey
            ),
            "is_c125_viewport_static_text_source_pruning_active": .bool(
                viewportStaticTextSourcePruningDiagnostics.isActive
            ),
            "c125_static_text_baseline_source_block_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.baselineStaticTextBlockCount)
            ),
            "c125_static_text_prepared_source_block_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.preparedStaticTextBlockCount)
            ),
            "c125_static_text_source_block_skipped_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.skippedStaticTextBlockCount)
            ),
            "c125_static_text_source_block_skipped_ratio": .double(
                round2(viewportStaticTextSourcePruningDiagnostics.skippedStaticTextBlockRatio)
            ),
            "c125_static_text_critical_preserved_source_block_count": .int(
                max(0, viewportStaticTextSourcePruningDiagnostics.criticalPreservedStaticTextBlockCount)
            ),
            "c125_static_text_source_window_min_x": .double(
                round2(Double(viewportStaticTextSourcePruningDiagnostics.viewportMinX))
            ),
            "c125_static_text_source_window_max_x": .double(
                round2(Double(viewportStaticTextSourcePruningDiagnostics.viewportMaxX))
            ),
            "c125_viewport_static_text_source_pruning_owner_candidate": .string(
                viewportStaticTextSourcePruningDiagnostics.ownerCandidate
            ),
            "is_c124_viewport_static_text_surface_pruning_active": .bool(
                viewportStaticTextSurfacePruningDiagnostics.isActive
            ),
            "c124_static_text_resolved_surface_count": .int(
                max(0, viewportStaticTextSurfacePruningDiagnostics.resolvedSurfaceCount)
            ),
            "c124_static_text_drawn_surface_count": .int(
                max(0, viewportStaticTextSurfacePruningDiagnostics.drawnSurfaceCount)
            ),
            "c124_static_text_pruned_surface_count": .int(
                max(0, viewportStaticTextSurfacePruningDiagnostics.prunedSurfaceCount)
            ),
            "c124_static_text_surface_pruned_ratio": .double(
                round2(viewportStaticTextSurfacePruningDiagnostics.prunedSurfaceRatio)
            ),
            "c124_static_text_viewport_min_x": .double(
                round2(Double(viewportStaticTextSurfacePruningDiagnostics.viewportMinX))
            ),
            "c124_static_text_viewport_max_x": .double(
                round2(Double(viewportStaticTextSurfacePruningDiagnostics.viewportMaxX))
            ),
            "c124_viewport_static_text_surface_pruning_owner_candidate": .string(
                viewportStaticTextSurfacePruningDiagnostics.ownerCandidate
            ),
            "is_c120_viewport_overdraw_attribution_active": .bool(
                viewportOverdrawDiagnostics.isActive
            ),
            "c120_viewport_width": .double(
                round2(Double(max(0, viewportOverdrawDiagnostics.viewportWidth)))
            ),
            "c120_content_width": .double(
                round2(Double(max(0, viewportOverdrawDiagnostics.contentWidth)))
            ),
            "c120_visible_content_start_x": .double(
                round2(Double(viewportOverdrawDiagnostics.visibleContentStartX))
            ),
            "c120_visible_content_end_x": .double(
                round2(Double(viewportOverdrawDiagnostics.visibleContentEndX))
            ),
            "c120_visible_content_width": .double(
                round2(Double(viewportOverdrawDiagnostics.visibleContentWidth))
            ),
            "c120_content_to_viewport_width_ratio": .double(
                round2(viewportOverdrawDiagnostics.contentToViewportWidthRatio)
            ),
            "c120_full_width_timeline_layer_count": .int(
                max(0, viewportOverdrawDiagnostics.fullWidthTimelineLayerCount)
            ),
            "c120_full_width_layer_excess_width": .double(
                round2(Double(viewportOverdrawDiagnostics.fullWidthLayerExcessWidth))
            ),
            "c120_full_width_layer_draw_area_ratio": .double(
                round2(viewportOverdrawDiagnostics.fullWidthLayerDrawAreaRatio)
            ),
            "c120_viewport_overdraw_owner_candidate": .string(
                viewportOverdrawDiagnostics.ownerCandidate
            ),
            "is_c121_viewport_layer_clipping_active": .bool(
                viewportLayerClipDiagnostics.isActive
            ),
            "c121_viewport_layer_origin_x": .double(
                round2(Double(viewportLayerClipDiagnostics.layerOriginX))
            ),
            "c121_viewport_layer_width": .double(
                round2(Double(viewportLayerClipDiagnostics.layerWidth))
            ),
            "c121_clipped_timeline_layer_count": .int(
                max(0, viewportLayerClipDiagnostics.clippedTimelineLayerCount)
            ),
            "c121_full_width_timeline_layer_count_before": .int(
                max(0, viewportLayerClipDiagnostics.sourceFullWidthTimelineLayerCount)
            ),
            "c121_full_width_timeline_layer_count_after": .int(
                max(0, viewportLayerClipDiagnostics.fullWidthTimelineLayerCountAfter)
            ),
            "c121_layer_width_reduction_ratio": .double(
                round2(viewportLayerClipDiagnostics.layerWidthReductionRatio)
            ),
            "c121_viewport_layer_draw_area_ratio": .double(
                round2(viewportLayerClipDiagnostics.viewportLayerDrawAreaRatio)
            ),
            "c121_full_width_draw_area_reduction_ratio": .double(
                round2(viewportLayerClipDiagnostics.fullWidthDrawAreaReductionRatio)
            ),
            "c121_visible_content_coverage_ratio": .double(
                round2(viewportLayerClipDiagnostics.visibleContentCoverageRatio)
            ),
            "c121_hit_test_overlay_preserved": .bool(
                viewportLayerClipDiagnostics.hitTestOverlayPreserved
            ),
            "c121_viewport_layer_clipping_owner_candidate": .string(
                viewportLayerClipDiagnostics.ownerCandidate
            ),
            "is_c122_static_canvas_paint_cache_attribution_active": .bool(staticFillSurfaceDiagnostics.isActive),
            "c122_static_canvas_source_fill_primitive_count": .int(
                max(0, staticFillSurfaceDiagnostics.sourcePrimitiveCount)
            ),
            "c122_static_canvas_surface_count": .int(
                max(0, staticFillSurfaceDiagnostics.surfaceCount)
            ),
            "c122_static_canvas_painted_fill_primitive_count": .int(
                max(0, staticFillSurfaceDiagnostics.effectiveDrawCount)
            ),
            "c122_static_canvas_visible_fill_primitive_count": .int(
                max(0, staticFillSurfaceDiagnostics.sourcePrimitiveCount)
            ),
            "c122_static_canvas_fill_paint_reduction_count": .int(
                max(0, staticFillSurfaceDiagnostics.skippedPrimitiveDrawCount)
            ),
            "c122_static_canvas_fill_paint_reduction_ratio": .double(
                round2(staticFillSurfaceDiagnostics.drawReductionRatio)
            ),
            "c122_static_canvas_cache_lookup_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheLookupCount)
            ),
            "c122_static_canvas_cache_hit_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheHitCount)
            ),
            "c122_static_canvas_cache_miss_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheMissCount)
            ),
            "c122_static_canvas_cache_rebuild_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheRebuildCount)
            ),
            "c122_static_canvas_cache_fallback_render_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheFallbackRenderCount)
            ),
            "c122_static_canvas_cache_eviction_count": .int(
                max(0, staticFillSurfaceDiagnostics.cacheEvictionCount)
            ),
            "c122_static_canvas_cache_stability_key": .string(
                staticFillSurfaceDiagnostics.stabilityKey
            ),
            "c122_static_canvas_paint_cache_owner_candidate": .string(
                staticFillSurfaceDiagnostics.ownerCandidate
            ),
            "is_c123_viewport_static_canvas_surface_pruning_active": .bool(
                viewportStaticFillSurfacePruningDiagnostics.isActive
            ),
            "c123_static_canvas_resolved_surface_count": .int(
                max(0, viewportStaticFillSurfacePruningDiagnostics.resolvedSurfaceCount)
            ),
            "c123_static_canvas_drawn_surface_count": .int(
                max(0, viewportStaticFillSurfacePruningDiagnostics.drawnSurfaceCount)
            ),
            "c123_static_canvas_pruned_surface_count": .int(
                max(0, viewportStaticFillSurfacePruningDiagnostics.prunedSurfaceCount)
            ),
            "c123_static_canvas_surface_pruned_ratio": .double(
                round2(viewportStaticFillSurfacePruningDiagnostics.prunedSurfaceRatio)
            ),
            "c123_static_canvas_viewport_min_x": .double(
                round2(Double(viewportStaticFillSurfacePruningDiagnostics.viewportMinX))
            ),
            "c123_static_canvas_viewport_max_x": .double(
                round2(Double(viewportStaticFillSurfacePruningDiagnostics.viewportMaxX))
            ),
            "c123_viewport_static_canvas_surface_pruning_owner_candidate": .string(
                viewportStaticFillSurfacePruningDiagnostics.ownerCandidate
            ),
            "is_c117_compositor_attribution_active": .bool(isPlaying),
            "c117_static_canvas_draw_count": .int(
                max(0, c122EffectiveStaticCanvasDrawCount)
            ),
            "c117_static_text_tile_draw_count": .int(
                max(0, retainedStaticTextLayerDiagnostics.effectiveStaticTextDrawCount)
            ),
            "c117_dynamic_overlay_draw_count": .int(
                max(0, dynamicOverlayDiagnostics.totalDynamicOverlayCount)
            ),
            "c117_localized_playback_overlay_draw_count": .int(
                max(0, primitivePressureDiagnostics.localizedPlaybackPrimitiveCount)
            ),
            "c117_compositor_stability_key": .string(
                [
                    "\(max(0, primitivePressureDiagnostics.staticRenderPrimitiveCount))",
                    "\(max(0, c122EffectiveStaticCanvasDrawCount))",
                    "\(max(0, retainedStaticTextLayerDiagnostics.effectiveStaticTextDrawCount))",
                    "\(max(0, dynamicOverlayDiagnostics.totalDynamicOverlayCount))",
                    "\(max(0, primitivePressureDiagnostics.localizedPlaybackPrimitiveCount))",
                    retainedStaticTextLayerDiagnostics.stabilityKey,
                    staticFillSurfaceDiagnostics.stabilityKey,
                    viewportStaticTextSurfacePruningDiagnostics.ownerCandidate,
                    viewportStaticFillSurfacePruningDiagnostics.ownerCandidate
                ].joined(separator: ":")
            ),
            "c117_compositor_owner_candidate": .string(c117CompositorOwnerCandidate),
            "c106_dynamic_overlay_layer_owner": .string("subtitle_frame_track_dynamic_overlay"),
            "c106_dynamic_overlay_count": .int(dynamicOverlayDiagnostics.totalDynamicOverlayCount),
            "c106_dynamic_fill_overlay_count": .int(max(0, dynamicOverlayDiagnostics.dynamicFillOverlayCount)),
            "c106_subtitle_tail_overlay_count": .int(max(0, dynamicOverlayDiagnostics.subtitleTailOverlayCount)),
            "c106_playhead_overlay_count": .int(max(0, dynamicOverlayDiagnostics.playheadOverlayCount)),
            "c106_frame_time_widget_overlay_count": .int(max(0, dynamicOverlayDiagnostics.frameTimeWidgetOverlayCount)),
            "c106_subtitle_preview_widget_overlay_count": .int(max(0, dynamicOverlayDiagnostics.subtitlePreviewWidgetOverlayCount)),
            "c106_dynamic_overlay_separated_from_static_signature": .bool(true),
            "c106_static_packet_ignores_dynamic_overlay_position": .bool(true),
            "c106_overlay_packet_stability_key": .string(dynamicOverlayStabilityKey),
            "is_c113_visible_density_primitive_pressure_evidence_active": .bool(isPlaying),
            "c113_visible_density_count": .int(max(0, primitivePressureDiagnostics.visibleDensityCount)),
            "c113_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c113_static_render_primitive_count": .int(max(0, primitivePressureDiagnostics.staticRenderPrimitiveCount)),
            "c113_interactive_segment_primitive_count": .int(max(0, primitivePressureDiagnostics.interactiveSegmentPrimitiveCount)),
            "c113_chrome_overlay_primitive_count": .int(max(0, primitivePressureDiagnostics.chromeOverlayPrimitiveCount)),
            "c113_localized_playback_primitive_count": .int(max(0, primitivePressureDiagnostics.localizedPlaybackPrimitiveCount)),
            "c113_dynamic_overlay_primitive_count": .int(max(0, primitivePressureDiagnostics.dynamicOverlayPrimitiveCount)),
            "c113_playhead_tail_primitive_count": .int(max(0, primitivePressureDiagnostics.playheadTailPrimitiveCount)),
            "c113_retained_static_geometry_primitive_count": .int(max(0, primitivePressureDiagnostics.retainedStaticGeometryPrimitiveCount)),
            "c113_retained_static_geometry_frame_span": .int(max(0, primitivePressureDiagnostics.retainedStaticGeometryFrameSpan)),
            "c113_visible_primitive_density_count": .int(max(0, primitivePressureDiagnostics.totalPrimitiveCount)),
            "c113_total_timeline_primitive_count": .int(max(0, primitivePressureDiagnostics.totalPrimitiveCount)),
            "c113_static_like_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c113_dynamic_primitive_count": .int(max(0, primitivePressureDiagnostics.dynamicPrimitiveCount)),
            "c113_primitive_pressure_score": .double(primitivePressureDiagnostics.primitivePressureScore),
            "c113_primitive_pressure_violation_count": .int(
                max(0, primitivePressureDiagnostics.primitivePressureViolationCount)
            ),
            "is_c113_primitive_pressure_violation_detected": .bool(
                primitivePressureDiagnostics.primitivePressureViolationCount > 0
            ),
            "c113_static_geometry_retained_during_playback": .bool(
                primitivePressureDiagnostics.staticGeometryRetainedDuringPlayback
            ),
            "c113_dynamic_overlay_separated_from_static_geometry": .bool(
                primitivePressureDiagnostics.dynamicOverlaySeparatedFromStaticGeometry
            ),
            "c113_visible_density_primitive_pressure_owner_candidate": .string(
                primitivePressureDiagnostics.ownerCandidate
            ),
            "c113_primitive_pressure_owner_candidate": .string(primitivePressureDiagnostics.ownerCandidate),
            "is_c114_dense_subtitle_track_primitive_reducer_active": .bool(
                densePrimitiveReducerDiagnostics.isActive
            ),
            "is_c114_dense_track_primitive_reducer_active": .bool(
                densePrimitiveReducerDiagnostics.isActive
            ),
            "c114_visible_block_count": .int(max(0, densePrimitiveReducerDiagnostics.visibleBlockCount)),
            "c114_baseline_static_primitive_count": .int(
                max(0, densePrimitiveReducerDiagnostics.baselineStaticPrimitiveCount)
            ),
            "c114_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c114_reduced_static_primitive_count": .int(max(0, primitivePressureDiagnostics.staticLikePrimitiveCount)),
            "c114_interactive_segment_primitive_count": .int(
                max(0, primitivePressureDiagnostics.interactiveSegmentPrimitiveCount)
            ),
            "c114_chrome_overlay_primitive_count": .int(
                max(0, primitivePressureDiagnostics.chromeOverlayPrimitiveCount)
            ),
            "c114_interactive_primitive_reduction_count": .int(c114InteractiveReductionCount),
            "c114_interactive_segment_primitive_skipped_count": .int(
                c114InteractiveReductionCount
            ),
            "c114_chrome_primitive_reduction_count": .int(c114ChromeReductionCount),
            "c114_chrome_overlay_primitive_skipped_count": .int(
                c114ChromeReductionCount
            ),
            "c114_static_primitive_pressure_reduction_count": .int(c114StaticReductionCount),
            "c114_static_primitive_reduction_count": .int(
                c114StaticReductionCount
            ),
            "c114_reduced_static_primitive_pressure_score": .double(
                c114ReducedStaticPrimitivePressureScore
            ),
            "c114_static_primitive_reduction_ratio": .double(c114ReductionRatio),
            "c114_hit_test_only_primitive_count": .int(c114HitTestOnlyPrimitiveCount),
            "c114_input_hit_test_primitive_count": .int(c114InputHitTestPrimitiveCount),
            "c114_input_hit_test_coverage_count": .int(c114InputHitTestCoverageCount),
            "c114_input_hit_test_preservation_violation_count": .int(
                c114InputHitTestPreservationViolationCount
            ),
            "c114_interaction_critical_segment_count": .int(
                max(0, densePrimitiveReducerDiagnostics.interactionCriticalSegmentCount)
            ),
            "is_c137_track_hit_test_overlay_active": .bool(
                densePrimitiveReducerDiagnostics.trackHitTestOverlayPrimitiveCount > 0
            ),
            "c137_track_hit_test_overlay_primitive_count": .int(
                max(0, densePrimitiveReducerDiagnostics.trackHitTestOverlayPrimitiveCount)
            ),
            "c137_track_hit_test_overlay_target_count": .int(
                max(
                    0,
                    densePrimitiveReducerDiagnostics.skippedInteractiveSegmentPrimitiveCount(
                        actual: primitivePressureDiagnostics.interactiveSegmentPrimitiveCount
                    )
                )
            ),
            "c137_input_hit_test_primitive_reduction_count": .int(
                max(0, c114InputHitTestCoverageCount - c114InputHitTestPrimitiveCount)
            ),
            "c137_track_hit_test_overlay_owner_candidate": .string(
                densePrimitiveReducerDiagnostics.trackHitTestOverlayPrimitiveCount > 0
                    ? "track_level_hit_test_overlay"
                    : "per_segment_hit_test_overlay"
            ),
            "c114_dense_subtitle_track_primitive_reducer_violation_count": .int(c114ViolationCount),
            "c114_dense_track_primitive_reducer_violation_count": .int(c114ViolationCount),
            "c114_dense_subtitle_track_primitive_reducer_owner_candidate": .string(c114OwnerCandidate),
            "c114_dense_track_primitive_reducer_owner_candidate": .string(
                c114OwnerCandidate
            ),
            "status": .string("ok")
        ]
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}

enum SegmentTimelineChromeStyleResolver {
    static func resolve(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> SegmentTimelineChromeStyle {
        let _ = longPressSelectedSegmentIDs
        let segmentID = segment.id
        let isGap = segment.isGap
        let isOverlap = overlappingSubtitleIDs.contains(segmentID)
        let isBoundaryAdjusted = boundaryDragAdjustedSegmentIDs.contains(segmentID)
        let isMergePreview = mergePreviewCandidateSegmentIDs.contains(segmentID)
        let active = isActive(
            segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID
        )
        let overlapStrokeOpacity: CGFloat = segmentID == selectedSubtitleID ? 1.0 : 0.5

        let fill: Color = {
            if isGap {
                return active ? palette.selectedGapFill : palette.panelBackgroundAlt.opacity(0.56)
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.50)
            }
            return active
                ? palette.selectedSubtitleSegmentFill
                : palette.inactiveSegmentFill
        }()

        let stroke: Color = {
            if isOverlap {
                return Color.red.opacity(overlapStrokeOpacity)
            }
            if isBoundaryAdjusted {
                return (
                    palette.isWhiteModeEnabled
                        ? palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            }
            if isGap {
                return active ? palette.selectedGapStroke : palette.gapStroke
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.86)
            }
            return active
                ? palette.accentPrimaryStroke
                : palette.inactiveSegmentStroke
        }()

        let lineWidth: CGFloat = {
            if isOverlap || isBoundaryAdjusted {
                return 2.3
            }
            if isMergePreview {
                return 2
            }
            return active ? 2 : 1
        }()

        return SegmentTimelineChromeStyle(
            fill: fill,
            stroke: stroke,
            lineWidth: lineWidth,
            usesDashedStroke: isBoundaryAdjusted
        )
    }

    private static func isActive(
        _ segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?
    ) -> Bool {
        segment.id == activeSubtitleID ||
            segment.id == selectedSubtitleID ||
            segment.id == editingSubtitleID
    }
}

struct SegmentTimelineChromeOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )

        Group {
            if style.usesDashedStroke {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        style.stroke,
                        style: StrokeStyle(lineWidth: style.lineWidth, dash: [4, 3], dashPhase: 0)
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(style.stroke, lineWidth: style.lineWidth)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleSegmentTrackViewportStaticCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let surfaces: [SegmentTimelineStaticFillSurface]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let usesWhiteMode: Bool
    let showsBoundaryArrows: Bool
    let layerWidth: CGFloat
    let layerHeight: CGFloat
    let layerOriginX: CGFloat

    var body: some View {
        SubtitleSegmentTrackCanvasLayer(
            renderBlocks: renderBlocks,
            surfaces: surfaces,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode,
            showsBoundaryArrows: showsBoundaryArrows
        )
        .equatable()
        .frame(width: layerWidth, height: layerHeight)
        .clipped()
        .offset(x: layerOriginX)
    }
}

struct SubtitleSegmentTrackCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let surfaces: [SegmentTimelineStaticFillSurface]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    let usesWhiteMode: Bool
    let showsBoundaryArrows: Bool
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var staticRenderSignature: SegmentTimelineStaticRenderSignature {
        SegmentTimelineStaticRenderSignature.make(
            renderBlocks: renderBlocks,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            usesWhiteMode: usesWhiteMode
        )
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            if surfaces.isEmpty {
                for block in orderedBlocks {
                    draw(block: block, in: size, context: &context)
                }
            } else {
                for surface in surfaces {
                    draw(surface: surface, in: size, context: &context)
                }
            }
        }
        .subtitleTrackDrawingGroupIfNeeded()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var orderedBlocks: [SegmentTimelineRenderBlock] {
        guard !mergePreviewCandidateSegmentIDs.isEmpty else { return renderBlocks }
        var regularBlocks: [SegmentTimelineRenderBlock] = []
        var mergePreviewBlocks: [SegmentTimelineRenderBlock] = []
        regularBlocks.reserveCapacity(renderBlocks.count)
        mergePreviewBlocks.reserveCapacity(min(renderBlocks.count, mergePreviewCandidateSegmentIDs.count))

        for renderBlock in renderBlocks {
            if mergePreviewCandidateSegmentIDs.contains(renderBlock.segment.id) {
                mergePreviewBlocks.append(renderBlock)
            } else {
                regularBlocks.append(renderBlock)
            }
        }
        return regularBlocks + mergePreviewBlocks
    }

    private func draw(
        block: SegmentTimelineRenderBlock,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let fillRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            block.rect,
            displayScale: displayScale
        )
        guard fillRect.minX <= size.width, fillRect.maxX >= 0 else { return }
        let path = Path(fillRect)
        let style = visualStyle(for: block.segment)
        let fill: Color
        if SegmentTimelineLowZoomVisibilityPolicy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: showsBoundaryArrows,
            isGap: block.segment.isGap,
            isMergePreview: mergePreviewCandidateSegmentIDs.contains(block.segment.id)
        ) {
            fill = editorInterfaceSettings.palette.lowZoomAggregatedSubtitleFill
        } else {
            fill = style.fill
        }
        context.fill(path, with: .color(fill))
    }

    private func draw(
        surface: SegmentTimelineStaticFillSurface,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let rect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            surface.rect,
            displayScale: displayScale
        )
        guard rect.minX <= size.width, rect.maxX >= 0 else { return }
        let image = Image(decorative: surface.cgImage, scale: surface.scale, orientation: .up)
        context.draw(image, in: rect)
    }

    private func visualStyle(for segment: SubtitleSegment) -> BlockVisualStyle {
        let chromeStyle = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )
        return BlockVisualStyle(fill: chromeStyle.fill)
    }

    struct BlockVisualStyle {
        let fill: Color
    }
}

struct SubtitleTimelineStaticTextRasterResolution: Equatable {
    let tiles: [SegmentTimelineStaticTextRasterTile]
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let fallbackRenderCount: Int
    let evictionCount: Int
    let stabilityKey: String
}

struct SegmentTimelineStaticTextCompositedSurface: Identifiable, Equatable {
    let id: String
    let rect: CGRect
    let cgImage: CGImage
    let scale: CGFloat
    let cacheKey: String

    static func == (
        lhs: SegmentTimelineStaticTextCompositedSurface,
        rhs: SegmentTimelineStaticTextCompositedSurface
    ) -> Bool {
        lhs.id == rhs.id &&
            lhs.rect == rhs.rect &&
            lhs.scale == rhs.scale &&
            lhs.cacheKey == rhs.cacheKey
    }
}

struct SubtitleTimelineStaticTextSurfaceResolution: Equatable {
    let surfaces: [SegmentTimelineStaticTextCompositedSurface]
    let sourceTileCount: Int
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let rebuildCount: Int
    let fallbackRenderCount: Int
    let evictionCount: Int
    let stabilityKey: String
}

struct SubtitleTimelineStaticFillSurfaceResolution: Equatable {
    let surfaces: [SegmentTimelineStaticFillSurface]
    let sourcePrimitiveCount: Int
    let lookupCount: Int
    let hitCount: Int
    let missCount: Int
    let rebuildCount: Int
    let fallbackRenderCount: Int
    let evictionCount: Int
    let stabilityKey: String
}

@MainActor
final class SubtitleTimelineStaticTextRasterCache: ObservableObject {
    private struct CacheKey: Hashable {
        let segmentID: UUID
        let displayLines: [String]
        let pixelWidth: Int
        let pixelHeight: Int
        let edgeInsetPixels: Int
        let fontSizeMillis: Int
        let displayScaleMillis: Int
        let textColorSignature: String
        let hasUnsavedTextChange: Bool
        let hasRecognizedVoiceInputText: Bool

        var diagnosticsID: String {
            [
                segmentID.uuidString,
                "\(pixelWidth)x\(pixelHeight)",
                "\(edgeInsetPixels)",
                "\(fontSizeMillis)",
                "\(displayScaleMillis)",
                textColorSignature,
                hasUnsavedTextChange ? "unsaved" : "clean",
                hasRecognizedVoiceInputText ? "voice" : "manual",
                displayLines.joined(separator: "\\n")
            ].joined(separator: ":")
        }
    }

    private struct CachedTile {
        let cgImage: CGImage
        let cacheKey: String
    }

    private var cache: [CacheKey: CachedTile] = [:]

    func resolveTiles(
        primitives: [SegmentTimelineStaticTextPrimitive],
        fontSize: CGFloat,
        displayScale: CGFloat,
        primaryTextColor: Color,
        warningTextColor: Color,
        recognizedVoiceTextColor: Color
    ) -> SubtitleTimelineStaticTextRasterResolution {
        let scale = max(1, displayScale)
        var activeKeys = Set<CacheKey>()
        activeKeys.reserveCapacity(primitives.count)
        var tiles: [SegmentTimelineStaticTextRasterTile] = []
        tiles.reserveCapacity(primitives.count)
        var lookupCount = 0
        var hitCount = 0
        var missCount = 0
        var fallbackRenderCount = 0

        for primitive in primitives {
            let textColor = resolvedTextUIColor(
                primitive: primitive,
                primaryTextColor: primaryTextColor,
                warningTextColor: warningTextColor,
                recognizedVoiceTextColor: recognizedVoiceTextColor
            )
            let key = cacheKey(
                for: primitive,
                fontSize: fontSize,
                displayScale: scale,
                textColor: textColor
            )
            activeKeys.insert(key)
            lookupCount += 1
            let cachedTile: CachedTile
            if let cached = cache[key] {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextRaster.rawValue,
                    hit: true
                )
                hitCount += 1
                cachedTile = cached
            } else if let rendered = renderTile(
                primitive: primitive,
                fontSize: fontSize,
                displayScale: scale,
                textColor: textColor
            ) {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextRaster.rawValue,
                    hit: false
                )
                missCount += 1
                cachedTile = CachedTile(cgImage: rendered, cacheKey: key.diagnosticsID)
                cache[key] = cachedTile
            } else {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextRaster.rawValue,
                    hit: false
                )
                missCount += 1
                fallbackRenderCount += 1
                continue
            }

            tiles.append(SegmentTimelineStaticTextRasterTile(
                id: primitive.id,
                rect: primitive.rect,
                cgImage: cachedTile.cgImage,
                scale: scale,
                cacheKey: cachedTile.cacheKey
            ))
        }

        let evictionCount = retainOnly(activeKeys)
        return SubtitleTimelineStaticTextRasterResolution(
            tiles: tiles,
            lookupCount: lookupCount,
            hitCount: hitCount,
            missCount: missCount,
            fallbackRenderCount: fallbackRenderCount,
            evictionCount: evictionCount,
            stabilityKey: stabilityKey(for: activeKeys)
        )
    }

    private func resolvedTextUIColor(
        primitive: SegmentTimelineStaticTextPrimitive,
        primaryTextColor: Color,
        warningTextColor: Color,
        recognizedVoiceTextColor: Color
    ) -> UIColor {
        let color = primitive.hasUnsavedTextChange
            ? (primitive.hasRecognizedVoiceInputText ? recognizedVoiceTextColor : warningTextColor)
            : primaryTextColor
        return UIColor(color).resolvedColor(with: UITraitCollection.current)
    }

    private func cacheKey(
        for primitive: SegmentTimelineStaticTextPrimitive,
        fontSize: CGFloat,
        displayScale: CGFloat,
        textColor: UIColor
    ) -> CacheKey {
        CacheKey(
            segmentID: primitive.id,
            displayLines: primitive.displayLines,
            pixelWidth: max(1, Int((primitive.rect.width * displayScale).rounded(.up))),
            pixelHeight: max(1, Int((primitive.rect.height * displayScale).rounded(.up))),
            edgeInsetPixels: max(0, Int((primitive.edgeInset * displayScale).rounded(.up))),
            fontSizeMillis: max(1, Int((fontSize * 1_000).rounded())),
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            textColorSignature: textColor.rgbaDiagnosticsSignature,
            hasUnsavedTextChange: primitive.hasUnsavedTextChange,
            hasRecognizedVoiceInputText: primitive.hasRecognizedVoiceInputText
        )
    }

    private func renderTile(
        primitive: SegmentTimelineStaticTextPrimitive,
        fontSize: CGFloat,
        displayScale: CGFloat,
        textColor: UIColor
    ) -> CGImage? {
        let size = CGSize(
            width: max(1, primitive.rect.width),
            height: max(1, primitive.rect.height)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, displayScale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.alignment = .left
            paragraphStyle.lineBreakMode = .byClipping
            let font = UIFont.systemFont(ofSize: fontSize, weight: .medium)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textColor,
                .paragraphStyle: paragraphStyle
            ]
            let topInset: CGFloat = 6
            let lineAdvance = fontSize + 3
            let maxTextWidth = max(1, size.width - primitive.edgeInset * 2)
            let maxY = size.height - topInset
            for (index, line) in primitive.displayLines.enumerated() {
                let y = topInset + CGFloat(index) * lineAdvance
                guard y <= maxY else { break }
                let rect = CGRect(
                    x: primitive.edgeInset,
                    y: y,
                    width: maxTextWidth,
                    height: lineAdvance
                )
                (line.isEmpty ? " " : line).draw(
                    with: rect,
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                    attributes: attributes,
                    context: nil
                )
            }
        }
        return image.cgImage
    }

    private func retainOnly(_ activeKeys: Set<CacheKey>) -> Int {
        let previousCount = cache.count
        cache = cache.filter { activeKeys.contains($0.key) }
        return max(0, previousCount - cache.count)
    }

    private func stabilityKey(for keys: Set<CacheKey>) -> String {
        guard !keys.isEmpty else { return "idle" }
        let orderedIDs = keys
            .map(\.diagnosticsID)
            .sorted()
        let first = orderedIDs.first?.prefix(16) ?? "none"
        let last = orderedIDs.last?.prefix(16) ?? "none"
        return "\(orderedIDs.count):\(first):\(last)"
    }
}

@MainActor
final class SubtitleTimelineStaticTextSurfaceCache: ObservableObject {
    private static let maxSurfacePhysicalPixelWidth = 12_288

    private struct CacheKey: Hashable {
        let pageIndex: Int
        let pixelMinX: Int
        let pixelMinY: Int
        let pixelWidth: Int
        let pixelHeight: Int
        let displayScaleMillis: Int
        let tileKeys: [String]

        var diagnosticsID: String {
            let first = tileKeys.first?.prefix(16) ?? "none"
            let last = tileKeys.last?.prefix(16) ?? "none"
            return [
                "\(pageIndex)",
                "\(pixelMinX),\(pixelMinY)",
                "\(pixelWidth)x\(pixelHeight)",
                "\(displayScaleMillis)",
                "\(tileKeys.count)",
                String(first),
                String(last)
            ].joined(separator: ":")
        }
    }

    private struct CachedSurface {
        let surface: SegmentTimelineStaticTextCompositedSurface
    }

    private var cache: [CacheKey: CachedSurface] = [:]

    func resolveSurfaces(
        tiles: [SegmentTimelineStaticTextRasterTile],
        displayScale: CGFloat
    ) -> SubtitleTimelineStaticTextSurfaceResolution {
        guard !tiles.isEmpty else {
            cache.removeAll(keepingCapacity: true)
            return SubtitleTimelineStaticTextSurfaceResolution(
                surfaces: [],
                sourceTileCount: 0,
                lookupCount: 0,
                hitCount: 0,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: "idle"
            )
        }

        let scale = max(1, displayScale)
        let pageWidth = max(
            1,
            CGFloat(Self.maxSurfacePhysicalPixelWidth) / scale
        )
        let pages = Dictionary(grouping: tiles) { tile in
            Int(floor(max(0, tile.rect.midX) / pageWidth))
        }
        var activeKeys = Set<CacheKey>()
        activeKeys.reserveCapacity(pages.count)
        var surfaces: [SegmentTimelineStaticTextCompositedSurface] = []
        surfaces.reserveCapacity(pages.count)
        var lookupCount = 0
        var hitCount = 0
        var missCount = 0
        var rebuildCount = 0
        var fallbackRenderCount = 0

        for pageIndex in pages.keys.sorted() {
            let pageTiles = (pages[pageIndex] ?? []).sorted { lhs, rhs in
                if lhs.rect.minX == rhs.rect.minX {
                    return lhs.rect.minY < rhs.rect.minY
                }
                return lhs.rect.minX < rhs.rect.minX
            }
            guard let bounds = Self.unionRect(for: pageTiles) else { continue }
            let key = cacheKey(
                pageIndex: pageIndex,
                bounds: bounds,
                tiles: pageTiles,
                displayScale: scale
            )
            activeKeys.insert(key)
            lookupCount += 1

            if let cached = cache[key] {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextSurface.rawValue,
                    hit: true
                )
                hitCount += 1
                surfaces.append(cached.surface)
                continue
            }
            guard let surface = renderSurface(
                pageIndex: pageIndex,
                bounds: bounds,
                tiles: pageTiles,
                displayScale: scale,
                cacheKey: key.diagnosticsID
            ) else {
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticTextSurface.rawValue,
                    hit: false
                )
                missCount += 1
                fallbackRenderCount += 1
                continue
            }
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.staticTextSurface.rawValue,
                hit: false
            )
            missCount += 1
            rebuildCount += 1
            cache[key] = CachedSurface(surface: surface)
            surfaces.append(surface)
        }

        let evictionCount = retainOnly(activeKeys)
        let fallbackCount = fallbackRenderCount > 0 ? lookupCount : 0
        return SubtitleTimelineStaticTextSurfaceResolution(
            surfaces: fallbackRenderCount > 0 ? [] : surfaces,
            sourceTileCount: tiles.count,
            lookupCount: lookupCount,
            hitCount: hitCount,
            missCount: missCount,
            rebuildCount: rebuildCount,
            fallbackRenderCount: fallbackCount,
            evictionCount: evictionCount,
            stabilityKey: stabilityKey(for: activeKeys)
        )
    }

    private static func unionRect(
        for tiles: [SegmentTimelineStaticTextRasterTile]
    ) -> CGRect? {
        tiles.reduce(CGRect?.none) { partial, tile in
            let rect = tile.rect
            guard rect.width > 1, rect.height > 1 else { return partial }
            return partial?.union(rect) ?? rect
        }
    }

    private func cacheKey(
        pageIndex: Int,
        bounds: CGRect,
        tiles: [SegmentTimelineStaticTextRasterTile],
        displayScale: CGFloat
    ) -> CacheKey {
        CacheKey(
            pageIndex: pageIndex,
            pixelMinX: Int((bounds.minX * displayScale).rounded(.down)),
            pixelMinY: Int((bounds.minY * displayScale).rounded(.down)),
            pixelWidth: max(1, Int((bounds.width * displayScale).rounded(.up))),
            pixelHeight: max(1, Int((bounds.height * displayScale).rounded(.up))),
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            tileKeys: tiles.map { tile in
                [
                    tile.id.uuidString,
                    Self.roundedRectKey(tile.rect),
                    tile.cacheKey
                ].joined(separator: ":")
            }
        )
    }

    private func renderSurface(
        pageIndex: Int,
        bounds: CGRect,
        tiles: [SegmentTimelineStaticTextRasterTile],
        displayScale: CGFloat,
        cacheKey: String
    ) -> SegmentTimelineStaticTextCompositedSurface? {
        let size = CGSize(
            width: max(1, bounds.width),
            height: max(1, bounds.height)
        )
        guard size.width * displayScale <= CGFloat(Self.maxSurfacePhysicalPixelWidth),
              size.height * displayScale <= 4_096 else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, displayScale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            for tile in tiles {
                let drawRect = tile.rect.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                UIImage(cgImage: tile.cgImage, scale: tile.scale, orientation: .up)
                    .draw(in: drawRect)
            }
        }
        guard let cgImage = image.cgImage else { return nil }
        return SegmentTimelineStaticTextCompositedSurface(
            id: "\(pageIndex):\(cacheKey)",
            rect: bounds,
            cgImage: cgImage,
            scale: displayScale,
            cacheKey: cacheKey
        )
    }

    private func retainOnly(_ activeKeys: Set<CacheKey>) -> Int {
        let previousCount = cache.count
        cache = cache.filter { activeKeys.contains($0.key) }
        return max(0, previousCount - cache.count)
    }

    private func stabilityKey(for keys: Set<CacheKey>) -> String {
        guard !keys.isEmpty else { return "idle" }
        let orderedIDs = keys
            .map(\.diagnosticsID)
            .sorted()
        let first = orderedIDs.first?.prefix(16) ?? "none"
        let last = orderedIDs.last?.prefix(16) ?? "none"
        return "\(orderedIDs.count):\(first):\(last)"
    }

    private static func roundedRectKey(_ rect: CGRect) -> String {
        [
            rect.minX,
            rect.minY,
            rect.width,
            rect.height
        ]
        .map { String(Int(($0 * 100).rounded())) }
        .joined(separator: ",")
    }
}

enum SubtitleSegmentTrackStaticFillPrimitiveFactory {
    static func primitives(
        renderBlocks: [SegmentTimelineRenderBlock],
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        usesWhiteMode: Bool,
        palette: EditorChromePalette
    ) -> [SegmentTimelineStaticFillPrimitive] {
        let _ = overlappingSubtitleIDs
        let _ = boundaryDragAdjustedSegmentIDs
        let _ = longPressSelectedSegmentIDs
        let traitCollection = UITraitCollection.current
        let gapFillColor = UIColor(palette.panelBackgroundAlt.opacity(0.56))
            .resolvedColor(with: traitCollection)
        let mergePreviewFillColor = UIColor(palette.accentPrimary.opacity(0.50))
            .resolvedColor(with: traitCollection)
        let inactiveFillColor = UIColor(palette.inactiveSegmentFill)
            .resolvedColor(with: traitCollection)
        let signatureModeSuffix = usesWhiteMode ? ":white" : ":normal"
        let gapFillSignature = gapFillColor.rgbaDiagnosticsSignature + signatureModeSuffix
        let mergePreviewFillSignature = mergePreviewFillColor.rgbaDiagnosticsSignature + signatureModeSuffix
        let inactiveFillSignature = inactiveFillColor.rgbaDiagnosticsSignature + signatureModeSuffix

        var primitives: [SegmentTimelineStaticFillPrimitive] = []
        primitives.reserveCapacity(renderBlocks.count)
        for block in renderBlocks {
            let fillColor: UIColor
            let fillColorSignature: String
            if block.segment.isGap {
                fillColor = gapFillColor
                fillColorSignature = gapFillSignature
            } else if mergePreviewCandidateSegmentIDs.contains(block.id) {
                fillColor = mergePreviewFillColor
                fillColorSignature = mergePreviewFillSignature
            } else {
                fillColor = inactiveFillColor
                fillColorSignature = inactiveFillSignature
            }
            primitives.append(SegmentTimelineStaticFillPrimitive(
                id: block.id,
                rect: block.rect,
                fillColor: fillColor,
                fillColorSignature: fillColorSignature
            ))
        }
        return primitives
    }
}

@MainActor
final class SubtitleTimelineStaticFillSurfaceCache: ObservableObject {
    private static let maxSurfacePhysicalPixelWidth = 12_288

    private struct CacheKey: Hashable {
        let pageIndex: Int
        let pixelMinX: Int
        let pixelMinY: Int
        let pixelWidth: Int
        let pixelHeight: Int
        let displayScaleMillis: Int
        let primitiveKeys: [String]

        var diagnosticsID: String {
            let first = primitiveKeys.first?.prefix(16) ?? "none"
            let last = primitiveKeys.last?.prefix(16) ?? "none"
            return [
                "\(pageIndex)",
                "\(pixelMinX),\(pixelMinY)",
                "\(pixelWidth)x\(pixelHeight)",
                "\(displayScaleMillis)",
                "\(primitiveKeys.count)",
                String(first),
                String(last)
            ].joined(separator: ":")
        }
    }

    private struct CachedSurface {
        let surface: SegmentTimelineStaticFillSurface
    }

    private struct ResolutionSignature: Equatable {
        let displayScaleMillis: Int
        let primitiveCount: Int
        let primitiveHash: UInt64
    }

    /// #6 levers A/D movement retention input: the current static render
    /// signature/content width plus whether a continuous zoom gesture is
    /// in flight. Dark-flagged at the call site.
    struct MovementRetentionInput {
        let signature: SegmentTimelineStaticRenderSignature
        let contentWidth: CGFloat
        let isMovementInFlight: Bool
    }

    private var cache: [CacheKey: CachedSurface] = [:]
    private var lastResolutionSignature: ResolutionSignature?
    private var lastResolution: SubtitleTimelineStaticFillSurfaceResolution?
    private var lastGeneration: UInt64?
    private var movementRetentionBaseSignature: SegmentTimelineStaticRenderSignature?
    private var movementRetentionBaseContentWidth: CGFloat?
    private var movementRetentionBaseResolution: SubtitleTimelineStaticFillSurfaceResolution?
    private var movementRetentionBaseColorHash: UInt64?
    private(set) var movementTransformReuseCount = 0

    func resolveSurfaces(
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat,
        generation: UInt64? = nil,
        movementRetention: MovementRetentionInput? = nil
    ) -> SubtitleTimelineStaticFillSurfaceResolution {
        guard !primitives.isEmpty else {
            cache.removeAll(keepingCapacity: true)
            lastResolutionSignature = nil
            lastResolution = nil
            lastGeneration = generation
            movementRetentionBaseSignature = nil
            movementRetentionBaseContentWidth = nil
            movementRetentionBaseResolution = nil
            movementRetentionBaseColorHash = nil
            return SubtitleTimelineStaticFillSurfaceResolution(
                surfaces: [],
                sourcePrimitiveCount: 0,
                lookupCount: 0,
                hitCount: 0,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: "idle"
            )
        }

        if let generation,
           generation == lastGeneration,
           movementRetention?.isMovementInFlight != true,
           let lastResolution,
           !lastResolution.surfaces.isEmpty {
            NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                cache: PerfSignpost.Cache.staticFillSurface.rawValue,
                hit: true
            )
            let lookupCount = lastResolution.surfaces.count
            return SubtitleTimelineStaticFillSurfaceResolution(
                surfaces: lastResolution.surfaces,
                sourcePrimitiveCount: primitives.count,
                lookupCount: lookupCount,
                hitCount: lookupCount,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: lastResolution.stabilityKey
            )
        }

        // #6 levers A/D: while a zoom gesture is in flight and only the
        // rects moved (transform-only), reuse the base raster repositioned
        // by an exact x-scale about the content origin instead of
        // re-rasterizing every pinch step; settle (or structural change,
        // or crispness drift past the bound) falls through to a rebuild.
        // Color guard: geometryChangeClass only sees geometry, but the
        // base raster baked fill colors in. Any change to a primitive's
        // fillColorSignature (selection stroke fills, merge preview,
        // white-mode/palette swaps) must refuse transform reuse.
        if let movementRetention,
           movementRetention.isMovementInFlight,
           let baseSignature = movementRetentionBaseSignature,
           let baseContentWidth = movementRetentionBaseContentWidth,
           let baseResolution = movementRetentionBaseResolution,
           !baseResolution.surfaces.isEmpty,
           movementRetentionBaseColorHash == Self.colorHash(for: primitives) {
            let changeClass = SegmentTimelineStaticRenderCoalescingPolicy.geometryChangeClass(
                previous: baseSignature,
                current: movementRetention.signature
            )
            if case .reuse(let transform) = SegmentTimelineStaticSurfaceTransformPolicy.projection(
                geometryChangeClass: changeClass,
                baseContentWidth: baseContentWidth,
                currentContentWidth: movementRetention.contentWidth,
                maxScaleDriftForCrispReuse: SegmentTimelineStaticSurfaceTransformWiring.maxScaleDriftForCrispReuse
            ) {
                movementTransformReuseCount += 1
                NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
                    cache: PerfSignpost.Cache.staticFillSurface.rawValue,
                    hit: true
                )
                let transformedSurfaces = baseResolution.surfaces.map { surface in
                    SegmentTimelineStaticFillSurface(
                        id: surface.id,
                        rect: CGRect(
                            x: surface.rect.minX * transform.scaleX,
                            y: surface.rect.minY,
                            width: surface.rect.width * transform.scaleX,
                            height: surface.rect.height
                        ),
                        cgImage: surface.cgImage,
                        scale: surface.scale,
                        cacheKey: surface.cacheKey
                    )
                }
                return SubtitleTimelineStaticFillSurfaceResolution(
                    surfaces: transformedSurfaces,
                    sourcePrimitiveCount: primitives.count,
                    lookupCount: transformedSurfaces.count,
                    hitCount: transformedSurfaces.count,
                    missCount: 0,
                    rebuildCount: 0,
                    fallbackRenderCount: 0,
                    evictionCount: 0,
                    stabilityKey: baseResolution.stabilityKey + ":transform"
                )
            }
        }

        let scale = max(1, displayScale)
        let signature = resolutionSignature(
            primitives: primitives,
            displayScale: scale
        )
        let resolutionCacheHit = signature == lastResolutionSignature
            && lastResolution?.surfaces.isEmpty == false
        NLEReactiveBodyInstrumentationPolicy.logCacheBuild(
            cache: PerfSignpost.Cache.staticFillSurface.rawValue,
            hit: resolutionCacheHit
        )
        if resolutionCacheHit,
           let lastResolution,
           !lastResolution.surfaces.isEmpty {
            lastGeneration = generation
            let lookupCount = lastResolution.surfaces.count
            return SubtitleTimelineStaticFillSurfaceResolution(
                surfaces: lastResolution.surfaces,
                sourcePrimitiveCount: primitives.count,
                lookupCount: lookupCount,
                hitCount: lookupCount,
                missCount: 0,
                rebuildCount: 0,
                fallbackRenderCount: 0,
                evictionCount: 0,
                stabilityKey: lastResolution.stabilityKey
            )
        }
        let pageWidth = max(
            1,
            CGFloat(Self.maxSurfacePhysicalPixelWidth) / scale
        )
        let pages = Self.pagePrimitives(
            from: primitives,
            pageWidth: pageWidth,
            displayScale: scale
        )
        var activeKeys = Set<CacheKey>()
        activeKeys.reserveCapacity(pages.count)
        var surfaces: [SegmentTimelineStaticFillSurface] = []
        surfaces.reserveCapacity(pages.count)
        var lookupCount = 0
        var hitCount = 0
        var missCount = 0
        var rebuildCount = 0
        var fallbackRenderCount = 0

        for pageIndex in pages.keys.sorted() {
            let pagePrimitives = (pages[pageIndex] ?? []).sorted { lhs, rhs in
                if lhs.rect.minX == rhs.rect.minX {
                    return lhs.rect.minY < rhs.rect.minY
                }
                return lhs.rect.minX < rhs.rect.minX
            }
            guard let bounds = Self.unionRect(for: pagePrimitives, displayScale: scale) else {
                continue
            }
            let key = cacheKey(
                pageIndex: pageIndex,
                bounds: bounds,
                primitives: pagePrimitives,
                displayScale: scale
            )
            activeKeys.insert(key)
            lookupCount += 1

            if let cached = cache[key] {
                hitCount += 1
                surfaces.append(cached.surface)
                continue
            }
            guard let surface = renderSurface(
                pageIndex: pageIndex,
                bounds: bounds,
                primitives: pagePrimitives,
                displayScale: scale,
                cacheKey: key.diagnosticsID
            ) else {
                missCount += 1
                fallbackRenderCount += 1
                continue
            }
            missCount += 1
            rebuildCount += 1
            cache[key] = CachedSurface(surface: surface)
            surfaces.append(surface)
        }

        let evictionCount = retainOnly(activeKeys)
        let fallbackCount = fallbackRenderCount > 0 ? lookupCount : 0
        let resolution = SubtitleTimelineStaticFillSurfaceResolution(
            surfaces: fallbackRenderCount > 0 ? [] : surfaces,
            sourcePrimitiveCount: primitives.count,
            lookupCount: lookupCount,
            hitCount: hitCount,
            missCount: missCount,
            rebuildCount: rebuildCount,
            fallbackRenderCount: fallbackCount,
            evictionCount: evictionCount,
            stabilityKey: stabilityKey(for: activeKeys)
        )
        if fallbackRenderCount > 0 {
            lastResolutionSignature = nil
            lastResolution = nil
            lastGeneration = nil
        } else {
            lastResolutionSignature = signature
            lastResolution = resolution
            lastGeneration = generation
        }
        // #6 levers A/D: a fully-rastered pass becomes the new transform
        // base; fallback passes clear it so retention never reuses a
        // partial surface set.
        if let movementRetention {
            if fallbackRenderCount > 0 {
                movementRetentionBaseSignature = nil
                movementRetentionBaseContentWidth = nil
                movementRetentionBaseResolution = nil
                movementRetentionBaseColorHash = nil
            } else {
                movementRetentionBaseSignature = movementRetention.signature
                movementRetentionBaseContentWidth = movementRetention.contentWidth
                movementRetentionBaseResolution = resolution
                movementRetentionBaseColorHash = Self.colorHash(for: primitives)
            }
        }
        return resolution
    }

    private static func pagePrimitives(
        from primitives: [SegmentTimelineStaticFillPrimitive],
        pageWidth: CGFloat,
        displayScale: CGFloat
    ) -> [Int: [SegmentTimelineStaticFillPrimitive]] {
        primitives.reduce(into: [:]) { pages, primitive in
            let alignedRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                primitive.rect,
                displayScale: displayScale
            )
            guard alignedRect.width > 0, alignedRect.height > 0 else { return }
            let startPage = Int(floor(max(0, alignedRect.minX) / pageWidth))
            let endPage = Int(floor(max(0, alignedRect.maxX - (1 / displayScale)) / pageWidth))
            for pageIndex in startPage...max(startPage, endPage) {
                let pageRect = CGRect(
                    x: CGFloat(pageIndex) * pageWidth,
                    y: alignedRect.minY,
                    width: pageWidth,
                    height: alignedRect.height
                )
                let clippedRect = alignedRect.intersection(pageRect)
                guard clippedRect.width > 0, clippedRect.height > 0 else { continue }
                pages[pageIndex, default: []].append(
                    SegmentTimelineStaticFillPrimitive(
                        id: primitive.id,
                        rect: clippedRect,
                        fillColor: primitive.fillColor,
                        fillColorSignature: primitive.fillColorSignature
                    )
                )
            }
        }
    }

    private static func unionRect(
        for primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat
    ) -> CGRect? {
        primitives.reduce(CGRect?.none) { partial, primitive in
            let rect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                primitive.rect,
                displayScale: displayScale
            )
            guard rect.width > 0, rect.height > 0 else { return partial }
            return partial?.union(rect) ?? rect
        }
    }

    private func cacheKey(
        pageIndex: Int,
        bounds: CGRect,
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat
    ) -> CacheKey {
        CacheKey(
            pageIndex: pageIndex,
            pixelMinX: Int((bounds.minX * displayScale).rounded(.down)),
            pixelMinY: Int((bounds.minY * displayScale).rounded(.down)),
            pixelWidth: max(1, Int((bounds.width * displayScale).rounded(.up))),
            pixelHeight: max(1, Int((bounds.height * displayScale).rounded(.up))),
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            primitiveKeys: primitives.map { primitive in
                [
                    primitive.id.uuidString,
                    Self.roundedRectKey(primitive.rect),
                    primitive.fillColorSignature
                ].joined(separator: ":")
            }
        )
    }

    private func renderSurface(
        pageIndex: Int,
        bounds: CGRect,
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat,
        cacheKey: String
    ) -> SegmentTimelineStaticFillSurface? {
        let size = CGSize(
            width: max(1, bounds.width),
            height: max(1, bounds.height)
        )
        guard size.width * displayScale <= CGFloat(Self.maxSurfacePhysicalPixelWidth),
              size.height * displayScale <= 4_096 else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, displayScale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            for primitive in primitives {
                let drawRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                    primitive.rect,
                    displayScale: displayScale
                )
                .offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                primitive.fillColor.setFill()
                context.cgContext.fill(drawRect)
            }
        }
        guard let cgImage = image.cgImage else { return nil }
        return SegmentTimelineStaticFillSurface(
            id: "\(pageIndex):\(cacheKey)",
            rect: bounds,
            cgImage: cgImage,
            scale: displayScale,
            cacheKey: cacheKey
        )
    }

    private func retainOnly(_ activeKeys: Set<CacheKey>) -> Int {
        let previousCount = cache.count
        cache = cache.filter { activeKeys.contains($0.key) }
        return max(0, previousCount - cache.count)
    }

    private func stabilityKey(for keys: Set<CacheKey>) -> String {
        guard !keys.isEmpty else { return "idle" }
        let orderedIDs = keys
            .map(\.diagnosticsID)
            .sorted()
        let first = orderedIDs.first?.prefix(16) ?? "none"
        let last = orderedIDs.last?.prefix(16) ?? "none"
        return "\(orderedIDs.count):\(first):\(last)"
    }

    /// Cheap order-sensitive FNV-1a over every primitive's
    /// fillColorSignature — the movement-retention fast path compares it
    /// against the base raster's stored value before transform reuse.
    private static func colorHash(
        for primitives: [SegmentTimelineStaticFillPrimitive]
    ) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        append(primitives.count, to: &hash)
        for primitive in primitives {
            append(primitive.fillColorSignature, to: &hash)
        }
        return hash
    }

    private func resolutionSignature(
        primitives: [SegmentTimelineStaticFillPrimitive],
        displayScale: CGFloat
    ) -> ResolutionSignature {
        var hash: UInt64 = 14_695_981_039_346_656_037
        Self.append(primitives.count, to: &hash)
        for primitive in primitives {
            Self.append(primitive.id, to: &hash)
            Self.appendRoundedRect(primitive.rect, to: &hash)
            Self.append(primitive.fillColorSignature, to: &hash)
        }
        return ResolutionSignature(
            displayScaleMillis: max(1, Int((displayScale * 1_000).rounded())),
            primitiveCount: primitives.count,
            primitiveHash: hash
        )
    }

    private static func append(_ id: UUID, to hash: inout UInt64) {
        var uuid = id.uuid
        withUnsafeBytes(of: &uuid) { bytes in
            for byte in bytes {
                append(byte, to: &hash)
            }
        }
        append(UInt8(0xff), to: &hash)
    }

    private static func appendRoundedRect(_ rect: CGRect, to hash: inout UInt64) {
        append(Int((rect.minX * 100).rounded()), to: &hash)
        append(Int((rect.minY * 100).rounded()), to: &hash)
        append(Int((rect.width * 100).rounded()), to: &hash)
        append(Int((rect.height * 100).rounded()), to: &hash)
    }

    private static func append(_ value: Int, to hash: inout UInt64) {
        let value = UInt64(bitPattern: Int64(value))
        for shift in stride(from: 0, through: 56, by: 8) {
            append(UInt8(truncatingIfNeeded: value >> UInt64(shift)), to: &hash)
        }
    }

    private static func append(_ value: String, to hash: inout UInt64) {
        for byte in value.utf8 {
            append(byte, to: &hash)
        }
        append(UInt8(0xff), to: &hash)
    }

    private static func append(_ byte: UInt8, to hash: inout UInt64) {
        hash ^= UInt64(byte)
        hash = hash &* 1_099_511_628_211
    }

    private static func roundedRectKey(_ rect: CGRect) -> String {
        [
            rect.minX,
            rect.minY,
            rect.width,
            rect.height
        ]
        .map { String(Int(($0 * 100).rounded())) }
        .joined(separator: ",")
    }
}

struct SubtitleSegmentTrackStaticTextLayer: View, Equatable {
    let tiles: [SegmentTimelineStaticTextRasterTile]
    let surfaces: [SegmentTimelineStaticTextCompositedSurface]
    let usesWhiteMode: Bool

    static func == (
        lhs: SubtitleSegmentTrackStaticTextLayer,
        rhs: SubtitleSegmentTrackStaticTextLayer
    ) -> Bool {
        lhs.tiles == rhs.tiles &&
            lhs.surfaces == rhs.surfaces &&
            lhs.usesWhiteMode == rhs.usesWhiteMode
    }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            if surfaces.isEmpty {
                for tile in tiles {
                    draw(tile: tile, in: size, context: &context)
                }
            } else {
                for surface in surfaces {
                    draw(surface: surface, in: size, context: &context)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func draw(
        tile: SegmentTimelineStaticTextRasterTile,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let rect = tile.rect
        guard rect.width > 1,
              rect.height > 1,
              rect.minX <= size.width,
              rect.maxX >= 0,
              rect.minY <= size.height,
              rect.maxY >= 0 else {
            return
        }
        let image = Image(decorative: tile.cgImage, scale: tile.scale, orientation: .up)
        context.draw(image, in: rect)
    }

    private func draw(
        surface: SegmentTimelineStaticTextCompositedSurface,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        let rect = surface.rect
        guard rect.width > 1,
              rect.height > 1,
              rect.minX <= size.width,
              rect.maxX >= 0,
              rect.minY <= size.height,
              rect.maxY >= 0 else {
            return
        }
        let image = Image(decorative: surface.cgImage, scale: surface.scale, orientation: .up)
        context.draw(image, in: rect)
    }
}

private extension UIColor {
    var rgbaDiagnosticsSignature: String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "\(hash)"
        }
        return [
            red,
            green,
            blue,
            alpha
        ]
        .map { String(Int(($0 * 255).rounded())) }
        .joined(separator: "-")
    }
}

nonisolated enum SegmentTimelineStaticFillRectPolicy {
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
        let minX = pixelAligned(rect.minX, scale: scale)
        let minY = pixelAligned(rect.minY, scale: scale)
        let maxX = pixelAligned(rect.maxX, scale: scale)
        let maxY = pixelAligned(rect.maxY, scale: scale)
        return CGRect(
            x: minX,
            y: minY,
            width: max(minimumPixel, maxX - minX),
            height: max(minimumPixel, maxY - minY)
        )
    }

    private static func pixelAligned(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
    }
}

nonisolated enum SegmentTimelineDynamicFillOverlayPolicy {
    static func pixelAlignedOverlayRect(
        x: CGFloat,
        centerY: CGFloat,
        width: CGFloat,
        height: CGFloat,
        displayScale: CGFloat
    ) -> CGRect {
        SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
            CGRect(
                x: x,
                y: centerY - height / 2,
                width: width,
                height: height
            ),
            displayScale: displayScale
        )
    }

    static func shouldDrawDynamicFill(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        mergePreviewCandidateSegmentIDs: Set<UUID>
    ) -> Bool {
        let segmentID = segment.id
        let isActive = segmentID == activeSubtitleID ||
            segmentID == selectedSubtitleID ||
            segmentID == editingSubtitleID
        guard isActive else { return false }
        guard !segment.isGap else { return true }
        return !mergePreviewCandidateSegmentIDs.contains(segmentID)
    }
}

struct SegmentTimelineDynamicFillOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Group {
            if SegmentTimelineDynamicFillOverlayPolicy.shouldDrawDynamicFill(
                segment: segment,
                activeSubtitleID: activeSubtitleID,
                selectedSubtitleID: selectedSubtitleID,
                editingSubtitleID: editingSubtitleID,
                mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs
            ) {
                Rectangle().fill(dynamicFill)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var dynamicFill: Color {
        SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: [],
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        ).fill
    }
}

nonisolated struct SubtitleTrackPlayheadTailPrimitive: Identifiable, Equatable {
    let id: UUID
    let x: CGFloat
    let topY: CGFloat
    let height: CGFloat
    let lineWidth: CGFloat
}

nonisolated enum SubtitleTrackPlayheadTailOverlayPolicy {
    static let defaultLineWidth: CGFloat = 1

    static func primitive(
        id: UUID,
        playheadContentX: CGFloat,
        segmentStartX: CGFloat,
        segmentWidth: CGFloat,
        segmentTopY: CGFloat,
        segmentHeight: CGFloat,
        lineWidth: CGFloat = defaultLineWidth
    ) -> SubtitleTrackPlayheadTailPrimitive? {
        guard let globalX = PlayheadVisualState.subtitleTrackSegmentTailGlobalX(
            playheadContentX: playheadContentX,
            segmentStartX: segmentStartX,
            segmentWidth: segmentWidth
        ) else {
            return nil
        }
        return SubtitleTrackPlayheadTailPrimitive(
            id: id,
            x: globalX,
            topY: segmentTopY,
            height: max(0, segmentHeight),
            lineWidth: max(0, lineWidth)
        )
    }

    static func pixelAlignedRect(
        for primitive: SubtitleTrackPlayheadTailPrimitive,
        displayScale: CGFloat
    ) -> CGRect {
        let scale = max(displayScale, 1)
        let minimumPixel = 1 / scale
        let lineWidth = max(minimumPixel, primitive.lineWidth)
        let originX = pixelAligned(primitive.x - lineWidth / 2, scale: scale)
        let originY = pixelAligned(primitive.topY, scale: scale)
        let maxY = pixelAligned(primitive.topY + primitive.height, scale: scale)
        return CGRect(
            x: originX,
            y: originY,
            width: lineWidth,
            height: max(minimumPixel, maxY - originY)
        )
    }

    private static func pixelAligned(_ value: CGFloat, scale: CGFloat) -> CGFloat {
        (value * scale).rounded() / scale
    }
}

struct SubtitleTrackPlayheadTailOverlay: View {
    let primitives: [SubtitleTrackPlayheadTailPrimitive]
    let visualState: PlayheadVisualState
    let whiteModeEnabled: Bool
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(primitives) { primitive in
                let rect = SubtitleTrackPlayheadTailOverlayPolicy.pixelAlignedRect(
                    for: primitive,
                    displayScale: displayScale
                )
                Rectangle()
                    .fill(tailColor)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var tailColor: Color {
        Color.playheadAccent(
            for: visualState,
            whiteModeEnabled: whiteModeEnabled
        )
        .opacity(PlayheadVisualState.subtitleTrackSegmentTailOpacity)
    }
}

extension SubtitleSegmentTrackCanvasLayer: Equatable {
    static func == (
        lhs: SubtitleSegmentTrackCanvasLayer,
        rhs: SubtitleSegmentTrackCanvasLayer
    ) -> Bool {
        // The body draws `surfaces` and colors fills from the stroke-state
        // ID sets and showsBoundaryArrows, so equality must cover every
        // draw input — not just the static render signature (mirrors
        // `SubtitleSegmentTrackStaticTextLayer`).
        lhs.staticRenderSignature == rhs.staticRenderSignature &&
            lhs.surfaces == rhs.surfaces &&
            lhs.overlappingSubtitleIDs == rhs.overlappingSubtitleIDs &&
            lhs.boundaryDragAdjustedSegmentIDs == rhs.boundaryDragAdjustedSegmentIDs &&
            lhs.longPressSelectedSegmentIDs == rhs.longPressSelectedSegmentIDs &&
            lhs.showsBoundaryArrows == rhs.showsBoundaryArrows
    }
}

private extension View {
    @ViewBuilder
    func subtitleTrackDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}
