import CoreGraphics
import Foundation

/// Single-pass 2D draw plan for the subtitle segment track (#6 GPU render lever).
///
/// The 0%-zoom drag cost is not GPU work — thousands of flat 2D bars are trivial
/// for the GPU — it is the thousands of per-segment SwiftUI/UIKit view nodes the
/// CPU lays out and composites every frame. This planner turns the resolved
/// render blocks into a flat, ordered list of fill commands for ONE immediate-mode
/// pass (SwiftUI `Canvas` / Metal) with zero per-segment view nodes: it culls to
/// the visible window and collapses runs of adjacent same-kind, same-color
/// sub-pixel blocks into a single true-union fill.
///
/// This is the pure, device-free core. The `Canvas`/Metal view that consumes it,
/// the dark-flag rollout, and the on-device profiling are the render-core owner
/// lane (OpenGL is deprecated on iOS — the surface is Canvas/Metal, not GL).
nonisolated enum SegmentTimelineCanvasDrawPlan {
    /// Minimal per-block input the caller builds: block style already resolved to
    /// a color signature, gap flag known. Kept free of UIColor/SwiftUI so the
    /// planner stays pure and testable; the caller maps the signature back to a
    /// concrete fill when drawing.
    nonisolated struct FillBlock: Equatable, Sendable {
        let id: UUID
        let rect: CGRect
        let isGap: Bool
        let fillColorSignature: String
    }

    /// One fill command for a single Canvas/Metal pass. `sourceIDs` lists every
    /// block folded into this fill (a single id when unmerged) so hit-testing and
    /// diagnostics can map a drawn fill back to its segments.
    nonisolated struct FillCommand: Equatable, Sendable {
        let rect: CGRect
        let isGap: Bool
        let fillColorSignature: String
        let sourceIDs: [UUID]
    }

    /// Builds the ordered fill draw commands for one immediate-mode pass:
    /// 1. cull blocks outside the visible window `[visibleMinX, visibleMaxX)`
    ///    (a degenerate/empty window disables culling so nothing is hidden);
    /// 2. merge maximal runs of consecutive same-kind, same-color blocks whose
    ///    width is below `coalesceBelowWidth` into one true-union fill.
    ///
    /// Blocks at or above the width threshold pass through unmerged, and a kind
    /// (gap↔subtitle) or color change always splits a run so the fill stays
    /// correct. Order is preserved. A non-positive `coalesceBelowWidth` disables
    /// coalescing (cull-only).
    static func fillCommands(
        blocks: [FillBlock],
        visibleMinX: CGFloat,
        visibleMaxX: CGFloat,
        coalesceBelowWidth: CGFloat
    ) -> [FillCommand] {
        guard !blocks.isEmpty else { return [] }

        let culls = visibleMaxX > visibleMinX
        let visible = culls
            ? blocks.filter { $0.rect.maxX > visibleMinX && $0.rect.minX < visibleMaxX }
            : blocks
        guard !visible.isEmpty else { return [] }

        let merges = coalesceBelowWidth.isFinite && coalesceBelowWidth > 0
        guard merges else {
            return visible.map {
                FillCommand(
                    rect: $0.rect,
                    isGap: $0.isGap,
                    fillColorSignature: $0.fillColorSignature,
                    sourceIDs: [$0.id]
                )
            }
        }

        var commands: [FillCommand] = []
        commands.reserveCapacity(visible.count)

        var runIDs: [UUID] = []
        var runMinX: CGFloat = 0
        var runMinY: CGFloat = 0
        var runMaxX: CGFloat = 0
        var runMaxY: CGFloat = 0
        var runIsGap = false
        var runSignature = ""

        func flushRun() {
            guard !runIDs.isEmpty else { return }
            commands.append(
                FillCommand(
                    // True union rect: span the full vertical extent of the run,
                    // not the first block's height (matches the hardened E core).
                    rect: CGRect(
                        x: runMinX,
                        y: runMinY,
                        width: max(0, runMaxX - runMinX),
                        height: max(0, runMaxY - runMinY)
                    ),
                    isGap: runIsGap,
                    fillColorSignature: runSignature,
                    sourceIDs: runIDs
                )
            )
            runIDs = []
        }

        for block in visible {
            let isSubThreshold = block.rect.width < coalesceBelowWidth
            if !isSubThreshold {
                flushRun()
                commands.append(
                    FillCommand(
                        rect: block.rect,
                        isGap: block.isGap,
                        fillColorSignature: block.fillColorSignature,
                        sourceIDs: [block.id]
                    )
                )
                continue
            }
            let touchesRun = block.rect.minX <= runMaxX
            if !runIDs.isEmpty,
               touchesRun,
               runIsGap == block.isGap,
               runSignature == block.fillColorSignature {
                runIDs.append(block.id)
                runMinX = min(runMinX, block.rect.minX)
                runMinY = min(runMinY, block.rect.minY)
                runMaxX = max(runMaxX, block.rect.maxX)
                runMaxY = max(runMaxY, block.rect.maxY)
            } else {
                flushRun()
                runIDs = [block.id]
                runMinX = block.rect.minX
                runMinY = block.rect.minY
                runMaxX = block.rect.maxX
                runMaxY = block.rect.maxY
                runIsGap = block.isGap
                runSignature = block.fillColorSignature
            }
        }
        flushRun()
        return commands
    }
}
