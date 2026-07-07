import Testing
@testable import Taption

@Suite struct TimelineRenderChunkPlannerTests {

    @Test func emptyTimelineHasNoChunks() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 0, chunkSize: 30)
        #expect(planner.chunkCount == 0)
        #expect(planner.allChunks.isEmpty)
        #expect(planner.chunk(at: 0) == nil)
        #expect(planner.chunkIndex(forFrame: 0) == nil)
        #expect(planner.chunkIndices(invalidatedBy: 0...100).isEmpty)
    }

    @Test func evenlyDividedChunks() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 90, chunkSize: 30)
        #expect(planner.chunkCount == 3)
        #expect(planner.chunk(at: 0)?.range == 0..<30)
        #expect(planner.chunk(at: 1)?.range == 30..<60)
        #expect(planner.chunk(at: 2)?.range == 60..<90)
        #expect(planner.chunk(at: 3) == nil)
    }

    @Test func finalChunkIsClampedShorter() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 100, chunkSize: 30)
        #expect(planner.chunkCount == 4) // 30,30,30,10
        #expect(planner.chunk(at: 3)?.range == 90..<100)
        #expect(planner.allChunks.last?.range == 90..<100)
    }

    @Test func chunkSizeClampedToAtLeastOne() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 5, chunkSize: 0)
        #expect(planner.chunkSize == 1)
        #expect(planner.chunkCount == 5)
    }

    @Test func chunkIndexForFrame() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 100, chunkSize: 30)
        #expect(planner.chunkIndex(forFrame: 0) == 0)
        #expect(planner.chunkIndex(forFrame: 29) == 0)
        #expect(planner.chunkIndex(forFrame: 30) == 1)
        #expect(planner.chunkIndex(forFrame: 99) == 3)
        #expect(planner.chunkIndex(forFrame: 100) == nil) // out of range (half-open)
        #expect(planner.chunkIndex(forFrame: -1) == nil)
    }

    @Test func invalidationRangeMapsToContiguousChunks() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 100, chunkSize: 30)
        // Edit spanning chunk 1 and 2.
        #expect(planner.chunkIndices(invalidatedBy: 45...65) == [1, 2])
        // Edit fully inside chunk 0.
        #expect(planner.chunkIndices(invalidatedBy: 5...10) == [0])
        // Edit at the very end.
        #expect(planner.chunkIndices(invalidatedBy: 95...200) == [3]) // clamped to totalFrames-1
        // Edit fully below the timeline.
        #expect(planner.chunkIndices(invalidatedBy: (-10)...(-1)).isEmpty)
    }

    @Test func invalidationClampsNegativeLowerBound() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 100, chunkSize: 30)
        #expect(planner.chunkIndices(invalidatedBy: -5...35) == [0, 1])
    }

    @Test func chunksCoverEveryFrameExactlyOnce() {
        let planner = TimelineRenderChunkPlanner(totalFrames: 137, chunkSize: 25)
        var covered: [Int] = []
        for chunk in planner.allChunks {
            covered.append(contentsOf: chunk.range)
        }
        #expect(covered == Array(0..<137)) // contiguous, no gaps or overlaps
        // Every frame's chunkIndex agrees with the chunk that contains it.
        for frame in 0..<137 {
            let idx = planner.chunkIndex(forFrame: frame)
            #expect(idx != nil)
            #expect(planner.chunk(at: idx!)!.range.contains(frame))
        }
    }
}
