import SwiftUI
import Combine
import UIKit

struct SegmentTimelineChromeStyle {
    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat
    let usesDashedStroke: Bool
    let visualLOD: SegmentTimelineSubtitleVisualLODStyle
}

nonisolated enum SegmentTimelineLowZoomSubtitleShadingPolicy {
    static let maximumShadedZoomPercent = 50

    static func fraction(zoomPercent: Int) -> CGFloat {
        let clamped = min(max(zoomPercent, 0), maximumShadedZoomPercent)
        return CGFloat(maximumShadedZoomPercent - clamped)
            / CGFloat(maximumShadedZoomPercent)
    }

    static func color(
        fill: Color,
        stroke: Color,
        zoomPercent: Int,
        traitCollection: UITraitCollection = .current
    ) -> Color {
        Color(uiColor(
            fill: fill,
            stroke: stroke,
            zoomPercent: zoomPercent,
            traitCollection: traitCollection
        ))
    }

    static func uiColor(
        fill: Color,
        stroke: Color,
        zoomPercent: Int,
        traitCollection: UITraitCollection = .current
    ) -> UIColor {
        let amount = fraction(zoomPercent: zoomPercent)
        guard amount > 0 else {
            return UIColor(fill).resolvedColor(with: traitCollection)
        }
        let base = UIColor(fill).resolvedColor(with: traitCollection)
        let edge = UIColor(stroke).resolvedColor(with: traitCollection)
        var br: CGFloat = 0
        var bg: CGFloat = 0
        var bb: CGFloat = 0
        var ba: CGFloat = 0
        var er: CGFloat = 0
        var eg: CGFloat = 0
        var eb: CGFloat = 0
        var ea: CGFloat = 0
        guard base.getRed(&br, green: &bg, blue: &bb, alpha: &ba),
              edge.getRed(&er, green: &eg, blue: &eb, alpha: &ea) else {
            return amount >= 0.5 ? edge : base
        }
        return UIColor(
            red: br + (er - br) * amount,
            green: bg + (eg - bg) * amount,
            blue: bb + (eb - bb) * amount,
            alpha: ba + (ea - ba) * amount
        )
    }
}

/// Continuous visual-detail policy for dense subtitle segments. Geometry,
/// timing, hit targets and document rows remain exact; only paint primitives
/// change as a segment occupies fewer screen pixels.
nonisolated struct SegmentTimelineSubtitleVisualLODStyle: Equatable, Sendable {
    enum Mode: String, Equatable, Sendable {
        case box
        case line
        case filledArea = "filled_area"
    }

    let mode: Mode
    let lineThickness: CGFloat
}

nonisolated enum SegmentTimelineSubtitleVisualLODPolicy {
    static let boxMinimumPixels: CGFloat = 12
    static let filledAreaMaximumPixels: CGFloat = 1.5

    /// The intermediate colored line gets progressively thicker as density
    /// increases. It is monotonic, so neither the line nor its border blinks
    /// off at a zoom threshold.
    static func style(
        renderWidth: CGFloat,
        displayScale: CGFloat,
        segmentHeight: CGFloat
    ) -> SegmentTimelineSubtitleVisualLODStyle {
        let scale = displayScale.isFinite && displayScale > 0 ? displayScale : 1
        let pixels = max(0, renderWidth.isFinite ? renderWidth * scale : 0)
        let minimumLine = 1 / scale
        let maximumLine = max(minimumLine, min(segmentHeight, 4 / scale))
        guard pixels < boxMinimumPixels else {
            return SegmentTimelineSubtitleVisualLODStyle(
                mode: .box,
                lineThickness: minimumLine
            )
        }
        guard pixels >= filledAreaMaximumPixels else {
            return SegmentTimelineSubtitleVisualLODStyle(
                mode: .filledArea,
                lineThickness: maximumLine
            )
        }
        // Zooming out lowers `pixels`, so the intermediate line thickens
        // continuously toward the filled-area regime.  Reversing this would
        // make a denser row thinner immediately before it becomes filled.
        let progress = (boxMinimumPixels - pixels)
            / max(0.001, boxMinimumPixels - filledAreaMaximumPixels)
        return SegmentTimelineSubtitleVisualLODStyle(
            mode: .line,
            lineThickness: minimumLine + (maximumLine - minimumLine) * progress
        )
    }
}

