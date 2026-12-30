import Foundation

public enum NLEClipEdge: Equatable, Sendable {
    case leading
    case trailing
}

public enum NLEClipAdjustmentDirection: Equatable, Sendable {
    case shorten
    case lengthen
}

public enum NLEClipMoveDirection: Equatable, Sendable {
    case previous
    case next
}

public enum NLESingleVideoTrackCommand: Equatable, Sendable {
    case trim(
        clipID: String,
        edge: NLEClipEdge,
        direction: NLEClipAdjustmentDirection,
        frameDelta: Int,
        minimumFrameCount: Int
    )
    case addCut(clipID: String, timelineFrame: Int, minimumSideFrames: Int)
    case move(clipID: String, direction: NLEClipMoveDirection)
    case moveToIndex(clipID: String, sameTrackIndex: Int)
    case delete(clipID: String)
    /// Hides a clip without removing it (FEAT-027). Frames, order and source
    /// range are untouched, so the hole stays exactly where the clip was and the
    /// timeline keeps its length. Reversible with `restore`.
    case markDeleted(clipID: String)
    /// Shows a clip hidden by `markDeleted`. Nothing else changes, because
    /// nothing else moved.
    case restore(clipID: String)

    var targetClipID: String {
        switch self {
        case .trim(let id, _, _, _, _), .addCut(let id, _, _),
             .move(let id, _), .moveToIndex(let id, _), .delete(let id),
             .markDeleted(let id), .restore(let id):
            return id
        }
    }
}

public struct NLETrimResult: Equatable, Sendable {
    public let clipID: String
    public let clips: [NLETimelineClip]
    public let edge: NLEClipEdge
    public let direction: NLEClipAdjustmentDirection
    public let appliedFrameDelta: Int
    public let timelineStartFrame: Int
    public let timelineEndFrame: Int
    public let timelineTotalFrames: Int

    public init(
        clipID: String,
        clips: [NLETimelineClip],
        edge: NLEClipEdge,
        direction: NLEClipAdjustmentDirection,
        appliedFrameDelta: Int,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        timelineTotalFrames: Int
    ) {
        self.clipID = clipID
        self.clips = clips
        self.edge = edge
        self.direction = direction
        self.appliedFrameDelta = appliedFrameDelta
        self.timelineStartFrame = timelineStartFrame
        self.timelineEndFrame = timelineEndFrame
        self.timelineTotalFrames = timelineTotalFrames
    }
}

public struct NLECutResult: Equatable, Sendable {
    public let originalClipID: String
    public let rightClipID: String
    public let clips: [NLETimelineClip]
    public let splitFrame: Int
    public let timelineTotalFrames: Int

    public init(
        originalClipID: String,
        rightClipID: String,
        clips: [NLETimelineClip],
        splitFrame: Int,
        timelineTotalFrames: Int
    ) {
        self.originalClipID = originalClipID
        self.rightClipID = rightClipID
        self.clips = clips
        self.splitFrame = splitFrame
        self.timelineTotalFrames = timelineTotalFrames
    }
}

public struct NLEMoveResult: Equatable, Sendable {
    public let movedClipID: String
    public let displacedClipID: String
    public let direction: NLEClipMoveDirection
    public let fromIndex: Int
    public let toIndex: Int
    public let clips: [NLETimelineClip]
    public let timelineStartFrame: Int
    public let timelineEndFrame: Int
    public let timelineTotalFrames: Int

    public init(
        movedClipID: String,
        displacedClipID: String,
        direction: NLEClipMoveDirection,
        fromIndex: Int,
        toIndex: Int,
        clips: [NLETimelineClip],
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        timelineTotalFrames: Int
    ) {
        self.movedClipID = movedClipID
        self.displacedClipID = displacedClipID
        self.direction = direction
        self.fromIndex = fromIndex
        self.toIndex = toIndex
        self.clips = clips
        self.timelineStartFrame = timelineStartFrame
        self.timelineEndFrame = timelineEndFrame
        self.timelineTotalFrames = timelineTotalFrames
    }
}

public struct NLEDeleteResult: Equatable, Sendable {
    public let deletedClipID: String
    public let clips: [NLETimelineClip]
    public let focusedClipID: String?
    public let focusFrame: Int
    public let timelineTotalFrames: Int

    public init(
        deletedClipID: String,
        clips: [NLETimelineClip],
        focusedClipID: String?,
        focusFrame: Int,
        timelineTotalFrames: Int
    ) {
        self.deletedClipID = deletedClipID
        self.clips = clips
        self.focusedClipID = focusedClipID
        self.focusFrame = focusFrame
        self.timelineTotalFrames = timelineTotalFrames
    }
}

