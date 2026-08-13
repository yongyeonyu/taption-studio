import Foundation

/// Immutable cache-hot index over an NLE timeline snapshot.
///
/// Already ordered input is consumed in one linear pass. Only genuinely
/// unordered input pays for sorting. Point lookup is `O(log n)` and ID lookup
/// is `O(1)` without touching app state or allocating on each query. Duplicate
/// clip identifiers fail closed to an empty index.
public struct NLETimelineIndex: Sendable {
    private let clipsByID: [String: NLETimelineClip]
    private let orderedVideoClips: [NLETimelineClip]
    private let maxEndFramePrefix: [Int]
    private let lastClipIDByEndFrame: [Int: String]
    private let timelineTotalFrames: Int

    public init(clips: [NLETimelineClip]) {
        var idMap: [String: NLETimelineClip] = [:]
        idMap.reserveCapacity(clips.count)
        var videoClips: [NLETimelineClip] = []
        videoClips.reserveCapacity(clips.count)
        var hasDuplicateIdentifier = false
        for clip in clips {
            if idMap.updateValue(clip, forKey: clip.id) != nil {
                hasDuplicateIdentifier = true
            }
            if clip.isVideo {
                videoClips.append(clip)
            }
        }
        guard !hasDuplicateIdentifier else {
            clipsByID = [:]
            orderedVideoClips = []
            maxEndFramePrefix = []
            lastClipIDByEndFrame = [:]
            timelineTotalFrames = 0
            return
        }
        clipsByID = idMap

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
        var runningMaximum = Int.min
        for clip in orderedVideoClips {
            runningMaximum = max(runningMaximum, clip.timelineEndFrame)
            prefix.append(runningMaximum)
            boundaryIDs[clip.timelineEndFrame] = clip.id
        }
        maxEndFramePrefix = prefix
        lastClipIDByEndFrame = boundaryIDs
        timelineTotalFrames = max(0, runningMaximum)
    }

    public var clipCount: Int { clipsByID.count }
    public var videoClipCount: Int { orderedVideoClips.count }
    public var totalFrames: Int { timelineTotalFrames }

    @inline(__always)
    public func clip(id: String) -> NLETimelineClip? {
        clipsByID[id]
    }

    public func videoClipID(at frame: Int) -> String? {
        if let index = pointQuery(at: frame).clipIndex {
            return orderedVideoClips[index].id
        }
        return lastClipIDByEndFrame[frame]
    }

    public func videoClip(at frame: Int) -> NLETimelineClip? {
        videoClipID(at: frame).flatMap { clipsByID[$0] }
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
