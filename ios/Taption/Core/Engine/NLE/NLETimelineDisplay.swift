import Foundation
import FinalierProjectFormatKit

/// The drawn timeline: the project's own timeline with deleted footage closed up.
///
/// FEAT-027 keeps a deleted clip in the project at its original frames, so the
/// project timeline has holes. The editor must not show those holes as empty
/// width — a delete has to look like a delete — so every drawing position goes
/// through this type first. It answers two questions: how many frames are drawn,
/// and where a full-timeline frame lands on the drawn timeline.
///
/// The seconds arithmetic is not implemented here. `FinalierTimelineMapping` owns
/// it, because "both apps use the same algorithm" is only true if there is one
/// implementation. This type converts frames to seconds, asks the kit, and
/// converts back.
///
/// What is compressed is exactly the deleted spans, not the space between clips.
/// This editor already allows a gap between two visible clips, and a gap is not a
/// delete: it keeps its width. Compressing the complement of the clips instead
/// would silently close those gaps too and change projects that have no deletes.
nonisolated struct NLETimelineDisplay: Equatable, Sendable {
    /// Full extent of the project timeline in frames, holes included. Matches
    /// `timelineTotalFrames`.
    let timelineFrameCount: Int
    /// Extent of the drawn timeline in frames. Equals `timelineFrameCount` when
    /// nothing is deleted.
    let displayFrameCount: Int
    /// The deleted stretches, in frames, merged and clamped to the timeline.
    let deletedFrameRanges: [Range<Int>]

    private let mapping: FinalierTimelineMapping
    private let fps: Double
    /// `kept: []` is how `FinalierTimelineMapping` says "nothing is removed", so
    /// a project whose every clip is deleted cannot be expressed through `kept`
    /// at all. That case is handled explicitly rather than by handing the kit an
    /// empty list and getting an identity mapping back.
    private let isEverythingDeleted: Bool

    nonisolated init(clips: [AISSProjectMappedClip], fps: Double) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let total = clips.reduce(0) { max($0, $1.timelineEndFrame) }
        let deleted = Self.mergedDeletedRanges(
            in: clips,
            clampedTo: max(0, total)
        )
        let totalSeconds = FrameClockSync.time(for: max(0, total), fps: normalizedFPS)
        let everythingDeleted = !deleted.isEmpty && deleted.count == 1
            && deleted[0].lowerBound == 0
            && deleted[0].upperBound >= total

        self.fps = normalizedFPS
        self.timelineFrameCount = max(0, total)
        self.deletedFrameRanges = deleted
        self.isEverythingDeleted = everythingDeleted

        if deleted.isEmpty || everythingDeleted {
            // `whole` is also what an all-deleted project gets: there is no kept
            // footage, so there is nothing for the kit to place, and
            // `isEverythingDeleted` short-circuits every query instead.
            self.mapping = .whole(totalSeconds)
        } else {
            self.mapping = FinalierTimelineMapping(
                kept: Self.keptSeconds(from: deleted, total: total, fps: normalizedFPS),
                total: totalSeconds
            )
        }
        self.displayFrameCount = everythingDeleted
            ? 0
            : FrameClockSync.frame(for: mapping.displayDuration, fps: normalizedFPS)
    }

    /// Nothing is deleted: a timeline frame is a drawn frame.
    nonisolated var isCompressed: Bool { !deletedFrameRanges.isEmpty }

    /// Where a full-timeline frame lands on the drawn timeline.
    ///
    /// A frame inside a deleted stretch lands where the footage after it starts,
    /// which is what makes a delete look like a delete rather than a gap.
    nonisolated func displayFrame(forTimelineFrame frame: Int) -> Int {
        guard isCompressed else { return frame }
        guard !isEverythingDeleted else { return 0 }
        let seconds = FrameClockSync.time(for: frame, fps: fps)
        // `.nearest`, not `.floor`: a kept boundary is frame-aligned in principle
        // but the kit sums lengths in `Double`, so an exact edge can arrive a
        // rounding error low. Flooring there would move every clip one frame left.
        return FrameClockSync.frame(for: mapping.display(seconds), fps: fps, mode: .nearest)
    }

    /// Full-timeline frame of a drawn frame (the inverse of
    /// `displayFrame(forTimelineFrame:)`).
    nonisolated func timelineFrame(forDisplayFrame frame: Int) -> Int {
        guard isCompressed else { return frame }
        guard !isEverythingDeleted else { return 0 }
        let seconds = FrameClockSync.time(for: frame, fps: fps)
        return FrameClockSync.frame(for: mapping.timeline(seconds), fps: fps, mode: .nearest)
    }

    /// True when `frame` sits inside a deleted stretch.
    nonisolated func isInsideDeletedRange(_ frame: Int) -> Bool {
        var low = 0
        var high = deletedFrameRanges.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let range = deletedFrameRanges[mid]
            if frame < range.lowerBound {
                high = mid - 1
            } else if frame >= range.upperBound {
                low = mid + 1
            } else {
                return true
            }
        }
        return false
    }

    /// Sorted, merged, clamped deleted spans. Adjacent clips that are both hidden
    /// are one stretch: two ranges that touch would otherwise be compressed twice
    /// at their shared edge.
    private static func mergedDeletedRanges(
        in clips: [AISSProjectMappedClip],
        clampedTo total: Int
    ) -> [Range<Int>] {
        guard total > 0 else { return [] }
        var ranges: [Range<Int>] = []
        for clip in clips where clip.isDeleted {
            let lower = min(max(clip.timelineStartFrame, 0), total)
            let upper = min(max(clip.timelineEndFrame, 0), total)
            guard upper > lower else { continue }
            ranges.append(lower..<upper)
        }
        ranges.sort { $0.lowerBound < $1.lowerBound }
        var merged: [Range<Int>] = []
        for range in ranges {
            if let last = merged.last, range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    /// The complement of the deleted spans, in seconds, in order.
    private static func keptSeconds(
        from deleted: [Range<Int>],
        total: Int,
        fps: Double
    ) -> [ClosedRange<Double>] {
        var kept: [ClosedRange<Double>] = []
        var cursor = 0
        for range in deleted {
            if range.lowerBound > cursor {
                let lower = FrameClockSync.time(for: cursor, fps: fps)
                let upper = FrameClockSync.time(for: range.lowerBound, fps: fps)
                kept.append(lower...upper)
            }
            cursor = max(cursor, range.upperBound)
        }
        if cursor < total {
            let lower = FrameClockSync.time(for: cursor, fps: fps)
            let upper = FrameClockSync.time(for: total, fps: fps)
            kept.append(lower...upper)
        }
        return kept
    }
}