/// Result of hiding or restoring a clip. Deliberately not an `NLEDeleteResult`:
/// a removal moves focus because the clip is gone, while hiding leaves the clip
/// where it was — reporting a focus frame that nothing actually moved would be
/// a lie the caller could act on.
public struct NLEClipVisibilityResult: Equatable, Sendable {
    public let clipID: String
    public let clips: [NLETimelineClip]
    /// `true` when the command hid the clip, `false` when it restored it.
    public let isDeleted: Bool
    /// Full extent, measured over hidden clips too.
    public let timelineTotalFrames: Int
    /// Clips that are not hidden. `0` means the project is all tombstones, which
    /// is a legitimate state and not an empty timeline.
    public let visibleVideoClipCount: Int

    public init(
        clipID: String,
        clips: [NLETimelineClip],
        isDeleted: Bool,
        timelineTotalFrames: Int,
        visibleVideoClipCount: Int
    ) {
        self.clipID = clipID
        self.clips = clips
        self.isDeleted = isDeleted
        self.timelineTotalFrames = timelineTotalFrames
        self.visibleVideoClipCount = visibleVideoClipCount
    }
}

public enum NLESingleVideoTrackOutcome: Equatable, Sendable {
    case trimmed(NLETrimResult)
    case cutAdded(NLECutResult)
    case moved(NLEMoveResult)
    case deleted(NLEDeleteResult)
    case visibilityChanged(NLEClipVisibilityResult)

    public var clips: [NLETimelineClip] {
        switch self {
        case .trimmed(let result): result.clips
        case .cutAdded(let result): result.clips
        case .moved(let result): result.clips
        case .deleted(let result): result.clips
        case .visibilityChanged(let result): result.clips
        }
    }
}

public enum NLESingleVideoTrackFailure: Error, Equatable, Sendable {
    case noVideoTrack
    case multipleVideoTracks
    case duplicateClipIdentifier
    case targetIsNotVideoClip
    case invalidClipRange
    case overlappingClips
    case operationUnavailable
    case outputInvariantViolation
}

/// Immutable, frame-exact edit kernel for one visible video track.
///
/// The engine performs no media I/O and never mutates input. An edit validates
/// the input, builds one ordered track snapshot, applies one command, then
/// validates the output. Document, undo, save, player and waveform publication
/// remain a single release commit in the app adapter.
public enum NLESingleVideoTrackEngine {
    public static func apply(
        _ command: NLESingleVideoTrackCommand,
        to clips: [NLETimelineClip],
        timelineFPS: Double,
        retainingTrimmedFootage: Bool = false
    ) -> Result<NLESingleVideoTrackOutcome, NLESingleVideoTrackFailure> {
        let context: TrackContext
        switch TrackContext.make(
            clips: clips,
            targetClipID: command.targetClipID,
            allowsEmptyVideoTrack: false
        ) {
        case .success(let value): context = value
        case .failure(let failure): return .failure(failure)
        }

        let outcome: NLESingleVideoTrackOutcome?
        switch command {
        case .trim(let id, let edge, let direction, let delta, let minimum):
            guard delta > 0 else { return .failure(.operationUnavailable) }
            // Resizing a hole is a timeline-model decision nobody has made, and
            // trimming a hidden clip would resize it silently.
            guard context.target?.isDeleted != true else { return .failure(.operationUnavailable) }
            if retainingTrimmedFootage {
                outcome = retainedTrim(
                    edge: edge, direction: direction, delta: delta, minimum: minimum,
                    context: context, fps: timelineFPS
                ).map(NLESingleVideoTrackOutcome.trimmed)
                break
            }
            outcome = trim(
                clipID: id,
                edge: edge,
                direction: direction,
                frameDelta: delta,
                minimumFrameCount: minimum,
                context: context,
                timelineFPS: timelineFPS
            ).map(NLESingleVideoTrackOutcome.trimmed)
        case .addCut(_, let frame, let minimum):
            guard minimum < Int.max else { return .failure(.operationUnavailable) }
            guard context.target?.isDeleted != true else { return .failure(.operationUnavailable) }
            outcome = cut(
                timelineFrame: frame,
                minimumSideFrames: minimum,
                context: context,
                timelineFPS: timelineFPS
            ).map(NLESingleVideoTrackOutcome.cutAdded)
        case .move(let id, let direction):
            // A move preserves gaps by slot. A tombstone is a clip, not
            // a slot gap, so keep rejecting moves across tracks with holes.
            guard !context.containsDeletedClip else { return .failure(.operationUnavailable) }
            let sourceIndex = context.targetIndex
            let targetIndex = sourceIndex.flatMap { index -> Int? in
                switch direction {
                case .previous: return index > 0 ? index - 1 : nil
                case .next:
                    let (nextIndex, overflow) = index.addingReportingOverflow(1)
                    return !overflow && nextIndex < context.orderedVideo.count
                        ? nextIndex
                        : nil
                }
            }
            outcome = targetIndex.flatMap {
                move(clipID: id, targetIndex: $0, context: context)
            }.map(NLESingleVideoTrackOutcome.moved)
        case .moveToIndex(let id, let targetIndex):
            guard !context.containsDeletedClip else { return .failure(.operationUnavailable) }
            outcome = move(
                clipID: id,
                targetIndex: targetIndex,
                context: context
            ).map(NLESingleVideoTrackOutcome.moved)
        case .delete(let id):
            // Removal stays coherent with holes: it shifts every clip after the
            // target, tombstones included, so the hole travels with its clip.
            outcome = delete(clipID: id, context: context)
                .map(NLESingleVideoTrackOutcome.deleted)
        case .markDeleted(let id):
            outcome = setDeleted(
                clipID: id,
                deleted: true,
                context: context
            ).map(NLESingleVideoTrackOutcome.visibilityChanged)
        case .restore(let id):
            outcome = setDeleted(
                clipID: id,
                deleted: false,
                context: context
            ).map(NLESingleVideoTrackOutcome.visibilityChanged)
        }

        guard let outcome else { return .failure(.operationUnavailable) }
        guard preservesNonVideoItems(before: clips, after: outcome.clips) else {
            return .failure(.outputInvariantViolation)
        }
        let allowsEmpty = if case .delete = command { true } else { false }
        switch TrackContext.make(
            clips: outcome.clips,
            targetClipID: nil,
            allowsEmptyVideoTrack: allowsEmpty
        ) {
        case .success: return .success(outcome)
        case .failure: return .failure(.outputInvariantViolation)
        }
    }