nonisolated struct SegmentTimelineStaticRenderSignature: Equatable {
    struct Block: Equatable {
        let id: UUID
        let rect: CGRect
        let isGap: Bool
        let internalSeparatorXs: [CGFloat]

        init(
            id: UUID,
            rect: CGRect,
            isGap: Bool,
            internalSeparatorXs: [CGFloat] = []
        ) {
            self.id = id
            self.rect = rect
            self.isGap = isGap
            self.internalSeparatorXs = internalSeparatorXs
        }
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
            for separatorX in block.internalSeparatorXs {
                Self.append("separator:\(Self.rounded(separatorX))", to: &hash)
            }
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
                    isGap: block.segment.isGap,
                    internalSeparatorXs: block.internalSeparatorXs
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

/// Legacy signature-diff vocabulary.
///
/// IMPORTANT!! This is no longer the logging authority. Its `.geometry` bucket
/// folded zoom, pan and window scroll into one reason and produced 77% of the
/// measured `subtitle_static_render_surface_rebuilt` records. The subtitle
/// track now classifies with `SegmentTimelineStaticSurfaceRebuildPolicy`, which
/// has no `geometry` case at all and treats zoom/pan as placement updates.
/// What remains here is the movement-retention diff used by
/// `SegmentTimelineStaticRenderCoalescingPolicy` and the fill-surface transform
/// reuse; do not reintroduce it as a rebuild-log reason.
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
            if lhs.id != rhs.id ||
                lhs.isGap != rhs.isGap ||
                lhs.internalSeparatorXs != rhs.internalSeparatorXs {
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
        let internalSeparatorXs: [CGFloat]
    }

    static func coalesce(
        blocks: [SegmentTimelineStaticRenderSignature.Block],
        minRenderWidth: CGFloat,
        maxVisualGap: CGFloat = 0,
        preservedIDs: Set<UUID> = []
    ) -> [AggregateBlock] {
        guard !blocks.isEmpty else { return [] }
        guard minRenderWidth.isFinite, minRenderWidth > 0 else {
            return blocks.map {
                AggregateBlock(
                    ids: [$0.id],
                    rect: $0.rect,
                    isGap: $0.isGap,
                    internalSeparatorXs: $0.internalSeparatorXs
                )
            }
        }

        var aggregates: [AggregateBlock] = []
        aggregates.reserveCapacity(blocks.count)

        var runIDs: [UUID] = []
        var runMinX: CGFloat = 0
        var runMaxX: CGFloat = 0
        var runMinY: CGFloat = 0
        var runMaxY: CGFloat = 0
        var runIsGap = false
        var runSeparatorXs: [CGFloat] = []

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
                    isGap: runIsGap,
                    internalSeparatorXs: runSeparatorXs
                )
            )
            runIDs = []
            runSeparatorXs = []
        }

        let resolvedMaxVisualGap = maxVisualGap.isFinite ? max(0, maxVisualGap) : 0
        for block in blocks {
            let isSubThreshold = block.rect.width <= minRenderWidth
            if !isSubThreshold || preservedIDs.contains(block.id) {
                flushRun()
                aggregates.append(
                    AggregateBlock(
                        ids: [block.id],
                        rect: block.rect,
                        isGap: block.isGap,
                        internalSeparatorXs: block.internalSeparatorXs
                    )
                )
                continue
            }
            let touchesRun = block.rect.minX <= runMaxX + resolvedMaxVisualGap
            if !runIDs.isEmpty, touchesRun, runIsGap == block.isGap {
                runSeparatorXs.append((runMaxX + block.rect.minX) / 2)
                runSeparatorXs.append(contentsOf: block.internalSeparatorXs)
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
                runSeparatorXs = block.internalSeparatorXs
            }
        }
        flushRun()
        return aggregates
    }
}

/// Shipping fallback wiring for the movement-coalescing levers A (transform-
/// decoupled static surface) and D (static rebuild coalescing) on the static
/// fill surface pipeline (#6).
///
/// Default ON: the primary pinch route now transforms the complete retained
/// host without publishing scale per input frame. If an alternate/legacy
/// gesture path still reevaluates the fill cache mid-pinch, this guard also
/// forbids per-step raster work. Set `AISS_NLE_STATIC_SURFACE_TRANSFORM=0`
/// only for focused regression A/B.
nonisolated enum SegmentTimelineStaticSurfaceTransformWiring {
    nonisolated static let defaultIsEnabled = true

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

    /// Never re-raster inside a continuous pinch. The retained preview may be
    /// temporarily scaled across the complete supported range; release builds
    /// one crisp surface at the committed width.
    static let maxScaleDriftForCrispReuse: CGFloat = 4_800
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
                rect: SegmentTimelineStaticRenderQuantizationPolicy.quantizedRect(block.rect, bucket: bucket),
                internalSeparatorXs: block.internalSeparatorXs.map {
                    SegmentTimelineStaticRenderQuantizationPolicy.quantize($0, bucket: bucket)
                }
            )
        }
        guard !disablesCoalescing else { return quantized }

        let signatureBlocks = quantized.map { block in
            SegmentTimelineStaticRenderSignature.Block(
                id: block.id,
                rect: block.rect,
                isGap: block.segment.isGap,
                internalSeparatorXs: block.internalSeparatorXs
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
                rect: aggregate.rect,
                internalSeparatorXs: aggregate.internalSeparatorXs
            )
        }
    }
}

