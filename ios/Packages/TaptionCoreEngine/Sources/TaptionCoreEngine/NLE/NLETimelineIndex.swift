import Foundation

/// Immutable cache-hot index over an NLE timeline snapshot.
///
/// Already ordered input is consumed in one linear pass. Only genuinely
/// unordered input pays for sorting. Point lookup is `O(log n)` and ID lookup
/// is `O(1)` without touching app state or allocating on each query. Duplicate
/// clip identifiers fail closed to an empty index.
///
/// Deleted clips (FEAT-027) are indexed but not visible. A tombstone occupies
/// frames and must keep doing so — the timeline's length includes its hole — yet
/// no frame inside that hole belongs to footage. So:
///
/// - `clip(id:)` still returns a tombstone, because restoring it needs the value.
/// - `videoClip(at:)` / `videoClipID(at:)` never return one, and answer `nil`
///   inside its hole.
/// - `totalFrames` is measured over every clip, tombstone included, so deleting
///   the last clip does not shorten the timeline.
/// - `videoClipCount` still counts every video clip; `visibleVideoClipCount`
///   counts the ones that are not tombstones.
public struct NLETimelineIndex: Sendable {
    private let sourceClips: [NLETimelineClip]
    private let offsetByID: [String: Int]
    /// Visible video clips only, in timeline order. Tombstones are excluded here
    /// rather than filtered per query, so the binary search below needs no
    /// skip-the-tombstone special case.
    private let orderedVideoClips: [NLETimelineClip]
    private let maxEndFramePrefix: [Int]
    private let lastClipIDByEndFrame: [Int: String]
    private let timelineTotalFrames: Int
    private let allVideoClipCount: Int
    /// Merged, sorted frame ranges covered by tombstones. Used only to veto the
    /// boundary fallback: without it, the first frame of a hole would report the
    /// clip that ends there, which is exactly the "a tombstone is footage"
    /// reading this index exists to prevent.
    private let deletedFrameRanges: [Range<Int>]

    public init(clips: [NLETimelineClip]) {
        var idMap: [String: Int] = [:]
        idMap.reserveCapacity(clips.count)
        var hasDuplicateIdentifier = false
        var allVideoCount = 0
        var deletedRanges: [Range<Int>] = []
        var maximumEnd = 0
        var allVisibleVideo = true
        for (offset, clip) in clips.enumerated() {
            if idMap.updateValue(offset, forKey: clip.id) != nil {
                hasDuplicateIdentifier = true
            }
            guard clip.isVideo else {
                allVisibleVideo = false
                continue
            }
            allVideoCount += 1
            // The extent is measured before the visibility filter: a hole keeps
            // its frames, so the timeline does not shrink when the last clip is
            // deleted.
            maximumEnd = max(maximumEnd, clip.timelineEndFrame)
            if clip.isDeleted {
                allVisibleVideo = false
                if clip.timelineEndFrame > clip.timelineStartFrame {
                    deletedRanges.append(clip.timelineStartFrame..<clip.timelineEndFrame)
                }
            }
        }
        guard !hasDuplicateIdentifier else {
            sourceClips = []
            offsetByID = [:]
            orderedVideoClips = []
            maxEndFramePrefix = []
            lastClipIDByEndFrame = [:]
            timelineTotalFrames = 0
            allVideoClipCount = 0
            deletedFrameRanges = []
            return
        }
        sourceClips = clips
        offsetByID = idMap
        allVideoClipCount = allVideoCount
        deletedFrameRanges = Self.merge(deletedRanges)

        // Ordered all-video inputs share the source storage. Mixed projects
        // still keep audio and deleted records available through clip(id:).
        let videoClips = allVisibleVideo ? clips : clips.filter { $0.isVideo && !$0.isDeleted }
        if Self.isIndexOrdered(videoClips) {
            orderedVideoClips = videoClips
        } else {
            // Preserve the legacy synchronized-clip winner when two intervals
            // have the exact same span: their input order is the final tie
            // breaker. Swift's sort is not documented as stable, so carry the
            // original ordinal explicitly only on the unordered slow path.
            orderedVideoClips = videoClips.enumerated().sorted { lhs, rhs in
                if Self.indexOrder(lhs.element, rhs.element) { return true }
                if Self.indexOrder(rhs.element, lhs.element) { return false }
                return lhs.offset < rhs.offset
            }.map(\.element)
        }

        var prefix: [Int] = []
        prefix.reserveCapacity(orderedVideoClips.count)
        var boundaryIDs: [Int: String] = [:]
        boundaryIDs.reserveCapacity(orderedVideoClips.count)
        for clip in orderedVideoClips {
            prefix.append(max(prefix.last ?? Int.min, clip.timelineEndFrame))
            boundaryIDs[clip.timelineEndFrame] = clip.id
        }
        maxEndFramePrefix = prefix
        lastClipIDByEndFrame = boundaryIDs
        timelineTotalFrames = max(0, maximumEnd)
    }