    private struct TrackContext {
        let allClips: [NLETimelineClip]
        let orderedVideo: [NLETimelineClip]
        let target: NLETimelineClip?
        let targetIndex: Int?
        let containsOnlyVideo: Bool
        /// True when any clip is a tombstone, i.e. the timeline has holes.
        let containsDeletedClip: Bool

        static func make(
            clips: [NLETimelineClip],
            targetClipID: String?,
            allowsEmptyVideoTrack: Bool
        ) -> Result<Self, NLESingleVideoTrackFailure> {
            var ids = Set<String>()
            ids.reserveCapacity(clips.count)
            var firstTrackIdentity: NLETrackIdentity?
            var hasMultipleVideoTracks = false
            var hasInvalidRange = false
            var containsDeletedClip = false
            var orderedAndDisjoint = true
            var previousEnd = 0
            var videoCount = 0
            var targetIndex: Int?
            for clip in clips {
                guard ids.insert(clip.id).inserted else {
                    return .failure(.duplicateClipIdentifier)
                }
                guard clip.isVideo else { continue }
                if let firstTrackIdentity {
                    if firstTrackIdentity != clip.trackIdentity {
                        hasMultipleVideoTracks = true
                    }
                } else {
                    firstTrackIdentity = clip.trackIdentity
                }
                if !Self.validRange(clip) { hasInvalidRange = true }
                if clip.isDeleted { containsDeletedClip = true }
                if previousEnd > clip.timelineStartFrame { orderedAndDisjoint = false }
                previousEnd = clip.timelineEndFrame
                if clip.id == targetClipID { targetIndex = videoCount }
                videoCount += 1
            }
            if videoCount == 0 {
                return allowsEmptyVideoTrack
                    ? .success(Self(
                        allClips: clips,
                        orderedVideo: [],
                        target: nil,
                        targetIndex: nil,
                        containsOnlyVideo: clips.isEmpty,
                        containsDeletedClip: false
                    ))
                    : .failure(.noVideoTrack)
            }
            guard !hasMultipleVideoTracks else {
                return .failure(.multipleVideoTracks)
            }
            guard !hasInvalidRange else { return .failure(.invalidClipRange) }

            // An already disjoint single video track shares the input buffer.
            // A backwards jump may just be unsorted input. Resolve the order
            // before deciding that two clips actually overlap.
            let containsOnlyVideo = videoCount == clips.count
            var video = containsOnlyVideo ? clips : clips.filter(\.isVideo)
            if !orderedAndDisjoint {
                video.sort(by: NLETimelineIndex.timelineOrder)
                for index in video.indices.dropFirst()
                where video[index - 1].timelineEndFrame > video[index].timelineStartFrame {
                    return .failure(.overlappingClips)
                }
                if let targetClipID { targetIndex = video.firstIndex { $0.id == targetClipID } }
            }
            if targetClipID != nil, targetIndex == nil {
                return .failure(.targetIsNotVideoClip)
            }
            return .success(Self(
                allClips: clips,
                orderedVideo: video,
                target: targetIndex.map { video[$0] },
                targetIndex: targetIndex,
                containsOnlyVideo: containsOnlyVideo,
                containsDeletedClip: containsDeletedClip
            ))
        }

