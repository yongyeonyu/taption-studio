import CoreGraphics
import Foundation
import Testing

@testable import Taption

struct SegmentTimelineTextFocusLODPolicyTests {
    typealias Policy = SegmentTimelineTextFocusLODPolicy

    @Test func focusLODEngagesOnlyAboveDensityThreshold() {
        #expect(Policy.isActive(visibleBlockCount: 40, activationBlockCount: 32))
        #expect(Policy.isActive(visibleBlockCount: 32, activationBlockCount: 32))
        #expect(!Policy.isActive(visibleBlockCount: 10, activationBlockCount: 32))
        #expect(!Policy.isActive(visibleBlockCount: 40, activationBlockCount: 0))
    }

    @Test func focusWindowIntersectsFrameRangeHalfOpen() {
        // Window around frame 200 with half-span 60 → [140, 260].
        #expect(Policy.isWithinFocusWindow(lowerFrame: 150, upperFrame: 180, currentFrame: 200, halfSpanFrames: 60))
        // Fully left of the window.
        #expect(!Policy.isWithinFocusWindow(lowerFrame: 100, upperFrame: 130, currentFrame: 200, halfSpanFrames: 60))
        // Half-open upper edge: a block ending exactly at windowLower does not intersect.
        #expect(!Policy.isWithinFocusWindow(lowerFrame: 80, upperFrame: 140, currentFrame: 200, halfSpanFrames: 60))
        // A block starting exactly at windowUpper still intersects (inclusive lower bound).
        #expect(Policy.isWithinFocusWindow(lowerFrame: 260, upperFrame: 300, currentFrame: 200, halfSpanFrames: 60))
    }

    @Test func rendersTextGatesOnLegibilityThenFocus() {
        // Illegible blocks never render text.
        #expect(!Policy.rendersText(
            isFocusLODActive: false, blockWidth: 4, minTextWidth: 10, isFocused: true, withinFocusWindow: true
        ))
        // Inactive focus-LOD: every legible block renders text regardless of window.
        #expect(Policy.rendersText(
            isFocusLODActive: false, blockWidth: 40, minTextWidth: 10, isFocused: false, withinFocusWindow: false
        ))
        // Active: focused legible block renders text even outside the window.
        #expect(Policy.rendersText(
            isFocusLODActive: true, blockWidth: 40, minTextWidth: 10, isFocused: true, withinFocusWindow: false
        ))
        // Active: in-window legible block renders text.
        #expect(Policy.rendersText(
            isFocusLODActive: true, blockWidth: 40, minTextWidth: 10, isFocused: false, withinFocusWindow: true
        ))
        // Active: legible but neither focused nor in-window drops to fill-only.
        #expect(!Policy.rendersText(
            isFocusLODActive: true, blockWidth: 40, minTextWidth: 10, isFocused: false, withinFocusWindow: false
        ))
    }

    @Test func rendersTextFailsOpenForInvalidMinimumWidthThreshold() {
        #expect(Policy.rendersText(
            isFocusLODActive: false,
            blockWidth: 4,
            minTextWidth: .nan,
            isFocused: false,
            withinFocusWindow: false
        ))
        #expect(Policy.rendersText(
            isFocusLODActive: false,
            blockWidth: 4,
            minTextWidth: -.infinity,
            isFocused: false,
            withinFocusWindow: false
        ))
        #expect(!Policy.rendersText(
            isFocusLODActive: false,
            blockWidth: .nan,
            minTextWidth: 0,
            isFocused: true,
            withinFocusWindow: true
        ))
    }

    @Test func textRenderingIDsKeepsFocusRegionWhenDense() {
        let inWindow = block(lower: 280, upper: 310, width: 40)
        let outNotFocused = block(lower: 0, upper: 30, width: 40)
        let outFocused = block(lower: 1_000, upper: 1_030, width: 40)
        let inWindowIllegible = block(lower: 290, upper: 320, width: 4)

        let ids = Policy.textRenderingIDs(
            blocks: [inWindow, outNotFocused, outFocused, inWindowIllegible],
            currentFrame: 300,
            focusHalfSpanFrames: 30, // window [270, 330]
            minTextWidth: 10,
            focusedIDs: [outFocused.id],
            activationBlockCount: 3
        )

        #expect(ids == [inWindow.id, outFocused.id])
    }

    @Test func textRenderingIDsKeepsAllLegibleBlocksWhenNotDense() {
        // Below the activation count, focus-LOD is inactive: both legible
        // out-of-window blocks keep their text.
        let a = block(lower: 0, upper: 30, width: 40)
        let b = block(lower: 1_000, upper: 1_030, width: 40)

        let ids = Policy.textRenderingIDs(
            blocks: [a, b],
            currentFrame: 500,
            focusHalfSpanFrames: 30,
            minTextWidth: 10,
            focusedIDs: [],
            activationBlockCount: 3
        )

        #expect(ids == [a.id, b.id])
    }

    private func block(
        lower: Int,
        upper: Int,
        width: CGFloat
    ) -> SegmentTimelineTextFocusLODPolicy.Block {
        SegmentTimelineTextFocusLODPolicy.Block(
            id: UUID(),
            lowerFrame: lower,
            upperFrame: upper,
            width: width
        )
    }
}
