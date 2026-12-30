import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit

/// One place on the drawn timeline where hidden footage used to be.
///
/// A hidden clip has no drawn width, so it cannot be drawn as itself and there is
/// nothing in the strip to tap. What survives the projection is its collapse
/// point: `displayFrame` is where the footage that followed it now starts, so a
/// marker lands exactly on the join the delete created — or on an edge, when the
/// hidden clip was the first or the last one.
///
/// Several hidden clips can collapse onto the same point; that is what a run of
/// adjacent deletes looks like. One marker carries all of them, in stored order,
/// and restoring any one of them splits the run back apart.
nonisolated struct NLETimelineHiddenMarker: Equatable, Sendable, Identifiable {
    /// Drawn frame the hidden footage collapsed onto.
    let displayFrame: Int
    /// Hidden clips at that point, in stored order. `clipIDs.first` is the one a
    /// single tap restores: the earliest hidden thing comes back first, which
    /// keeps repeated taps monotonic instead of jumping around the run.
    let clipIDs: [String]

    nonisolated var id: Int { displayFrame }
    nonisolated var clipCount: Int { clipIDs.count }
}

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

    /// Drawn position of a full-timeline position, in seconds.
    ///
    /// A position inside a deleted stretch lands where the footage after it
    /// starts, so a subtitle that was inside a delete collapses to zero length
    /// and one that crosses a delete is shortened rather than moved.
    nonisolated func displayTime(_ seconds: Double) -> Double {
        guard isCompressed else { return seconds }
        guard !isEverythingDeleted else { return 0 }
        return mapping.display(seconds)
    }

    /// The project's clips as they are drawn: hidden clips dropped and every
    /// later clip shifted left by the width of the holes before it.
    ///
    /// This is the whole point of projecting instead of threading a mapping
    /// through every coordinate conversion. The result is a hole-free timeline,
    /// which is the invariant the editor, the playback composition and the
    /// export path already assume, so they keep working on drawn frames without
    /// being changed at all.
    ///
    /// The result is a display value. Feeding it back to the edit engine would
    /// hand the engine a timeline with no holes and close the user's deletes for
    /// good, so the stored clips stay the only thing the engine ever sees.
    nonisolated func projectedClips(_ clips: [AISSProjectMappedClip]) -> [AISSProjectMappedClip] {
        guard isCompressed else { return clips }
        guard !isEverythingDeleted else { return [] }
        var shifted: [AISSProjectMappedClip] = []
        shifted.reserveCapacity(clips.count)
        // `where !clip.isDeleted` is a second, independent rule, not the one doing
        // the work: a tombstone's two endpoints both land inside the hole and
        // collapse to the same drawn frame, so `guard end > start` below already
        // drops it. Removing this filter is provably a no-op — a negative control
        // confirmed it — and it is kept because "a hidden clip is never drawn"
        // should not depend on the mapping being right.
        for clip in clips.sorted(by: Self.storageOrder) where !clip.isDeleted {
            let start = displayFrame(forTimelineFrame: clip.timelineStartFrame)
            let end = displayFrame(forTimelineFrame: clip.timelineEndFrame)
            guard end > start else { continue }
            shifted.append(
                AISSProjectMappedClip(
                    id: clip.id,
                    timelineTrackID: clip.timelineTrackID,
                    timelineTrackType: clip.timelineTrackType,
                    timelineTrackOrder: clip.timelineTrackOrder,
                    order: shifted.count,
                    kind: clip.kind,
                    sourceURL: clip.sourceURL,
                    displayName: clip.displayName,
                    timelineStartFrame: start,
                    timelineEndFrame: end,
                    timelineStart: FrameClockSync.time(for: start, fps: fps),
                    timelineEnd: FrameClockSync.time(for: end, fps: fps),
                    sourceFrameCount: clip.sourceFrameCount,
                    sourceDuration: clip.sourceDuration,
                    sourceStartFrame: clip.sourceStartFrame,
                    sourceEndFrame: clip.sourceEndFrame,
                    sourceStart: clip.sourceStart,
                    sourceEnd: clip.sourceEnd,
                    sourceMediaFrameCount: clip.sourceMediaFrameCount,
                    sourceMediaDuration: clip.sourceMediaDuration,
                    fps: clip.fps,
                    sourceSize: clip.sourceSize,
                    sourceInstanceID: clip.sourceInstanceID
                    // `isDeleted` is left at its default: nothing in the result
                    // is hidden, which is what makes it safe to draw.
                )
            )
        }
        return shifted
    }

    /// Rebuilds the stored clips from a drawn set plus the tombstones that were
    /// taken out of it. The inverse of `projectedClips`.
    ///
    /// This exists because the editor cannot hold only the drawn timeline: a
    /// delete has to survive save, reopen and undo, and the frames it occupied
    /// have to come back exactly. The round trip is what makes it safe to keep
    /// the working set hole-free — the app's existing linear frame code stays
    /// correct — while the stored timeline still knows about the hole.
    ///
    /// The drawn clips supply identity and length; the mapping supplies where
    /// they start. Only the start is mapped, and the end is the start plus the
    /// drawn length, because `FinalierTimelineMapping.timeline` deliberately puts
    /// a position that sits exactly on a join on the footage *after* it — which
    /// is right for scrubbing forward and for a clip's start, and wrong for its
    /// end. Mapping the end would stretch a clip that finishes where a delete
    /// begins all the way across the hole. The length substitution is sound
    /// because a kept clip can never contain a hole: holes are whole clips, so
    /// the drawn length and the stored length of a clip are the same number of
    /// frames.
    ///
    /// Tombstones are stored values and are passed through untouched, because
    /// nothing about them moved.
    nonisolated func storedClips(
        fromDrawn drawn: [AISSProjectMappedClip],
        tombstones: [AISSProjectMappedClip]
    ) -> [AISSProjectMappedClip] {
        // Nothing is deleted, so the drawn set already is the stored set and
        // there is nothing to interleave or renumber.
        guard isCompressed else { return drawn + tombstones }
        var restored: [AISSProjectMappedClip] = []
        restored.reserveCapacity(drawn.count + tombstones.count)
        for clip in drawn {
            let start = timelineFrame(forDisplayFrame: clip.timelineStartFrame)
            let length = max(0, clip.timelineEndFrame - clip.timelineStartFrame)
            restored.append(
                Self.rebuilt(
                    clip,
                    start: start,
                    end: start + length,
                    order: clip.order,
                    fps: fps
                )
            )
        }
        restored.append(contentsOf: tombstones)
        return Self.renumbered(restored, fps: fps)
    }

    /// Sorts into the stored order and numbers the result from zero, which is
    /// what `order` means on a stored timeline. Sorting comes first because the
    /// tombstones were appended at the end and have to go back into their slots.
    private static func renumbered(
        _ clips: [AISSProjectMappedClip],
        fps: Double
    ) -> [AISSProjectMappedClip] {
        clips.sorted(by: storageOrder)
            .enumerated()
            .map { Self.rebuilt($1, order: $0, fps: fps) }
    }

    /// A trim keeps screen width only. Its media duration stays zero like
    /// every other hidden span. The regular hide/restore chips stay independent.
    func trimClock(in clips: [AISSProjectMappedClip]) -> NLETrimClock {
        guard isCompressed else { return .identity }
        let pieces = clips.filter {
            $0.isDeleted && $0.isVideoTimelineClip && NLETrimClock.isTrimID($0.id)
        }.sorted(by: Self.storageOrder)
        return NLETrimClock(ordered: pieces.map {
            ($0.id, displayFrame(forTimelineFrame: $0.timelineStartFrame),
             $0.timelineEndFrame - $0.timelineStartFrame)
        })
    }

    /// A copy of `clip` with new timeline frames, and everything else carried.
    static func rebuilt(
        _ clip: AISSProjectMappedClip,
        start: Int? = nil,
        end: Int? = nil,
        order: Int,
        fps: Double
    ) -> AISSProjectMappedClip {
        let resolvedStart = start ?? clip.timelineStartFrame
        let resolvedEnd = end ?? clip.timelineEndFrame
        return AISSProjectMappedClip(
            id: clip.id,
            timelineTrackID: clip.timelineTrackID,
            timelineTrackType: clip.timelineTrackType,
            timelineTrackOrder: clip.timelineTrackOrder,
            order: order,
            kind: clip.kind,
            sourceURL: clip.sourceURL,
            displayName: clip.displayName,
            timelineStartFrame: resolvedStart,
            timelineEndFrame: resolvedEnd,
            timelineStart: FrameClockSync.time(for: resolvedStart, fps: fps),
            timelineEnd: FrameClockSync.time(for: resolvedEnd, fps: fps),
            sourceFrameCount: clip.sourceFrameCount,
            sourceDuration: clip.sourceDuration,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceStart: clip.sourceStart,
            sourceEnd: clip.sourceEnd,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceMediaDuration: clip.sourceMediaDuration,
            fps: clip.fps,
            sourceSize: clip.sourceSize,
            sourceInstanceID: clip.sourceInstanceID,
            isDeleted: clip.isDeleted
        )
    }

    /// Stable order for projection: track first, then timeline position, then the
    /// stored order as a tie-break so two clips starting on the same frame never
    /// swap places between calls.
    private static func storageOrder(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        if lhs.timelineTrackOrder != rhs.timelineTrackOrder {
            return lhs.timelineTrackOrder < rhs.timelineTrackOrder
        }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.order != rhs.order {
            return lhs.order < rhs.order
        }
        return lhs.id < rhs.id
    }

    /// The project's subtitles as they are drawn.
    ///
    /// A subtitle that sat inside a deleted clip collapses to no length and is
    /// dropped; one that crosses the edge of a delete is shortened rather than
    /// moved, because both of its endpoints go through the same mapping. Indices
    /// are renumbered so the list a reader sees has no holes in it — the stored
    /// indices belong to the stored timeline, not to this one.
    ///
    /// Like `projectedClips`, the result is a display value and must not be
    /// written back over the stored subtitles.
    nonisolated func projectedSubtitles(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        guard isCompressed else { return segments }
        guard !isEverythingDeleted else { return [] }
        var projected: [SubtitleSegment] = []
        projected.reserveCapacity(segments.count)
        for segment in segments.sorted(by: { ($0.start, $0.index) < ($1.start, $1.index) }) {
            let start = displayTime(segment.start)
            let end = displayTime(segment.end)
            guard end > start else { continue }
            projected.append(
                SubtitleSegment(
                    id: segment.id,
                    index: projected.count + 1,
                    start: start,
                    end: end,
                    text: segment.text,
                    speaker: segment.speaker,
                    speakerLineAssignments: segment.speakerLineAssignments,
                    speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                    isGap: segment.isGap,
                    source: segment.source
                )
            )
        }
        return projected
    }

    /// The project's speech ranges as they are drawn.
    ///
    /// Ranges that a delete pulls together become adjacent, so they are merged:
    /// two touching ranges would otherwise be drawn as two separate speech marks
    /// with a seam between them that no audio has.
    nonisolated func projectedSpeechRanges(_ ranges: [WaveformSpeechRange]) -> [WaveformSpeechRange] {
        guard isCompressed else { return ranges }
        guard !isEverythingDeleted else { return [] }
        var projected: [WaveformSpeechRange] = []
        projected.reserveCapacity(ranges.count)
        for range in ranges.sorted(by: { ($0.start, $0.end) < ($1.start, $1.end) }) {
            let start = displayTime(range.start)
            let end = displayTime(range.end)
            guard end > start else { continue }
            if let last = projected.last, start <= last.end {
                projected[projected.count - 1] = WaveformSpeechRange(
                    start: last.start,
                    end: max(last.end, end)
                )
            } else {
                projected.append(WaveformSpeechRange(start: start, end: end))
            }
        }
        return projected
    }

    /// Every place on the drawn timeline where hidden footage collapsed to.
    ///
    /// This is what lets the editor offer a restore at all. The strip draws
    /// `projectedClips`, so a hidden clip is not on screen and cannot be tapped;
    /// the marker is the only address it keeps. Markers are keyed on the collapse
    /// point rather than on the clip, because the drawn timeline has no per-clip
    /// coordinate left for a hidden clip to sit on.
    ///
    /// Empty when nothing is hidden, which is the ordinary case — a project with
    /// no deletes pays one scan over its clips for this.
    nonisolated func hiddenMarkers(
        in clips: [AISSProjectMappedClip]
    ) -> [NLETimelineHiddenMarker] {
        var idsByFrame: [Int: [String]] = [:]
        // Stored order, so `clipIDs` is in the order the clips play and the
        // strip's "restore the first one" rule stays meaningful.
        for clip in clips.sorted(by: Self.storageOrder) where clip.isDeleted && !NLETrimClock.isTrimID(clip.id) {
            let frame = displayFrame(forTimelineFrame: clip.timelineStartFrame)
            idsByFrame[frame, default: []].append(clip.id)
        }
        return idsByFrame.keys.sorted().map {
            NLETimelineHiddenMarker(displayFrame: $0, clipIDs: idsByFrame[$0] ?? [])
        }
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