        private static func validRange(_ clip: NLETimelineClip) -> Bool {
            clip.timelineStartFrame >= 0
                && clip.timelineEndFrame > clip.timelineStartFrame
                && clip.sourceStartFrame >= 0
                && clip.sourceEndFrame > clip.sourceStartFrame
                && clip.sourceEndFrame <= clip.sourceMediaFrameCount
        }
    }

    private static func delete(
        clipID: String,
        context: TrackContext
    ) -> NLEDeleteResult? {
        guard let deleted = context.target else { return nil }
        let removedFrames = deleted.timelineFrameCount
        var remapped: [NLETimelineClip] = []
        remapped.reserveCapacity(context.orderedVideo.count - 1)
        for clip in context.orderedVideo where clip.id != clipID {
            if clip.timelineStartFrame >= deleted.timelineEndFrame {
                remapped.append(clip.remapped(
                    timelineStartFrame: clip.timelineStartFrame - removedFrames,
                    timelineEndFrame: clip.timelineEndFrame - removedFrames
                ))
            } else {
                remapped.append(clip)
            }
        }
        let focus = remapped.first { $0.timelineStartFrame >= deleted.timelineStartFrame }
            ?? remapped.last
        let output = replacingVideoTrack(in: context, with: remapped)
        let total = maximumTimelineEnd(in: output)
        return NLEDeleteResult(
            deletedClipID: clipID,
            clips: output,
            focusedClipID: focus?.id,
            focusFrame: focus?.timelineStartFrame ?? min(deleted.timelineStartFrame, total),
            timelineTotalFrames: total
        )
    }

    /// Hides or restores one clip without touching frames, order or source range.
    ///
    /// Because nothing moves, the hole is exactly the clip's own span and the
    /// timeline's length is unchanged — which is what separates this from
    /// `delete`. Repeating the command in the same direction fails rather than
    /// succeeding as a no-op: a caller that thinks it just hid something should
    /// hear that it did not.
    private static func setDeleted(
        clipID: String,
        deleted: Bool,
        context: TrackContext
    ) -> NLEClipVisibilityResult? {
        guard let target = context.target, target.isDeleted != deleted else { return nil }
        let video = context.orderedVideo.map { clip in
            clip.id == clipID ? clip.remapped(isDeleted: deleted) : clip
        }
        let output = replacingVideoTrack(in: context, with: video)
        return NLEClipVisibilityResult(
            clipID: clipID,
            clips: output,
            isDeleted: deleted,
            timelineTotalFrames: maximumTimelineEnd(in: output),
            visibleVideoClipCount: output.filter { $0.isVideo && !$0.isDeleted }.count
        )
    }

