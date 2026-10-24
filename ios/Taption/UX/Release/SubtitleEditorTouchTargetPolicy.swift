import CoreGraphics
import Foundation

/// A11YT019 (CMP015C A11Y-07/10/11/21 target-size findings, owner default
/// 2026-10-19): the small subtitle-editor controls keep their visual size and
/// layout, and only the FINGER region grows toward the 44pt floor.
///
/// Growing every control to 44pt blindly would make neighbours overlap: the
/// row's trailing cluster is only `SubtitleEditorRowTrailingLanePolicy
/// .elementSpacing` (8pt) apart, the top rail's round controls 4pt. So one pure
/// policy computes every expanded rectangle and guarantees two interactive
/// neighbours never claim the same point: each side of a control may grow at
/// most to the midpoint of the gap to the next interactive control, and never
/// past the container the control lives in (a row must not reach into the row
/// below it; the top rail must not reach into the first list row). When one
/// side is short, the other side takes the remaining slack as far as its own
/// limit allows, so a lone control still reaches the full floor.
///
/// Everything here is geometry only. The views translate a `HitRegion` into a
/// layout-neutral transparent overlay (`subtitleEditorExpandedHitTarget`); the
/// drawn chrome, `.frame` sizes and spacing are untouched, which is why the
/// existing 28pt visual-size pins remain valid.
nonisolated enum SubtitleEditorTouchTargetPolicy {
    /// Apple HIG / `taption-size-minimum-touch-target`. Pinned to
    /// `TaptionControlMetrics.minimumTouchTargetHeight` by the policy tests so
    /// the two floors cannot drift apart.
    static let minimumTargetSize: CGFloat = 44

    /// Finger region of one control relative to its own layout frame: the
    /// region's size and the offset of its centre from the control's centre.
    struct HitRegion: Equatable, Sendable {
        var size: CGSize
        var centerOffset: CGSize

        static let unexpanded = HitRegion(size: .zero, centerOffset: .zero)

        /// A zero dimension means "keep the control's own extent on that axis".
        var isEmpty: Bool { size.width <= 0 && size.height <= 0 }
    }

    /// Expanded, mutually non-overlapping frames for horizontally adjacent
    /// interactive controls. `controls` are the layout frames of every control
    /// that reacts to touch in this cluster (non-interactive spacers and empty
    /// slots are simply not listed); `bounds` is the container no region may
    /// leave. The result keeps the input order and always contains the input
    /// frame.
    static func expandedFrames(
        controls: [CGRect],
        bounds: CGRect,
        minimumSize: CGFloat = minimumTargetSize
    ) -> [CGRect] {
        guard !controls.isEmpty else { return [] }
        let order = controls.indices.sorted { lhs, rhs in
            let a = controls[lhs], b = controls[rhs]
            return a.minX == b.minX ? lhs < rhs : a.minX < b.minX
        }
        var result = controls
        for (position, index) in order.enumerated() {
            let frame = controls[index]
            var leftLimit = bounds.minX
            var rightLimit = bounds.maxX
            if position > 0 {
                let previous = controls[order[position - 1]]
                leftLimit = max(leftLimit, (previous.maxX + frame.minX) / 2)
            }
            if position < order.count - 1 {
                let next = controls[order[position + 1]]
                rightLimit = min(rightLimit, (frame.maxX + next.minX) / 2)
            }
            let horizontal = expand(
                lower: frame.minX,
                upper: frame.maxX,
                lowerLimit: leftLimit,
                upperLimit: rightLimit,
                minimumLength: minimumSize
            )
            let vertical = expand(
                lower: frame.minY,
                upper: frame.maxY,
                lowerLimit: bounds.minY,
                upperLimit: bounds.maxY,
                minimumLength: minimumSize
            )
            result[index] = CGRect(
                x: horizontal.lower,
                y: vertical.lower,
                width: horizontal.upper - horizontal.lower,
                height: vertical.upper - vertical.lower
            )
        }
        return result
    }

    /// One axis. Grows symmetrically toward `minimumLength`, clamps each side
    /// to its limit, then hands any remaining need to the side that still has
    /// room. Never shrinks the original span and never passes a limit that is
    /// already inside the span.
    static func expand(
        lower: CGFloat,
        upper: CGFloat,
        lowerLimit: CGFloat,
        upperLimit: CGFloat,
        minimumLength: CGFloat
    ) -> (lower: CGFloat, upper: CGFloat) {
        let needed = max(0, minimumLength - (upper - lower))
        guard needed > 0 else { return (lower, upper) }
        let lowerAvailable = max(0, lower - lowerLimit)
        let upperAvailable = max(0, upperLimit - upper)
        var lowerGrowth = min(needed / 2, lowerAvailable)
        var upperGrowth = min(needed / 2, upperAvailable)
        var slack = needed - lowerGrowth - upperGrowth
        if slack > 0 {
            let extra = min(slack, lowerAvailable - lowerGrowth)
            lowerGrowth += extra
            slack -= extra
        }
        if slack > 0 {
            upperGrowth += min(slack, upperAvailable - upperGrowth)
        }
        return (lower - lowerGrowth, upper + upperGrowth)
    }

    /// Converts a control frame and its expanded frame into the overlay
    /// description the views apply.
    static func hitRegion(control: CGRect, expanded: CGRect) -> HitRegion {
        HitRegion(
            size: expanded.size,
            centerOffset: CGSize(
                width: expanded.midX - control.midX,
                height: expanded.midY - control.midY
            )
        )
    }

    /// Vertical-only growth for a control whose width is already comfortable
    /// (or unknown at layout time, like the fixed-size speaker-filter pill):
    /// the region spans the control's own width and the container's height
    /// up to the floor.
    static func verticalHitRegion(
        controlHeight: CGFloat,
        containerHeight: CGFloat,
        minimumSize: CGFloat = minimumTargetSize
    ) -> HitRegion {
        let span = expand(
            lower: (containerHeight - controlHeight) / 2,
            upper: (containerHeight + controlHeight) / 2,
            lowerLimit: 0,
            upperLimit: containerHeight,
            minimumLength: minimumSize
        )
        return HitRegion(
            size: CGSize(width: 0, height: span.upper - span.lower),
            centerOffset: CGSize(
                width: 0,
                height: (span.lower + span.upper) / 2 - containerHeight / 2
            )
        )
    }

    // MARK: - Subtitle row trailing cluster

    /// The row's trailing cluster: [marker slot][gap][warning slot | silence
    /// "+" column][gap][delete]. Measured in a local space whose origin is the
    /// marker slot's leading edge and whose vertical range is the row.
    enum TrailingControl: Hashable, Sendable {
        case markerFlag
        case warningIcon
        case silenceAdd
        case deleteControl
    }

    struct TrailingClusterMetrics: Equatable, Sendable {
        /// Width of the two fixed marker/warning slots.
        var slotWidth: CGFloat = SubtitleEditorRowWarningPresentation.reservedWidth
        /// Gap between cluster elements.
        var elementSpacing: CGFloat = SubtitleEditorRowTrailingLanePolicy.elementSpacing
        /// Delete control layout frame (28pt square).
        var deleteControlSize: CGFloat = SubtitleEditorDeleteControlVisualContract.hitTargetSize
        /// Silence "+" finger square, centred on the warning column.
        var silenceAddHitSize: CGFloat = SubtitleEditorSilenceAddControlSlot.hitTargetSize
        /// The `Spacer(minLength:)` that separates the text lane from the
        /// cluster; the cluster may grow into it but never past it.
        var leadingClearance: CGFloat = 8
        /// The cluster's `.padding(.trailing, TaptionDesignMetrics.hairlineSpacing)` plus the row's own trailing
        /// padding — inside the row, outside every other control. Same
        /// nonisolated constant the retained surface resolves the lane with.
        var trailingClearance: CGFloat =
            SubtitleEditorSilenceAddControlSlot.deleteControlTrailingInset
        /// Marker flag column height (`.frame(minHeight: 30)`).
        var markerFlagHeight: CGFloat = 30

        init() {}
    }

    struct TrailingClusterLayout: Equatable, Sendable {
        var bounds: CGRect
        var frames: [TrailingControl: CGRect]
    }

    /// Layout frames of the interactive controls present in a row's trailing
    /// cluster, in cluster-local coordinates.
    static func trailingClusterLayout(
        rowHeight: CGFloat,
        hasMarker: Bool,
        hasWarning: Bool,
        isSilence: Bool,
        metrics: TrailingClusterMetrics = TrailingClusterMetrics()
    ) -> TrailingClusterLayout {
        let slot = metrics.slotWidth
        let gap = metrics.elementSpacing
        let secondSlotMinX = slot + gap
        let deleteMinX = secondSlotMinX + slot + gap
        let clusterWidth = deleteMinX + metrics.deleteControlSize
        func centered(x: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
            CGRect(
                x: x,
                y: (rowHeight - height) / 2,
                width: width,
                height: height
            )
        }
        var frames: [TrailingControl: CGRect] = [
            .deleteControl: centered(
                x: deleteMinX,
                width: metrics.deleteControlSize,
                height: metrics.deleteControlSize
            )
        ]
        if isSilence {
            let columnMidX = secondSlotMinX + slot / 2
            frames[.silenceAdd] = centered(
                x: columnMidX - metrics.silenceAddHitSize / 2,
                width: metrics.silenceAddHitSize,
                height: metrics.silenceAddHitSize
            )
        } else {
            if hasWarning {
                frames[.warningIcon] = centered(
                    x: secondSlotMinX, width: slot, height: slot
                )
            }
            if hasMarker {
                // Both present: marker takes the first slot. Alone it takes
                // the second slot (`SubtitleEditorMarkerWarningTrailingClusterPolicy`).
                frames[.markerFlag] = centered(
                    x: hasWarning ? 0 : secondSlotMinX,
                    width: slot,
                    height: min(metrics.markerFlagHeight, rowHeight)
                )
            }
        }
        return TrailingClusterLayout(
            bounds: CGRect(
                x: -metrics.leadingClearance,
                y: 0,
                width: metrics.leadingClearance + clusterWidth + metrics.trailingClearance,
                height: rowHeight
            ),
            frames: frames
        )
    }

    /// Expanded, non-overlapping finger regions for the cluster.
    static func trailingClusterHitRegions(
        rowHeight: CGFloat,
        hasMarker: Bool,
        hasWarning: Bool,
        isSilence: Bool,
        metrics: TrailingClusterMetrics = TrailingClusterMetrics(),
        minimumSize: CGFloat = minimumTargetSize
    ) -> [TrailingControl: HitRegion] {
        let layout = trailingClusterLayout(
            rowHeight: rowHeight,
            hasMarker: hasMarker,
            hasWarning: hasWarning,
            isSilence: isSilence,
            metrics: metrics
        )
        let controls = layout.frames.keys.sorted { layout.frames[$0]!.minX < layout.frames[$1]!.minX }
        let frames = controls.map { layout.frames[$0]! }
        let expanded = expandedFrames(
            controls: frames,
            bounds: layout.bounds,
            minimumSize: minimumSize
        )
        var regions: [TrailingControl: HitRegion] = [:]
        for (index, control) in controls.enumerated() {
            regions[control] = hitRegion(control: frames[index], expanded: expanded[index])
        }
        return regions
    }

    // MARK: - Panel top rail

    enum RailControl: Hashable, Sendable {
        case speakerFilter
        case search
        case close
    }

    struct RailMetrics: Equatable, Sendable {
        var railHeight: CGFloat = EditorTopChromePresentation.topMenuBarHeight
        var roundControlSize: CGFloat = EditorCloseIndicatorVisualContract.hitTargetSize
        var filterHeight: CGFloat = EditorTopChromePresentation.controlVisualHeight
        var frameSpacing: CGFloat = EditorTopChromePresentation.roundControlFrameSpacing
        /// `.padding(.leading, roundControlVisualInset)` on the search button.
        var searchLeadingPadding: CGFloat = EditorTopChromePresentation.roundControlVisualInset
        var trailingInset: CGFloat = EditorTopChromePresentation.roundControlTrailingInset
        /// Width assumed for the fixed-size filter pill. Only its trailing edge
        /// matters (it bounds the search button); the pill itself grows
        /// vertically only.
        var filterWidth: CGFloat = 60

        init() {}
    }

    /// Finger regions for the rail controls. `x` is measured from the rail's
    /// trailing edge (negative to the left) so the filter's unknown width
    /// never moves the round controls.
    static func railHitRegions(
        metrics: RailMetrics = RailMetrics(),
        minimumSize: CGFloat = minimumTargetSize
    ) -> [RailControl: HitRegion] {
        let round = metrics.roundControlSize
        let closeMinX = -metrics.trailingInset - round
        let searchMinX = closeMinX - metrics.frameSpacing - round
        let filterMaxX = searchMinX - metrics.searchLeadingPadding - metrics.frameSpacing
        func centered(x: CGFloat, width: CGFloat, height: CGFloat) -> CGRect {
            CGRect(x: x, y: (metrics.railHeight - height) / 2, width: width, height: height)
        }
        let filter = centered(
            x: filterMaxX - metrics.filterWidth,
            width: metrics.filterWidth,
            height: metrics.filterHeight
        )
        let search = centered(x: searchMinX, width: round, height: round)
        let close = centered(x: closeMinX, width: round, height: round)
        let bounds = CGRect(
            x: filter.minX,
            y: 0,
            width: -filter.minX,
            height: metrics.railHeight
        )
        let expanded = expandedFrames(
            controls: [filter, search, close],
            bounds: bounds,
            minimumSize: minimumSize
        )
        return [
            .speakerFilter: verticalHitRegion(
                controlHeight: metrics.filterHeight,
                containerHeight: metrics.railHeight,
                minimumSize: minimumSize
            ),
            .search: hitRegion(control: search, expanded: expanded[1]),
            .close: hitRegion(control: close, expanded: expanded[2])
        ]
    }

    // MARK: - Search field clear glyph

    struct SearchClearMetrics: Equatable, Sendable {
        var glyphSize: CGFloat = 14
        /// `HStack(spacing: 8)` between field, clear glyph and Done.
        var spacing: CGFloat = 8
        /// `.frame(height: 40)` of the search row.
        var rowHeight: CGFloat = 40

        init() {}
    }

    /// The clear glyph sits between the text field and the Done button, both
    /// interactive, so it can only take half of each gap.
    static func searchClearHitRegion(
        metrics: SearchClearMetrics = SearchClearMetrics(),
        minimumSize: CGFloat = minimumTargetSize
    ) -> HitRegion {
        let glyph = CGRect(
            x: 0,
            y: (metrics.rowHeight - metrics.glyphSize) / 2,
            width: metrics.glyphSize,
            height: metrics.glyphSize
        )
        let field = CGRect(
            x: glyph.minX - metrics.spacing - 100, y: 0, width: 100, height: metrics.rowHeight
        )
        let done = CGRect(
            x: glyph.maxX + metrics.spacing, y: 0, width: 44, height: metrics.rowHeight
        )
        let bounds = CGRect(
            x: field.minX, y: 0, width: done.maxX - field.minX, height: metrics.rowHeight
        )
        let expanded = expandedFrames(
            controls: [field, glyph, done],
            bounds: bounds,
            minimumSize: minimumSize
        )
        return hitRegion(control: glyph, expanded: expanded[1])
    }
}
