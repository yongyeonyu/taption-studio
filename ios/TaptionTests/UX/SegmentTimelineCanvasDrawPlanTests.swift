import CoreGraphics
import Foundation
import Testing

@testable import Taption

struct SegmentTimelineCanvasDrawPlanTests {
    @Test func fillPlanCullsBlocksOutsideVisibleWindow() {
        let outsideLeft = fillBlock(x: 0, width: 10)
        let inside = fillBlock(x: 150, width: 10)
        let straddleRight = fillBlock(x: 195, width: 10)
        let outsideRight = fillBlock(x: 300, width: 10)

        let commands = SegmentTimelineCanvasDrawPlan.fillCommands(
            blocks: [outsideLeft, inside, straddleRight, outsideRight],
            visibleMinX: 100,
            visibleMaxX: 200,
            coalesceBelowWidth: 0
        )

        #expect(commands.map(\.sourceIDs) == [[inside.id], [straddleRight.id]])
    }

    @Test func fillPlanDisablesCullingForDegenerateWindow() {
        let a = fillBlock(x: 0, width: 10)
        let b = fillBlock(x: 300, width: 10)

        // Empty/degenerate window (maxX <= minX) must not hide anything.
        let commands = SegmentTimelineCanvasDrawPlan.fillCommands(
            blocks: [a, b],
            visibleMinX: 0,
            visibleMaxX: 0,
            coalesceBelowWidth: 0
        )

        #expect(commands.map(\.sourceIDs) == [[a.id], [b.id]])
        #expect(SegmentTimelineCanvasDrawPlan.fillCommands(
            blocks: [],
            visibleMinX: 0,
            visibleMaxX: 100,
            coalesceBelowWidth: 5
        ).isEmpty)
    }

    @Test func fillPlanMergesAdjacentSameKindSameColorSubPixelRun() {
        let s1 = fillBlock(x: 0, width: 2, color: "sub")
        let s2 = fillBlock(x: 2, width: 2, color: "sub")
        let s3 = fillBlock(x: 4, width: 2, color: "sub")
        let wide = fillBlock(x: 6, width: 20, color: "sub")
        let otherColor = fillBlock(x: 26, width: 2, color: "other")
        let gap = fillBlock(x: 28, width: 2, isGap: true, color: "gap")

        let commands = SegmentTimelineCanvasDrawPlan.fillCommands(
            blocks: [s1, s2, s3, wide, otherColor, gap],
            visibleMinX: 0,
            visibleMaxX: 0, // culling disabled
            coalesceBelowWidth: 5
        )

        #expect(commands.count == 4)
        // Sub-pixel same-kind same-color run collapses to one true-union fill.
        #expect(commands[0].sourceIDs == [s1.id, s2.id, s3.id])
        #expect(commands[0].rect == CGRect(x: 0, y: 12, width: 6, height: 44))
        #expect(commands[0].isGap == false)
        #expect(commands[0].fillColorSignature == "sub")
        // Wide block passes through unmerged.
        #expect(commands[1].sourceIDs == [wide.id])
        // A color change and a kind change each break the run.
        #expect(commands[2].sourceIDs == [otherColor.id])
        #expect(commands[2].fillColorSignature == "other")
        #expect(commands[3].sourceIDs == [gap.id])
        #expect(commands[3].isGap == true)
    }

    @Test func fillPlanMergedRectSpansFullVerticalUnion() {
        // Differing y/height must union to the full vertical extent, not the
        // first block's height (the hardened true-union rect).
        let a = fillBlock(x: 0, width: 2, color: "u", y: 10, height: 20) // y 10...30
        let b = fillBlock(x: 2, width: 2, color: "u", y: 12, height: 24) // y 12...36

        let commands = SegmentTimelineCanvasDrawPlan.fillCommands(
            blocks: [a, b],
            visibleMinX: 0,
            visibleMaxX: 0,
            coalesceBelowWidth: 5
        )

        #expect(commands.count == 1)
        #expect(commands[0].rect == CGRect(x: 0, y: 10, width: 4, height: 26))
    }

    @Test func fillPlanDoesNotMergeSeparatedSameKindSameColorBlocks() {
        let left = fillBlock(x: 0, width: 2, color: "sub")
        let separated = fillBlock(x: 12, width: 2, color: "sub")

        let commands = SegmentTimelineCanvasDrawPlan.fillCommands(
            blocks: [left, separated],
            visibleMinX: 0,
            visibleMaxX: 0,
            coalesceBelowWidth: 5
        )

        #expect(commands.map(\.sourceIDs) == [[left.id], [separated.id]])
        #expect(commands.map(\.rect) == [left.rect, separated.rect])
    }

    @Test func fillPlanNonPositiveThresholdDisablesCoalescing() {
        let a = fillBlock(x: 0, width: 2, color: "sub")
        let b = fillBlock(x: 2, width: 2, color: "sub")

        let commands = SegmentTimelineCanvasDrawPlan.fillCommands(
            blocks: [a, b],
            visibleMinX: 0,
            visibleMaxX: 0,
            coalesceBelowWidth: 0
        )

        #expect(commands.map(\.sourceIDs) == [[a.id], [b.id]])
    }

    private func fillBlock(
        x: CGFloat,
        width: CGFloat,
        isGap: Bool = false,
        color: String = "fill",
        y: CGFloat = 12,
        height: CGFloat = 44
    ) -> SegmentTimelineCanvasDrawPlan.FillBlock {
        SegmentTimelineCanvasDrawPlan.FillBlock(
            id: UUID(),
            rect: CGRect(x: x, y: y, width: width, height: height),
            isGap: isGap,
            fillColorSignature: color
        )
    }
}