    private static func cut(
        timelineFrame: Int,
        minimumSideFrames: Int,
        context: TrackContext,
        timelineFPS: Double
    ) -> NLECutResult? {
        guard let clip = context.target else { return nil }
        let minimum = max(1, minimumSideFrames)
        let (minimumCutFrames, minimumOverflow) = minimum.multipliedReportingOverflow(by: 2)
        let (minimumSplitFrame, startOverflow) = clip.timelineStartFrame
            .addingReportingOverflow(minimum)
        let (maximumSplitFrame, endOverflow) = clip.timelineEndFrame
            .subtractingReportingOverflow(minimum)
        guard !minimumOverflow, !startOverflow, !endOverflow,
              clip.timelineFrameCount >= minimumCutFrames,
              timelineFrame >= minimumSplitFrame,
              timelineFrame <= maximumSplitFrame,
              clip.sourceFrameCount >= 2 else { return nil }

        let timelineRate = FrameTimeQuantizer.rate(for: timelineFPS)
        let sourceRate = FrameTimeQuantizer.rate(for: clip.sourceFPS)
        let leftDuration = FrameTimeQuantizer.time(
            for: timelineFrame - clip.timelineStartFrame,
            rate: timelineRate
        )
        let leftSourceFrames = max(
            1,
            FrameTimeQuantizer.frame(for: leftDuration, rate: sourceRate)
        )
        let (minimumSourceSplit, minimumSourceOverflow) = clip.sourceStartFrame
            .addingReportingOverflow(1)
        let (requestedSourceSplit, requestedSourceOverflow) = clip.sourceStartFrame
            .addingReportingOverflow(leftSourceFrames)
        let (maximumSourceSplit, maximumSourceOverflow) = clip.sourceEndFrame
            .subtractingReportingOverflow(1)
        guard !minimumSourceOverflow, !requestedSourceOverflow, !maximumSourceOverflow else {
            return nil
        }
        let sourceSplit = min(
            max(minimumSourceSplit, requestedSourceSplit),
            maximumSourceSplit
        )
        guard clip.order < Int.max else { return nil }
        let existingIDs = Set(context.allClips.map(\.id))
        let rightID = uniqueSplitID(baseID: clip.id, frame: timelineFrame, ids: existingIDs)
        let left = clip.remapped(
            timelineEndFrame: timelineFrame,
            sourceEndFrame: sourceSplit
        )
        let right = clip.remapped(
            id: rightID,
            order: clip.order + 1,
            timelineStartFrame: timelineFrame,
            sourceStartFrame: sourceSplit
        )
        var video: [NLETimelineClip] = []
        video.reserveCapacity(context.orderedVideo.count + 1)
        for current in context.orderedVideo {
            if current.id == clip.id {
                video.append(left)
                video.append(right)
            } else if current.order > clip.order {
                guard current.order < Int.max else { return nil }
                video.append(current.remapped(order: current.order + 1))
            } else {
                video.append(current)
            }
        }
        let output = replacingVideoTrack(in: context, with: video)
        return NLECutResult(
            originalClipID: clip.id,
            rightClipID: rightID,
            clips: output,
            splitFrame: timelineFrame,
            timelineTotalFrames: maximumTimelineEnd(in: output)
        )
    }

    private static func move(
        clipID: String,
        targetIndex: Int,
        context: TrackContext
    ) -> NLEMoveResult? {
        guard let sourceIndex = context.targetIndex,
              context.orderedVideo.indices.contains(targetIndex),
              sourceIndex != targetIndex else { return nil }
        var reordered = context.orderedVideo
        let moved = reordered.remove(at: sourceIndex)
        reordered.insert(moved, at: targetIndex)
        // A move preserves the sum of crossed durations and the gap
        // belonging to each slot. Nothing outside this window can shift.
        let lower = min(sourceIndex, targetIndex)
        let upper = max(sourceIndex, targetIndex)
        var cursor = context.orderedVideo[lower].timelineStartFrame
        for index in lower...upper {
            let slot = context.orderedVideo[index]
            let (endFrame, endOverflow) = cursor.addingReportingOverflow(reordered[index].timelineFrameCount)
            guard !endOverflow else { return nil }
            reordered[index] = reordered[index].remapped(
                order: slot.order,
                timelineStartFrame: cursor,
                timelineEndFrame: endFrame
            )
            if index < upper {
                let gap = context.orderedVideo[index + 1].timelineStartFrame - slot.timelineEndFrame
                let (nextCursor, gapOverflow) = endFrame.addingReportingOverflow(gap)
                guard !gapOverflow else { return nil }
                cursor = nextCursor
            }
        }
        let output = replacingVideoTrack(
            in: context,
            with: reordered,
            sortsAllTracks: true
        )
        let movedOutput = reordered[targetIndex]
        return NLEMoveResult(
            movedClipID: clipID,
            displacedClipID: context.orderedVideo[targetIndex].id,
            direction: targetIndex < sourceIndex ? .previous : .next,
            fromIndex: sourceIndex,
            toIndex: targetIndex,
            clips: output,
            timelineStartFrame: movedOutput.timelineStartFrame,
            timelineEndFrame: movedOutput.timelineEndFrame,
            timelineTotalFrames: maximumTimelineEnd(in: output)
        )
    }

