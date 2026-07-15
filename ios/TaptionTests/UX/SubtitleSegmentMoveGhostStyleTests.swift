import CoreGraphics
import Testing
@testable import Taption

struct SubtitleSegmentMoveGhostStyleTests {
    @Test func draggedGhostUsesOwnerConfirmedOpacity() {
        // Owner Phase 5 I5: dragged caption dims to 0.6 while it tracks the finger.
        #expect(SubtitleSegmentMoveGhostStyle.draggedOpacity == 0.6)
    }
}
