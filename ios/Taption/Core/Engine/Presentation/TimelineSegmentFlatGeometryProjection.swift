import CoreGraphics
import Foundation

/// Subtitle frame data is prepared once at document cadence, then only the
/// current visible-window indices are projected for an input/display sample.
/// The retained Core Animation scene still applies only changed nodes.
///
/// ## Why flat arrays
///
/// The previous producer walked `[TimelineSnapshot.Segment]`. Every element of
/// that array carries a `UUID` and a `String`, so a projection pass paid ARC
/// retain/release traffic and 56-byte struct copies for values it never used —
/// the projection needs exactly two `Int` frames per segment. A parallel
/// `Int32` buffer removes the object traversal entirely: the hot loop reads two
/// contiguous POD arrays and writes two contiguous `CGFloat` arrays.
///
/// ## Bit-identity
///
/// `TimelineSegmentVectorSurfacePlan.Projection.geometry(startFrame:endFrame:)`
/// and this bulk pass call the SAME scalar routine, `Projection.edgeX(...)`, in
/// the same order, so the two paths cannot drift by construction.
/// `TimelineSegmentFlatGeometryProjectionTests` additionally proves equality
/// over randomized documents, including inverted, negative and past-the-end
/// frame pairs.
///
/// vDSP is deliberately NOT used: it would require `Float` (or a separate
/// `Double` staging buffer plus a conversion), and a different arithmetic width
/// cannot be bit-identical to the shipped `CGFloat` path. Correctness outranks
/// the vector unit here, and the measured scalar cost is already microseconds
/// for 1,000 segments.
///
/// ## Visible-window projection
///
/// The exact frame columns cover every segment, so a binary search can select
/// any viewport without rebuilding the document. Screen-space columns are
/// projected only for that selected range. This keeps drag, scrub, playback
/// and pinch work O(visible) while preserving exact frame arithmetic.
nonisolated struct TimelineSegmentFlatGeometryBuffer: Sendable {
    /// Document revision the frame columns were built from.
    private(set) var documentVersion: UInt64
    /// Start frame per segment, in `orderedForVisibility` order.
    private(set) var startFrames: [Int32]
    /// End frame per segment, in the same order.
    private(set) var endFrames: [Int32]
    /// Gap flag per segment, in the same order. Held as a POD column so the
    /// per-input scan never has to load a `Segment` (and its `String`) just to
    /// answer "is this a gap".
    private(set) var isGapFlags: [Bool]
    /// Projected left edge in viewport coordinates. Valid after `project`.
    private(set) var minX: [CGFloat]
    /// Projected right edge in viewport coordinates. Valid after `project`.
    private(set) var maxX: [CGFloat]

    var count: Int { startFrames.count }

    init() {
        documentVersion = 0
        startFrames = []
        endFrames = []
        isGapFlags = []
        minX = []
        maxX = []
    }

    /// Rebuilds the frame columns from an ordered snapshot. Document cadence
    /// only — never called from a drag/playback/pinch input.
    mutating func rebuild(
        segments: [TimelineSnapshot.Segment],
        documentVersion: UInt64
    ) {
        self.documentVersion = documentVersion
        let count = segments.count
        startFrames.removeAll(keepingCapacity: true)
        endFrames.removeAll(keepingCapacity: true)
        isGapFlags.removeAll(keepingCapacity: true)
        startFrames.reserveCapacity(count)
        endFrames.reserveCapacity(count)
        isGapFlags.reserveCapacity(count)
        for segment in segments {
            startFrames.append(Self.clampedInt32(segment.startFrame))
            endFrames.append(Self.clampedInt32(segment.endFrame))
            isGapFlags.append(segment.isGap)
        }
        minX = [CGFloat](repeating: 0, count: count)
        maxX = [CGFloat](repeating: 0, count: count)
    }

    /// Replaces one proven document-cadence span while preserving every
    /// untouched POD column. The retained subtitle surface uses this for
    /// split/merge/overwrite commits whose producer supplied an exact range.
    mutating func replaceSubrange(
        _ range: Range<Int>,
        with segments: ArraySlice<TimelineSnapshot.Segment>,
        documentVersion: UInt64
    ) -> Bool {
        guard range.lowerBound >= 0,
              range.upperBound <= count else {
            return false
        }
        let starts = segments.map { Self.clampedInt32($0.startFrame) }
        let ends = segments.map { Self.clampedInt32($0.endFrame) }
        let gaps = segments.map(\.isGap)
        let projected = [CGFloat](repeating: 0, count: segments.count)
        startFrames.replaceSubrange(range, with: starts)
        endFrames.replaceSubrange(range, with: ends)
        isGapFlags.replaceSubrange(range, with: gaps)
        minX.replaceSubrange(range, with: projected)
        maxX.replaceSubrange(range, with: projected)
        self.documentVersion = documentVersion
        return true
    }

    /// Whether these columns still describe `segments`.
    ///
    /// Fail-closed alignment check for the render path: a buffer that does not
    /// describe the current ordering must be rebuilt, never consumed. Silently
    /// projecting a mismatched index would move a subtitle, and silently
    /// returning "not visible" would erase one — both are functional failures.
    func describes(segmentCount: Int, documentVersion: UInt64) -> Bool {
        self.documentVersion == documentVersion
            && startFrames.count == segmentCount
            && endFrames.count == segmentCount
            && isGapFlags.count == segmentCount
            && minX.count == segmentCount
            && maxX.count == segmentCount
    }

    func startFrame(at index: Int) -> Int {
        guard index >= 0, index < startFrames.count else { return 0 }
        return Int(startFrames[index])
    }

    func endFrame(at index: Int) -> Int {
        guard index >= 0, index < endFrames.count else { return 0 }
        return Int(endFrames[index])
    }

    func isGap(at index: Int) -> Bool {
        guard index >= 0, index < isGapFlags.count else { return false }
        return isGapFlags[index]
    }

    /// O(1) live-preview override. The caller restores the canonical range
    /// before applying the next packet; document version and ordering remain
    /// untouched. This must never grow into a snapshot rebuild on the input
    /// path.
    mutating func updateFrameRange(
        at index: Int,
        startFrame: Int,
        endFrame: Int
    ) {
        guard index >= 0,
              index < startFrames.count,
              index < endFrames.count else {
            return
        }
        startFrames[index] = Self.clampedInt32(startFrame)
        endFrames[index] = Self.clampedInt32(endFrame)
    }

    /// One whole-document projection pass. Writes `minX`/`maxX` for every
    /// segment; allocates nothing.
    mutating func project(
        using projection: TimelineSegmentVectorSurfacePlan.Projection
    ) {
        guard !startFrames.isEmpty else { return }
        project(indices: 0...(startFrames.count - 1), using: projection)
    }

    /// Projects only the prepared indices needed by the current viewport.
    /// The range is clamped fail-closed to the backing columns and allocates
    /// nothing. Callers must only read geometry for indices included here.
    mutating func project(
        indices requestedIndices: ClosedRange<Int>?,
        using projection: TimelineSegmentVectorSurfacePlan.Projection
    ) {
        let count = startFrames.count
        guard count > 0, let requestedIndices else { return }
        if minX.count != count { minX = [CGFloat](repeating: 0, count: count) }
        if maxX.count != count { maxX = [CGFloat](repeating: 0, count: count) }
        let lowerBound = max(0, requestedIndices.lowerBound)
        let upperBound = min(count - 1, requestedIndices.upperBound)
        guard lowerBound <= upperBound else { return }
        startFrames.withUnsafeBufferPointer { starts in
            endFrames.withUnsafeBufferPointer { ends in
                minX.withUnsafeMutableBufferPointer { lefts in
                    maxX.withUnsafeMutableBufferPointer { rights in
                        for index in lowerBound...upperBound {
                            let edges = projection.edgeX(
                                startFrame: Int(starts[index]),
                                endFrame: Int(ends[index])
                            )
                            lefts[index] = edges.minimumX
                            rights[index] = edges.maximumX
                        }
                    }
                }
            }
        }
    }

    /// Binary-searches live temporal order without permuting the canonical POD
    /// columns. `rowOffsets` must be a validated permutation of `0..<count`
    /// whose referenced frame starts are nondecreasing.
    func visiblePresentationPositionRange(
        rowOffsets: [Int],
        prefixMaximumEndFrames: [Int],
        frameRange: ClosedRange<Int>
    ) -> ClosedRange<Int>? {
        guard !rowOffsets.isEmpty,
              rowOffsets.count == count,
              prefixMaximumEndFrames.count == count else {
            return nil
        }
        let lowerFrame = min(frameRange.lowerBound, frameRange.upperBound)
        let upperFrame = max(frameRange.lowerBound, frameRange.upperBound)

        @inline(__always)
        func normalizedStartFrame(at position: Int) -> Int? {
            guard rowOffsets.indices.contains(position) else { return nil }
            let rowOffset = rowOffsets[position]
            guard startFrames.indices.contains(rowOffset),
                  endFrames.indices.contains(rowOffset) else {
                return nil
            }
            return min(Int(startFrames[rowOffset]), Int(endFrames[rowOffset]))
        }

        // First position whose prefix contains any interval ending at or after
        // the lower frame. Unlike a backward neighbor walk, this cannot miss a
        // long interval separated from the viewport by shorter expired rows.
        var low = 0
        var high = prefixMaximumEndFrames.count
        while low < high {
            let middle = (low + high) / 2
            if prefixMaximumEndFrames[middle] >= lowerFrame {
                high = middle
            } else {
                low = middle + 1
            }
        }
        let startPosition = low
        guard startPosition < rowOffsets.count else { return nil }

        low = startPosition
        high = rowOffsets.count
        while low < high {
            let middle = (low + high) / 2
            guard let startFrame = normalizedStartFrame(at: middle) else {
                return nil
            }
            if startFrame > upperFrame {
                high = middle
            } else {
                low = middle + 1
            }
        }
        let endPosition = min(rowOffsets.count - 1, low - 1)
        guard endPosition >= startPosition else { return nil }
        return startPosition...endPosition
    }

    /// Projects a live-order position window into the canonical backing
    /// columns. This remains O(visible) and allocates no reordered geometry.
    mutating func project(
        rowOffsets: [Int],
        positions requestedPositions: ClosedRange<Int>?,
        using projection: TimelineSegmentVectorSurfacePlan.Projection
    ) {
        let count = startFrames.count
        guard count > 0,
              rowOffsets.count == count,
              let requestedPositions else {
            return
        }
        if minX.count != count { minX = [CGFloat](repeating: 0, count: count) }
        if maxX.count != count { maxX = [CGFloat](repeating: 0, count: count) }
        let lowerBound = max(0, requestedPositions.lowerBound)
        let upperBound = min(rowOffsets.count - 1, requestedPositions.upperBound)
        guard lowerBound <= upperBound else { return }
        startFrames.withUnsafeBufferPointer { starts in
            endFrames.withUnsafeBufferPointer { ends in
                minX.withUnsafeMutableBufferPointer { lefts in
                    maxX.withUnsafeMutableBufferPointer { rights in
                        for position in lowerBound...upperBound {
                            let index = rowOffsets[position]
                            guard index >= 0, index < count else { continue }
                            let edges = projection.edgeX(
                                startFrame: Int(starts[index]),
                                endFrame: Int(ends[index])
                            )
                            lefts[index] = edges.minimumX
                            rights[index] = edges.maximumX
                        }
                    }
                }
            }
        }
    }

    /// Geometry of one already-projected segment, in the exact shape the
    /// retained node applies.
    func geometry(
        at index: Int,
        projection: TimelineSegmentVectorSurfacePlan.Projection
    ) -> TimelineSegmentVectorSurfacePlan.Geometry {
        guard index >= 0, index < minX.count else {
            return TimelineSegmentVectorSurfacePlan.Geometry(
                screenRect: .zero,
                isVisible: false
            )
        }
        return projection.geometry(
            minimumX: minX[index],
            maximumX: maxX[index]
        )
    }

    /// Unclamped projected width for visual LOD. Visible geometry preserves a
    /// one-point minimum so tiny segments remain hittable, but feeding that
    /// widened rect back into LOD prevents the final filled-area transition on
    /// Retina displays. Paint density must use the exact projected edges.
    func projectedWidth(at index: Int) -> CGFloat {
        guard index >= 0,
              index < minX.count,
              index < maxX.count else {
            return 0
        }
        return max(0, maxX[index] - minX[index])
    }

    private static func clampedInt32(_ value: Int) -> Int32 {
        Int32(min(Int(Int32.max), max(Int(Int32.min), value)))
    }
}