    /// BOKKI Editor's cut boundary operation, with integral source and project
    /// frames. A trim creates a reversible source slice; it never creates black
    /// media. Deleted pieces are consumed before a contiguous kept neighbour.
    private static func retainedTrim(
        edge: NLEClipEdge, direction: NLEClipAdjustmentDirection,
        delta: Int, minimum: Int, context: TrackContext, fps: Double
    ) -> NLETrimResult? {
        guard let index = context.targetIndex, let clip = context.target else { return nil }
        let leading = edge == .leading
        let step = leading ? -1 : 1
        let original = context.orderedVideo
        let sourceRate = FrameTimeQuantizer.rate(for: clip.sourceFPS)
        let rate = FrameTimeQuantizer.rate(for: fps)
        let origin = leading ? clip.sourceStartFrame : clip.sourceEndFrame
        let limit = leading ? origin : clip.sourceMediaFrameCount - origin
        let capacity = direction == .shorten
            ? max(0, clip.timelineFrameCount - max(1, minimum))
            : timelineFrames(sourceFrameCount: limit, sourceRate: sourceRate, timelineRate: rate)
        let applied = min(capacity, delta)
        guard applied > 0 else { return nil }
        let signed = direction == .shorten ? -applied : applied
        let (newCount, overflow) = clip.timelineFrameCount.addingReportingOverflow(signed)
        guard !overflow, newCount > 0 else { return nil }
        let sourceCount = max(1, FrameTimeQuantizer.frame(
            for: FrameTimeQuantizer.time(for: newCount, rate: rate), rate: sourceRate
        ))
        let cut = leading ? max(0, clip.sourceEndFrame - sourceCount)
            : clip.sourceStartFrame + min(sourceCount, clip.sourceMediaFrameCount - clip.sourceStartFrame)
        let adjacent = index + step
        func matches(_ other: NLETimelineClip, source: Int) -> Bool {
            !clip.sourceInstanceID.isEmpty && other.sourceInstanceID == clip.sourceInstanceID
                && other.sourceFPS == clip.sourceFPS
                && (leading ? other.sourceEndFrame : other.sourceStartFrame) == source
        }
        func touches(_ near: NLETimelineClip, _ far: NLETimelineClip) -> Bool {
            leading ? far.timelineEndFrame == near.timelineStartFrame
                : near.timelineEndFrame == far.timelineStartFrame
        }
        func retained(_ c: NLETimelineClip) -> Bool {
            c.isDeleted && NLETrimClock.isTrimID(c.id)
        }
        var video = original
        var boundary = leading ? clip.timelineStartFrame : clip.timelineEndFrame
        if direction == .shorten {
            guard leading ? cut > origin : cut < origin else { return nil }
            boundary -= step * applied
            if original.indices.contains(adjacent), retained(original[adjacent]),
               matches(original[adjacent], source: origin), touches(clip, original[adjacent]) {
                let piece = original[adjacent]
                video[adjacent] = leading
                    ? piece.remapped(timelineEndFrame: boundary, sourceEndFrame: cut)
                    : piece.remapped(timelineStartFrame: boundary, sourceStartFrame: cut)
            } else {
                let id = "trimmed-" + UUID().uuidString
                let piece = leading
                    ? clip.remapped(id: id, timelineEndFrame: boundary, sourceEndFrame: cut, isDeleted: true)
                    : clip.remapped(id: id, timelineStartFrame: boundary, sourceStartFrame: cut, isDeleted: true)
                video.insert(piece, at: leading ? index : index + 1)
            }
        } else {
            // A previously imported clip may have unallocated source head/tail.
            // Use the existing gap-aware extension only when no cut owns it.
            guard original.indices.contains(adjacent),
                  touches(clip, original[adjacent]), matches(original[adjacent], source: origin) else {
                guard !original.contains(where: { $0.id != clip.id && matches($0, source: origin) }) else { return nil }
                return trim(clipID: clip.id, edge: edge, direction: direction, frameDelta: applied,
                            minimumFrameCount: minimum, context: context, timelineFPS: fps)
            }
            var remaining = applied
            var cursor = index
            var remove = Set<String>()
            while remaining > 0 {
                let next = cursor + step
                let near = original[cursor]
                let source = leading ? near.sourceStartFrame : near.sourceEndFrame
                guard original.indices.contains(next) else { return nil }
                let piece = original[next]
                guard touches(near, piece), matches(piece, source: source),
                      !piece.isDeleted || retained(piece) else { return nil }
                let consume = min(remaining, piece.timelineFrameCount)
                boundary += step * consume
                remaining -= consume
                if consume == piece.timelineFrameCount {
                    guard retained(piece) else { return nil }
                    remove.insert(piece.id)
                    cursor = next
                } else {
                    guard piece.sourceStartFrame < cut, cut < piece.sourceEndFrame else { return nil }
                    video[next] = leading
                        ? piece.remapped(timelineEndFrame: boundary, sourceEndFrame: cut)
                        : piece.remapped(timelineStartFrame: boundary, sourceStartFrame: cut)
                }
            }
            video.removeAll { remove.contains($0.id) }
            // On an exact restore use the original source endpoint. This also
            // preserves the fractional tail of mixed-rate and VFR media.
        }
        guard let at = video.firstIndex(where: { $0.id == clip.id }) else { return nil }
        let sourceBoundary: Int
        if direction == .lengthen,
           let restored = original.first(where: {
               retained($0) && $0.sourceInstanceID == clip.sourceInstanceID
                   && (leading ? $0.timelineStartFrame == boundary : $0.timelineEndFrame == boundary)
           }) {
            sourceBoundary = leading ? restored.sourceStartFrame : restored.sourceEndFrame
        } else { sourceBoundary = cut }
        video[at] = leading
            ? clip.remapped(timelineStartFrame: boundary, sourceStartFrame: sourceBoundary)
            : clip.remapped(timelineEndFrame: boundary, sourceEndFrame: sourceBoundary)
        let edited = video[at]
        for i in video.indices where video[i].order != i {
            video[i] = video[i].remapped(order: i)
        }
        let output = context.containsOnlyVideo ? video :
            (video + context.allClips.filter { !$0.isVideo }).sorted(by: canonicalTimelineOrder)
        return NLETrimResult(
            clipID: clip.id, clips: output, edge: edge, direction: direction,
            appliedFrameDelta: applied, timelineStartFrame: edited.timelineStartFrame,
            timelineEndFrame: edited.timelineEndFrame, timelineTotalFrames: maximumTimelineEnd(in: output)
        )
    }