    public var clipCount: Int { offsetByID.count }
    /// Every video clip, tombstones included.
    public var videoClipCount: Int { allVideoClipCount }
    /// Video clips that are not tombstones.
    public var visibleVideoClipCount: Int { orderedVideoClips.count }
    /// Full timeline extent, measured over tombstones too.
    public var totalFrames: Int { timelineTotalFrames }

    @inline(__always)
    public func clip(id: String) -> NLETimelineClip? {
        offsetByID[id].map { sourceClips[$0] }
    }

    public func videoClipID(at frame: Int) -> String? {
        if let index = pointQuery(at: frame).clipIndex {
            return orderedVideoClips[index].id
        }
        // The frame may be the exclusive end of a visible clip, which the legacy
        // boundary rule answers with that clip. Inside a hole it must not: that
        // frame is the deleted clip's, and reporting the previous clip there is
        // how a tombstone starts looking like footage.
        guard !isInsideDeletedRange(frame) else { return nil }
        return lastClipIDByEndFrame[frame]
    }

    public func videoClip(at frame: Int) -> NLETimelineClip? {
        videoClipID(at: frame).flatMap { clip(id: $0) }
    }

    private func isInsideDeletedRange(_ frame: Int) -> Bool {
        guard !deletedFrameRanges.isEmpty else { return false }
        var low = 0
        var high = deletedFrameRanges.count
        while low < high {
            let middle = low + (high - low) / 2
            if deletedFrameRanges[middle].lowerBound <= frame {
                low = middle + 1
            } else {
                high = middle
            }
        }
        let candidate = low - 1
        guard candidate >= 0 else { return false }
        return deletedFrameRanges[candidate].contains(frame)
    }

    /// Sorts and merges adjacent or overlapping ranges so the membership test
    /// above needs one probe, not one per tombstone.
    private static func merge(_ ranges: [Range<Int>]) -> [Range<Int>] {
        guard ranges.count > 1 else { return ranges }
        let sorted = ranges.sorted { $0.lowerBound < $1.lowerBound }
        var merged: [Range<Int>] = []
        merged.reserveCapacity(sorted.count)
        for range in sorted {
            if let last = merged.last, range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    private struct PointQuery {
        let clipIndex: Int?
        let probeCount: Int
    }

    private func pointQuery(at frame: Int) -> PointQuery {
        guard !orderedVideoClips.isEmpty else {
            return PointQuery(clipIndex: nil, probeCount: 0)
        }

        var low = 0
        var high = orderedVideoClips.count
        var probeCount = 0
        while low < high {
            probeCount += 1
            let middle = low + (high - low) / 2
            if orderedVideoClips[middle].timelineStartFrame <= frame {
                low = middle + 1
            } else {
                high = middle
            }
        }
        let lastStartedIndex = low - 1
        guard lastStartedIndex >= 0,
              maxEndFramePrefix[lastStartedIndex] > frame else {
            return PointQuery(clipIndex: nil, probeCount: probeCount)
        }

        low = 0
        high = lastStartedIndex + 1
        while low < high {
            probeCount += 1
            let middle = low + (high - low) / 2
            if maxEndFramePrefix[middle] > frame {
                high = middle
            } else {
                low = middle + 1
            }
        }
        return PointQuery(clipIndex: low, probeCount: probeCount)
    }

    func pointQueryProbeCount(at frame: Int) -> Int {
        pointQuery(at: frame).probeCount
    }

    private static func isIndexOrdered(_ clips: [NLETimelineClip]) -> Bool {
        clips.indices.dropFirst().allSatisfy { index in
            !indexOrder(clips[index], clips[index - 1])
        }
    }

    private static func indexOrder(_ lhs: NLETimelineClip, _ rhs: NLETimelineClip) -> Bool {
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        return lhs.timelineEndFrame < rhs.timelineEndFrame
    }

    static func timelineOrder(_ lhs: NLETimelineClip, _ rhs: NLETimelineClip) -> Bool {
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.timelineEndFrame != rhs.timelineEndFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.id < rhs.id
    }
}
