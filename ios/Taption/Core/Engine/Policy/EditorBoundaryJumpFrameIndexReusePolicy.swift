import Foundation

/// C-4: an edit-mode `<<` / `>>` boundary-jump settle rebuilt a whole-document
/// `FrameClockSegmentIndex` before it could name the landing subtitle. On a
/// 1000-row project that is an O(n) segment map plus the index's ordering pass,
/// executed inside the 240 Hz settle budget, for an index the timeline cache
/// already holds in memory.
///
/// The resident index may be reused only when it provably indexes exactly the
/// rows the settle would have re-indexed. The check is O(1) and fail-closed:
/// no cache, empty rows, a different row count, or a different head/tail row
/// identity or ordering all return `nil`, and the caller then rebuilds the
/// exact index it built before this optimization existed.
nonisolated enum EditorBoundaryJumpFrameIndexReusePolicy {
    /// Returns the resident index when it is positionally aligned with `rows`,
    /// otherwise `nil` (rebuild).
    static func residentIndex(
        _ index: FrameClockSegmentIndex?,
        matching rows: [SubtitleSegment]
    ) -> FrameClockSegmentIndex? {
        guard let index,
              let first = rows.first,
              let last = rows.last,
              index.segmentCount == rows.count,
              index.sortedOffset(id: first.id) == 0,
              index.sortedOffset(id: last.id) == rows.count - 1 else {
            return nil
        }
        return index
    }

    /// Log value naming which path produced the settle's index, so a device log
    /// can separate a reuse from a full rebuild without reading the elapsed
    /// number alone.
    static func measurementSource(reusedResidentIndex: Bool) -> String {
        reusedResidentIndex ? "resident_timeline_cache" : "rebuilt_full_document"
    }
}