    private static func trim(
        clipID: String,
        edge: NLEClipEdge,
        direction: NLEClipAdjustmentDirection,
        frameDelta: Int,
        minimumFrameCount: Int,
        context: TrackContext,
        timelineFPS: Double
    ) -> NLETrimResult? {
        guard frameDelta > 0, let clip = context.target else { return nil }
        let minimum = max(1, minimumFrameCount)
        let sourceRate = FrameTimeQuantizer.rate(for: clip.sourceFPS)
        let timelineRate = FrameTimeQuantizer.rate(for: timelineFPS)
        let sourceHeadRoom = timelineFrames(
            sourceFrameCount: clip.sourceStartFrame,
            sourceRate: sourceRate,
            timelineRate: timelineRate
        )
        let sourceTailRoom = timelineFrames(
            sourceFrameCount: clip.sourceMediaFrameCount - clip.sourceEndFrame,
            sourceRate: sourceRate,
            timelineRate: timelineRate
        )
        guard let targetIndex = context.targetIndex else { return nil }
        let previous = targetIndex > 0 ? context.orderedVideo[targetIndex - 1] : nil
        let next = targetIndex + 1 < context.orderedVideo.count
            ? context.orderedVideo[targetIndex + 1]
            : nil
        let previousGap = max(0, clip.timelineStartFrame - (previous?.timelineEndFrame ?? 0))
        let nextGap = next.map {
            max(0, $0.timelineStartFrame - clip.timelineEndFrame)
        }
        let currentCount = clip.timelineFrameCount
        let applied: Int
        var start = clip.timelineStartFrame
        var end = clip.timelineEndFrame
        var followingShift = 0

        switch (edge, direction) {
        case (.leading, .shorten):
            applied = min(frameDelta, max(0, currentCount - minimum))
            guard applied > 0 else { return nil }
            end -= applied
            followingShift = -applied
        case (.trailing, .shorten):
            applied = min(frameDelta, max(0, currentCount - minimum))
            guard applied > 0 else { return nil }
            end -= applied
            followingShift = -applied
        case (.leading, .lengthen):
            applied = min(frameDelta, sourceHeadRoom)
            guard applied > 0 else { return nil }
            let gapConsumption = min(applied, previousGap)
            let rippleExtension = applied - gapConsumption
            start -= gapConsumption
            let (newEnd, overflow) = end.addingReportingOverflow(rippleExtension)
            guard !overflow else { return nil }
            end = newEnd
            followingShift = rippleExtension
        case (.trailing, .lengthen):
            applied = min(frameDelta, sourceTailRoom)
            guard applied > 0 else { return nil }
            let (newEnd, overflow) = end.addingReportingOverflow(applied)
            guard !overflow else { return nil }
            end = newEnd
            followingShift = nextGap.map { max(0, applied - $0) } ?? 0
        }

        let sourceCount = max(1, FrameTimeQuantizer.frame(
            for: FrameTimeQuantizer.time(for: end - start, rate: timelineRate),
            rate: sourceRate
        ))
        let sourceStart: Int
        let sourceEnd: Int
        switch edge {
        case .leading:
            sourceEnd = clip.sourceEndFrame
            sourceStart = max(0, sourceEnd - sourceCount)
        case .trailing:
            sourceStart = clip.sourceStartFrame
            let (requestedSourceEnd, overflow) = sourceStart.addingReportingOverflow(sourceCount)
            guard !overflow else { return nil }
            sourceEnd = min(clip.sourceMediaFrameCount, requestedSourceEnd)
        }
        var video: [NLETimelineClip] = []
        video.reserveCapacity(context.orderedVideo.count)
        for (index, current) in context.orderedVideo.enumerated() {
            if current.id == clipID {
                video.append(current.remapped(
                    timelineStartFrame: start,
                    timelineEndFrame: end,
                    sourceStartFrame: sourceStart,
                    sourceEndFrame: sourceEnd
                ))
                continue
            }
            guard followingShift != 0, index > targetIndex else {
                video.append(current)
                continue
            }
            let (shiftedStart, startOverflow) = current.timelineStartFrame
                .addingReportingOverflow(followingShift)
            let (shiftedEnd, endOverflow) = current.timelineEndFrame
                .addingReportingOverflow(followingShift)
            guard !startOverflow, !endOverflow, shiftedStart >= 0, shiftedEnd > shiftedStart else {
                return nil
            }
            video.append(current.remapped(
                timelineStartFrame: shiftedStart,
                timelineEndFrame: shiftedEnd
            ))
        }
        let output = replacingVideoTrack(in: context, with: video)
        return NLETrimResult(
            clipID: clipID,
            clips: output,
            edge: edge,
            direction: direction,
            appliedFrameDelta: applied,
            timelineStartFrame: start,
            timelineEndFrame: end,
            timelineTotalFrames: maximumTimelineEnd(in: output)
        )
    }