/// Experimental full-document low-zoom render window.
///
/// Subtitle, clip, waveform and snap data stay resident in their model/index
/// caches independently of this switch. Materializing every subtitle as a
/// CALayer/text surface is intentionally off in production: the 648-row
/// physical fixture proved that its first root invalidation can fault hundreds
/// of cold surfaces at once. The normal paged CALayer path instead keeps the
/// current viewport plus continuity/velocity prefetch resident, while the
/// environment override remains available for focused device A/B measurement.
nonisolated enum SegmentTimelineLowZoomStableRenderWindowPolicy {
    nonisolated static let defaultIsEnabled = false
    /// Covers the 50% range of the long physical-iPad fixture while bounding
    /// the pair of paged fill/text surfaces to a few hundred MB at 2x scale.
    nonisolated static let maximumResidentContentWidth: CGFloat = 192_000
    /// Only used by the opt-in A/B path. Warning pressure halves the maximum
    /// experimental surface; critical pressure disables it entirely.
    nonisolated static let warningMaximumResidentContentWidth: CGFloat = 96_000

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_LOW_ZOOM_STABLE_WINDOW") else {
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

    static func usesFullRangeRenderWindow(
        showsBlocks: Bool,
        allowsTimelineEditing: Bool,
        isPinchInteractionActive: Bool,
        contentWidth: CGFloat,
        cacheSheddingLevel: AdaptiveCacheSheddingLevel
    ) -> Bool {
        usesFullRangeRenderWindow(
            isEnabled: isEnabled,
            showsBlocks: showsBlocks,
            allowsTimelineEditing: allowsTimelineEditing,
            isPinchInteractionActive: isPinchInteractionActive,
            contentWidth: contentWidth,
            cacheSheddingLevel: cacheSheddingLevel
        )
    }

    static func usesFullRangeRenderWindow(
        isEnabled: Bool,
        showsBlocks: Bool,
        allowsTimelineEditing: Bool,
        isPinchInteractionActive: Bool,
        contentWidth: CGFloat,
        cacheSheddingLevel: AdaptiveCacheSheddingLevel
    ) -> Bool {
        let residentWidthLimit: CGFloat
        switch cacheSheddingLevel {
        case .none:
            residentWidthLimit = maximumResidentContentWidth
        case .trimHalf:
            residentWidthLimit = warningMaximumResidentContentWidth
        case .purgeAll:
            residentWidthLimit = 0
        }
        let hasBoundedResidentWidth = contentWidth.isFinite
            && contentWidth > 0
            && contentWidth <= residentWidthLimit
        return isEnabled
            && showsBlocks
            && !allowsTimelineEditing
            && !isPinchInteractionActive
            && hasBoundedResidentWidth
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

/// Owner-defined low-detail LOD: the 0...50% overview keeps navigation,
/// ruler, waveform and playhead surfaces, but does not materialize subtitle
/// blocks. At this density the individual blocks are not editable and their
/// static raster work is the dominant drag cost.
nonisolated enum SegmentTimelineLowZoomBlockVisibilityPolicy {
    // Owner (2026-07-16): restore AISS behavior — real subtitle/clip blocks at
    // every zoom. The low-zoom overview suppression (and with it the A1 density
    // strip, which only mounts while blocks are hidden) is off by default;
    // AISS_NLE_HIDE_LOW_ZOOM_BLOCKS=1 remains as the opt-in escape hatch.
    // Known tradeoff the owner accepted: low-zoom input jank the suppression
    // had removed (evidence doc low_zoom_block_suppression_20260716.md, now
    // available through Git history only).
    static let defaultIsEnabled = false
    static let maximumHiddenZoomPercent = 50

    static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_HIDE_LOW_ZOOM_BLOCKS") else {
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

    static func showsBlocks(zoomPercent: Int) -> Bool {
        !isEnabled || zoomPercent > maximumHiddenZoomPercent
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
