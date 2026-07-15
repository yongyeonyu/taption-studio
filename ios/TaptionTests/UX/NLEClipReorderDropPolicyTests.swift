import Foundation
import Testing
@testable import Taption

struct NLEClipReorderDropPolicyTests {
    private let blocks = [
        NLEClipReorderDropPolicy.Block(id: "a", startFrame: 0, endFrame: 30),
        NLEClipReorderDropPolicy.Block(id: "b", startFrame: 30, endFrame: 60),
        NLEClipReorderDropPolicy.Block(id: "c", startFrame: 60, endFrame: 90)
    ]

    @Test func draggingFirstClipAdvancesPastEachNeighbourMidpoint() {
        // Others (excluding "a") are b (mid 45) and c (mid 75).
        #expect(NLEClipReorderDropPolicy.dropIndex(fingerFrame: 10, orderedBlocks: blocks, draggingClipID: "a") == 0)
        #expect(NLEClipReorderDropPolicy.dropIndex(fingerFrame: 50, orderedBlocks: blocks, draggingClipID: "a") == 1)
        #expect(NLEClipReorderDropPolicy.dropIndex(fingerFrame: 80, orderedBlocks: blocks, draggingClipID: "a") == 2)
    }

    @Test func draggingMiddleClipMeasuresAgainstRemainingNeighbours() {
        // Others (excluding "b") are a (mid 15) and c (mid 75).
        #expect(NLEClipReorderDropPolicy.dropIndex(fingerFrame: 5, orderedBlocks: blocks, draggingClipID: "b") == 0)
        #expect(NLEClipReorderDropPolicy.dropIndex(fingerFrame: 20, orderedBlocks: blocks, draggingClipID: "b") == 1)
        #expect(NLEClipReorderDropPolicy.dropIndex(fingerFrame: 80, orderedBlocks: blocks, draggingClipID: "b") == 2)
    }

    @Test func currentIndexReflectsTimelineOrder() {
        #expect(NLEClipReorderDropPolicy.currentIndex(orderedBlocks: blocks, draggingClipID: "a") == 0)
        #expect(NLEClipReorderDropPolicy.currentIndex(orderedBlocks: blocks, draggingClipID: "b") == 1)
        #expect(NLEClipReorderDropPolicy.currentIndex(orderedBlocks: blocks, draggingClipID: "c") == 2)
        #expect(NLEClipReorderDropPolicy.currentIndex(orderedBlocks: blocks, draggingClipID: "missing") == nil)
    }

    @Test func unsortedInputIsOrderedByStartFrameBeforeMeasuring() {
        let shuffled = [blocks[2], blocks[0], blocks[1]]
        #expect(NLEClipReorderDropPolicy.dropIndex(fingerFrame: 50, orderedBlocks: shuffled, draggingClipID: "a") == 1)
        #expect(NLEClipReorderDropPolicy.currentIndex(orderedBlocks: shuffled, draggingClipID: "c") == 2)
    }
}