    private static func timelineFrames(
        sourceFrameCount: Int,
        sourceRate: FrameTimeRate,
        timelineRate: FrameTimeRate
    ) -> Int {
        FrameTimeQuantizer.frame(
            for: FrameTimeQuantizer.time(for: max(0, sourceFrameCount), rate: sourceRate),
            rate: timelineRate
        )
    }

    private static func replacingVideoTrack(
        in context: TrackContext,
        with videoClips: [NLETimelineClip],
        sortsAllTracks: Bool = false
    ) -> [NLETimelineClip] {
        if context.containsOnlyVideo { return videoClips }

        let originalVideoIDs = Set(context.orderedVideo.map(\.id))
        var replacementsByID: [String: NLETimelineClip] = [:]
        replacementsByID.reserveCapacity(videoClips.count)
        var additionsAfterID: [String: [NLETimelineClip]] = [:]
        var latestOriginalID: String?
        for clip in videoClips {
            if originalVideoIDs.contains(clip.id) {
                replacementsByID[clip.id] = clip
                latestOriginalID = clip.id
            } else if let latestOriginalID {
                additionsAfterID[latestOriginalID, default: []].append(clip)
            }
        }

        var output: [NLETimelineClip] = []
        output.reserveCapacity(context.allClips.count + additionsAfterID.count)
        for clip in context.allClips {
            guard clip.isVideo else {
                output.append(clip)
                continue
            }
            guard let replacement = replacementsByID[clip.id] else { continue }
            output.append(replacement)
            if let additions = additionsAfterID[clip.id] {
                output.append(contentsOf: additions)
            }
        }
        return sortsAllTracks ? output.sorted(by: canonicalTimelineOrder) : output
    }

    private static func canonicalTimelineOrder(
        _ lhs: NLETimelineClip,
        _ rhs: NLETimelineClip
    ) -> Bool {
        if lhs.trackOrder != rhs.trackOrder { return lhs.trackOrder < rhs.trackOrder }
        if lhs.trackType != rhs.trackType { return lhs.trackType < rhs.trackType }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.timelineEndFrame != rhs.timelineEndFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.id < rhs.id
    }

    @inline(__always)
    private static func maximumTimelineEnd(in clips: [NLETimelineClip]) -> Int {
        var maximum = 0
        for clip in clips where clip.timelineEndFrame > maximum {
            maximum = clip.timelineEndFrame
        }
        return maximum
    }

    private static func preservesNonVideoItems(
        before: [NLETimelineClip],
        after: [NLETimelineClip]
    ) -> Bool {
        if before.allSatisfy(\.isVideo) { return after.allSatisfy(\.isVideo) }
        let previous = before.filter { !$0.isVideo }
        let current = Dictionary(uniqueKeysWithValues: after.filter { !$0.isVideo }.map { ($0.id, $0) })
        return previous.count == current.count && previous.allSatisfy { current[$0.id] == $0 }
    }

    private static func uniqueSplitID(baseID: String, frame: Int, ids: Set<String>) -> String {
        let base = "\(baseID)_cut_\(frame)"
        guard ids.contains(base) else { return base }
        var suffix = 2
        while ids.contains("\(base)_\(suffix)") { suffix += 1 }
        return "\(base)_\(suffix)"
    }
}
