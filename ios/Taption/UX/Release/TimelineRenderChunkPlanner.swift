import Foundation

/// Pure, deterministic frame-range chunk planner for background pre-render and
/// sharded export (perf-technique research F3 / F4 / N7).
///
/// Splits a `[0, totalFrames)` timeline into fixed-size frame chunks so that:
///
/// - **Chunked pre-render (F3, Kdenlive-style):** expensive per-frame work
///   (subtitle burn-in, effect composite) is rendered per chunk in the background
///   and cached; a chunk carries a red→yellow→green readiness independent of the
///   rest of the timeline.
/// - **Time-range-scoped invalidation (cross-cutting principle):** an edit
///   touching a frame range invalidates only the chunk indices that range
///   intersects (`chunkIndices(invalidatedBy:)`), never the whole timeline.
/// - **Sharded export (N7, CapCut-style):** because every chunk is a pure
///   function of its frame range, independent chunks can be rendered/encoded in
///   parallel across encoder sessions and stitched — the payoff of a deterministic
///   frame-number render clock (F4).
///
/// `nonisolated`, immutable, side-effect-free: build once from `(totalFrames,
/// chunkSize)`; all queries are pure integer math with no allocation beyond the
/// returned index arrays.
nonisolated struct TimelineRenderChunkPlanner: Equatable, Sendable {
    let totalFrames: Int
    /// Frames per chunk (clamped to `>= 1`).
    let chunkSize: Int

    /// A half-open `[start, end)` frame chunk tagged with its stable index.
    nonisolated struct Chunk: Equatable, Sendable {
        let index: Int
        let range: Range<Int>
    }

    init(totalFrames: Int, chunkSize: Int) {
        self.totalFrames = max(0, totalFrames)
        self.chunkSize = max(1, chunkSize)
    }

    /// Number of chunks covering the timeline (0 when empty).
    var chunkCount: Int {
        guard totalFrames > 0 else { return 0 }
        // Overflow-safe ceiling division (avoids the `totalFrames + chunkSize - 1`
        // addition trapping at frame counts near `Int.max`).
        return totalFrames / chunkSize + (totalFrames % chunkSize == 0 ? 0 : 1)
    }

    /// The chunk at `index`, or `nil` when out of range. The final chunk is
    /// clamped to `totalFrames` (it may be shorter than `chunkSize`).
    func chunk(at index: Int) -> Chunk? {
        guard index >= 0, index < chunkCount else { return nil }
        let start = index * chunkSize
        let end = min(start + chunkSize, totalFrames)
        return Chunk(index: index, range: start..<end)
    }

    /// Every chunk in ascending index order.
    var allChunks: [Chunk] {
        (0..<chunkCount).compactMap { chunk(at: $0) }
    }

    /// The index of the chunk containing `frame`, or `nil` when out of range.
    func chunkIndex(forFrame frame: Int) -> Int? {
        guard frame >= 0, frame < totalFrames else { return nil }
        return frame / chunkSize
    }

    /// The chunk indices whose frame range intersects the inclusive
    /// `range` — the set an edit touching that range must invalidate. Returns
    /// ascending, contiguous indices (empty when `range` misses the timeline).
    func chunkIndices(invalidatedBy range: ClosedRange<Int>) -> [Int] {
        guard totalFrames > 0 else { return [] }
        let lower = max(0, range.lowerBound)
        let upper = min(totalFrames - 1, range.upperBound)
        guard lower <= upper else { return [] }
        return Array((lower / chunkSize)...(upper / chunkSize))
    }
}
