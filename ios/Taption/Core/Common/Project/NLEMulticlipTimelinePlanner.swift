import CoreGraphics
import Foundation

nonisolated enum NLEMulticlipTimelinePlanner {
    nonisolated struct MediaDraft: Equatable, Sendable {
        let sourceURL: URL?
        let displayName: String
        let duration: TimeInterval
        let fps: Double
        let sourceSize: CGSize?
        let kind: MediaAssetKind

        nonisolated init(
            sourceURL: URL?,
            displayName: String,
            duration: TimeInterval,
            fps: Double,
            sourceSize: CGSize? = nil,
            kind: MediaAssetKind = .video
        ) {
            self.sourceURL = sourceURL
            self.displayName = displayName
            self.duration = duration
            self.fps = fps
            self.sourceSize = sourceSize
            self.kind = kind
        }
    }

    nonisolated enum ClipNavigationDirection: Equatable, Sendable {
        case previous
        case next
    }

    nonisolated enum ClipAdjustmentEdge: Equatable, Sendable {
        case leading
        case trailing
    }

    nonisolated enum ClipAdjustmentDirection: Equatable, Sendable {
        case shorten
        case lengthen
    }

    nonisolated enum ClipJoinDirection: Equatable, Sendable {
        case previous
        case next
    }

    nonisolated enum ClipMoveDirection: Equatable, Sendable {
        case previous
        case next
    }

    nonisolated struct ClipFocusTarget: Equatable, Sendable {
        let clipID: String
        let frame: Int
        let time: TimeInterval
    }

    nonisolated struct ClipStripBlock: Equatable, Identifiable, Sendable {
        let id: String
        let displayName: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let leadingFraction: CGFloat
        let widthFraction: CGFloat
        let isSelected: Bool
    }

    nonisolated struct ClipDeletionResult: Equatable, Sendable {
        let deletedClipID: String
        let clips: [AISSProjectMappedClip]
        let focusedClipID: String?
        let focusFrame: Int
        let timelineTotalFrames: Int
    }

    nonisolated struct ClipSplitResult: Equatable, Sendable {
        let originalClipID: String
        let rightClipID: String
        let clips: [AISSProjectMappedClip]
        let splitFrame: Int
        let timelineTotalFrames: Int
    }

    nonisolated struct ClipAdjustmentAvailability: Equatable, Sendable {
        let clipID: String
        let frameCount: Int
        let minimumFrameCount: Int
        let previousGapFrames: Int
        let nextGapFrames: Int
        let canShortenLeading: Bool
        let canShortenTrailing: Bool
        let canLengthenLeading: Bool
        let canLengthenTrailing: Bool
    }

    nonisolated struct ClipMoveAvailability: Equatable, Sendable {
        let clipID: String
        let canMovePrevious: Bool
        let canMoveNext: Bool
    }

    nonisolated struct ClipAdjustmentResult: Equatable, Sendable {
        let clipID: String
        let clips: [AISSProjectMappedClip]
        let edge: ClipAdjustmentEdge
        let direction: ClipAdjustmentDirection
        let appliedFrameDelta: Int
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let timelineTotalFrames: Int
    }

    nonisolated struct ClipJoinResult: Equatable, Sendable {
        let keptClipID: String
        let removedClipID: String
        let leftClipID: String
        let rightClipID: String
        let clips: [AISSProjectMappedClip]
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let timelineTotalFrames: Int
    }

    nonisolated struct ClipMoveResult: Equatable, Sendable {
        let movedClipID: String
        let displacedClipID: String
        let direction: ClipMoveDirection
        let fromIndex: Int
        let toIndex: Int
        let clips: [AISSProjectMappedClip]
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let timelineTotalFrames: Int
    }

    nonisolated static func appendedClips(
        after existingClips: [AISSProjectMappedClip],
        mediaDrafts: [MediaDraft],
        timelineFPS: Double,
        timelineTrackID: String = "video_track_0",
        timelineTrackType: String = "video",
        timelineTrackOrder: Int = 0
    ) -> [AISSProjectMappedClip] {
        guard !mediaDrafts.isEmpty else { return [] }
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        var cursorFrame = appendStartFrame(
            existingClips: existingClips,
            timelineTrackID: timelineTrackID,
            timelineTrackType: timelineTrackType,
            timelineTrackOrder: timelineTrackOrder
        )
        let firstOrder = (existingClips.map(\.order).max() ?? -1) + 1

        return mediaDrafts.enumerated().map { index, draft in
            let sourceFPS = FrameClockSync.normalizeFPS(draft.fps)
            let duration = max(0, draft.duration.isFinite ? draft.duration : 0)
            let timelineFrameCount = max(1, FrameClockSync.frameCount(duration: duration, fps: normalizedTimelineFPS))
            let sourceFrameCount = max(1, FrameClockSync.frameCount(duration: duration, fps: sourceFPS))
            let startFrame = cursorFrame
            let endFrame = startFrame + timelineFrameCount
            cursorFrame = endFrame
            let order = firstOrder + index
            return AISSProjectMappedClip(
                id: stableClipID(order: order, draft: draft),
                timelineTrackID: timelineTrackID,
                timelineTrackType: timelineTrackType,
                timelineTrackOrder: timelineTrackOrder,
                order: order,
                kind: draft.kind,
                sourceURL: draft.sourceURL,
                displayName: draft.displayName,
                timelineStartFrame: startFrame,
                timelineEndFrame: endFrame,
                timelineStart: FrameClockSync.time(for: startFrame, fps: normalizedTimelineFPS),
                timelineEnd: FrameClockSync.time(for: endFrame, fps: normalizedTimelineFPS),
                sourceFrameCount: sourceFrameCount,
                sourceDuration: duration,
                sourceStartFrame: 0,
                sourceEndFrame: sourceFrameCount,
                sourceStart: 0,
                sourceEnd: duration,
                sourceMediaFrameCount: sourceFrameCount,
                sourceMediaDuration: duration,
                fps: sourceFPS,
                sourceSize: draft.sourceSize
            )
        }
    }

    nonisolated static func appending(
        mediaDrafts: [MediaDraft],
        to existingClips: [AISSProjectMappedClip],
        timelineFPS: Double,
        timelineTrackID: String = "video_track_0",
        timelineTrackType: String = "video",
        timelineTrackOrder: Int = 0
    ) -> [AISSProjectMappedClip] {
        existingClips + appendedClips(
            after: existingClips,
            mediaDrafts: mediaDrafts,
            timelineFPS: timelineFPS,
            timelineTrackID: timelineTrackID,
            timelineTrackType: timelineTrackType,
            timelineTrackOrder: timelineTrackOrder
        )
    }

    nonisolated static func focusTarget(
        for clipID: String,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipFocusTarget? {
        guard let clip = clips.first(where: { $0.id == clipID }) else { return nil }
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        return ClipFocusTarget(
            clipID: clip.id,
            frame: clip.timelineStartFrame,
            time: FrameClockSync.time(for: clip.timelineStartFrame, fps: normalizedFPS)
        )
    }

    nonisolated static func navigationTargetClipID(
        from clipID: String,
        direction: ClipNavigationDirection,
        in clips: [AISSProjectMappedClip]
    ) -> String? {
        guard let current = clips.first(where: { $0.id == clipID }) else { return nil }
        let ordered = orderedClips(onSameTrackAs: current, in: clips)
        guard let index = ordered.firstIndex(where: { $0.id == clipID }) else { return nil }
        switch direction {
        case .previous:
            return ordered[max(0, index - 1)].id
        case .next:
            return ordered[min(ordered.count - 1, index + 1)].id
        }
    }

    nonisolated static func moveAvailability(
        for clipID: String,
        in clips: [AISSProjectMappedClip]
    ) -> ClipMoveAvailability? {
        guard let current = clips.first(where: { $0.id == clipID }) else { return nil }
        let ordered = orderedClips(onSameTrackAs: current, in: clips)
        guard let index = ordered.firstIndex(where: { $0.id == clipID }) else { return nil }
        return ClipMoveAvailability(
            clipID: current.id,
            canMovePrevious: index > 0,
            canMoveNext: index + 1 < ordered.count
        )
    }

    nonisolated static func clipStripBlocks(
        for clips: [AISSProjectMappedClip],
        totalFrames: Int,
        selectedClipID: String?
    ) -> [ClipStripBlock] {
        let resolvedTotalFrames = max(totalFrames, clips.map(\.timelineEndFrame).max() ?? 0)
        guard resolvedTotalFrames > 0 else { return [] }
        return clips
            .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            .sorted { lhs, rhs in
                if lhs.timelineStartFrame == rhs.timelineStartFrame {
                    if lhs.timelineEndFrame == rhs.timelineEndFrame {
                        return lhs.id < rhs.id
                    }
                    return lhs.timelineEndFrame < rhs.timelineEndFrame
                }
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
            .compactMap { clip in
                let startFrame = min(max(0, clip.timelineStartFrame), resolvedTotalFrames)
                let endFrame = min(max(startFrame, clip.timelineEndFrame), resolvedTotalFrames)
                guard endFrame > startFrame else { return nil }
                let total = CGFloat(resolvedTotalFrames)
                return ClipStripBlock(
                    id: clip.id,
                    displayName: clip.displayName,
                    timelineStartFrame: startFrame,
                    timelineEndFrame: endFrame,
                    leadingFraction: CGFloat(startFrame) / total,
                    widthFraction: CGFloat(endFrame - startFrame) / total,
                    isSelected: clip.id == selectedClipID
                )
            }
    }

    nonisolated static func syncedClipID(
        at frame: Int,
        in clips: [AISSProjectMappedClip]
    ) -> String? {
        let ordered = clips
            .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            .sorted { lhs, rhs in
                if lhs.timelineStartFrame == rhs.timelineStartFrame {
                    return lhs.timelineEndFrame < rhs.timelineEndFrame
                }
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
        return ordered.first { clip in
            frame >= clip.timelineStartFrame && frame < clip.timelineEndFrame
        }?.id ?? ordered.last(where: { $0.timelineEndFrame == frame })?.id
    }

    nonisolated static func clipDeletionTargetID(
        selectedClipID: String?,
        currentFrame: Int,
        in clips: [AISSProjectMappedClip]
    ) -> String? {
        if let selectedClipID, clips.contains(where: { $0.id == selectedClipID }) {
            return selectedClipID
        }
        return syncedClipID(at: currentFrame, in: clips)
    }

    nonisolated static func deletingClip(
        targetClipID: String,
        from clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipDeletionResult? {
        guard let deletedClip = clips.first(where: { $0.id == targetClipID }) else {
            return nil
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let deletedFrameCount = max(0, deletedClip.timelineEndFrame - deletedClip.timelineStartFrame)
        var remaining: [AISSProjectMappedClip] = []
        remaining.reserveCapacity(max(0, clips.count - 1))

        for clip in clips where clip.id != targetClipID {
            let isSameTimelineTrack =
                clip.timelineTrackID == deletedClip.timelineTrackID &&
                clip.timelineTrackType == deletedClip.timelineTrackType &&
                clip.timelineTrackOrder == deletedClip.timelineTrackOrder
            let shouldShift = isSameTimelineTrack && clip.timelineStartFrame >= deletedClip.timelineEndFrame
            if shouldShift {
                remaining.append(
                    remappingClip(
                        clip,
                        timelineStartFrame: max(0, clip.timelineStartFrame - deletedFrameCount),
                        timelineEndFrame: max(0, clip.timelineEndFrame - deletedFrameCount),
                        timelineFPS: normalizedFPS
                    )
                )
            } else {
                remaining.append(clip)
            }
        }

        let focusedClip = focusClipAfterDeletion(
            deletedClip: deletedClip,
            remainingClips: remaining
        )
        let focusFrame = focusedClip?.timelineStartFrame
            ?? max(0, min(deletedClip.timelineStartFrame, remaining.map(\.timelineEndFrame).max() ?? 0))
        return ClipDeletionResult(
            deletedClipID: targetClipID,
            clips: remaining,
            focusedClipID: focusedClip?.id,
            focusFrame: focusFrame,
            timelineTotalFrames: remaining.map(\.timelineEndFrame).max() ?? 0
        )
    }

    nonisolated static func splittingClip(
        targetClipID: String,
        at requestedSplitFrame: Int,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        minimumSideFrames: Int = 1
    ) -> ClipSplitResult? {
        guard let index = clips.firstIndex(where: { $0.id == targetClipID }) else {
            return nil
        }
        let target = clips[index]
        let minimumFrames = max(1, minimumSideFrames)
        guard let splitFrame = clipSplitFrame(
            currentFrame: requestedSplitFrame,
            clipStartFrame: target.timelineStartFrame,
            clipEndFrame: target.timelineEndFrame,
            minimumSideFrames: minimumFrames
        ) else {
            return nil
        }
        guard target.sourceEndFrame - target.sourceStartFrame >= 2 else {
            return nil
        }

        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let sourceFPS = FrameClockSync.normalizeFPS(target.fps)
        let leftTimelineDuration = FrameClockSync.time(
            for: splitFrame - target.timelineStartFrame,
            fps: normalizedFPS
        )
        var updated: [AISSProjectMappedClip] = []
        updated.reserveCapacity(clips.count + 1)
        let rightID = uniqueSplitClipID(
            baseClipID: target.id,
            splitFrame: splitFrame,
            existingIDs: Set(clips.map(\.id))
        )
        let requestedLeftSourceCount = max(1, FrameClockSync.frameCount(duration: leftTimelineDuration, fps: sourceFPS))
        let sourceSplitFrame = min(
            max(target.sourceStartFrame + 1, target.sourceStartFrame + requestedLeftSourceCount),
            max(target.sourceStartFrame + 1, target.sourceEndFrame - 1)
        )
        let leftSourceCount = max(1, sourceSplitFrame - target.sourceStartFrame)
        let rightSourceCount = max(1, target.sourceEndFrame - sourceSplitFrame)
        for (currentIndex, clip) in clips.enumerated() {
            guard currentIndex != index else {
                updated.append(
                    remappingClip(
                        target,
                        order: target.order,
                        timelineStartFrame: target.timelineStartFrame,
                        timelineEndFrame: splitFrame,
                        sourceFrameCount: leftSourceCount,
                        sourceDuration: FrameClockSync.time(for: leftSourceCount, fps: sourceFPS),
                        sourceStartFrame: target.sourceStartFrame,
                        sourceEndFrame: sourceSplitFrame,
                        timelineFPS: normalizedFPS
                    )
                )
                updated.append(
                    remappingClip(
                        target,
                        id: rightID,
                        order: target.order + 1,
                        timelineStartFrame: splitFrame,
                        timelineEndFrame: target.timelineEndFrame,
                        sourceFrameCount: rightSourceCount,
                        sourceDuration: FrameClockSync.time(for: rightSourceCount, fps: sourceFPS),
                        sourceStartFrame: sourceSplitFrame,
                        sourceEndFrame: target.sourceEndFrame,
                        timelineFPS: normalizedFPS
                    )
                )
                continue
            }
            let isSameTimelineTrack =
                clip.timelineTrackID == target.timelineTrackID &&
                clip.timelineTrackType == target.timelineTrackType &&
                clip.timelineTrackOrder == target.timelineTrackOrder
            let adjustedOrder = isSameTimelineTrack && clip.order > target.order
                ? clip.order + 1
                : clip.order
            updated.append(
                adjustedOrder == clip.order
                    ? clip
                    : remappingClip(
                        clip,
                        order: adjustedOrder,
                        timelineStartFrame: clip.timelineStartFrame,
                        timelineEndFrame: clip.timelineEndFrame,
                        timelineFPS: normalizedFPS
                    )
            )
        }

        return ClipSplitResult(
            originalClipID: target.id,
            rightClipID: rightID,
            clips: updated,
            splitFrame: splitFrame,
            timelineTotalFrames: updated.map(\.timelineEndFrame).max() ?? 0
        )
    }

    nonisolated static func adjustmentAvailability(
        for clipID: String,
        in clips: [AISSProjectMappedClip],
        minimumFrameCount: Int = 1
    ) -> ClipAdjustmentAvailability? {
        guard let clip = clips.first(where: { $0.id == clipID }) else { return nil }
        let minimumFrames = max(1, minimumFrameCount)
        let frameCount = max(0, clip.timelineEndFrame - clip.timelineStartFrame)
        let sameTrack = orderedClips(onSameTrackAs: clip, in: clips)
        guard let index = sameTrack.firstIndex(where: { $0.id == clipID }) else { return nil }
        let previousGapFrames: Int
        if index > 0 {
            previousGapFrames = max(0, clip.timelineStartFrame - sameTrack[index - 1].timelineEndFrame)
        } else {
            previousGapFrames = max(0, clip.timelineStartFrame)
        }
        let nextGapFrames: Int
        if index + 1 < sameTrack.count {
            nextGapFrames = max(0, sameTrack[index + 1].timelineStartFrame - clip.timelineEndFrame)
        } else {
            nextGapFrames = 0
        }
        let canShorten = frameCount > minimumFrames
        let hasLeadingSourceCapacity = clip.sourceStartFrame > 0
        let hasTrailingSourceCapacity = clip.sourceEndFrame < clip.sourceMediaFrameCount
        return ClipAdjustmentAvailability(
            clipID: clip.id,
            frameCount: frameCount,
            minimumFrameCount: minimumFrames,
            previousGapFrames: previousGapFrames,
            nextGapFrames: nextGapFrames,
            canShortenLeading: canShorten,
            canShortenTrailing: canShorten,
            canLengthenLeading: previousGapFrames > 0 && hasLeadingSourceCapacity,
            canLengthenTrailing: nextGapFrames > 0 && hasTrailingSourceCapacity
        )
    }

    nonisolated static func adjustingClip(
        clipID: String,
        edge: ClipAdjustmentEdge,
        direction: ClipAdjustmentDirection,
        frameDelta requestedFrameDelta: Int,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        minimumFrameCount: Int = 1
    ) -> ClipAdjustmentResult? {
        guard requestedFrameDelta > 0,
              let index = clips.firstIndex(where: { $0.id == clipID }),
              let availability = adjustmentAvailability(
                for: clipID,
                in: clips,
                minimumFrameCount: minimumFrameCount
              ) else {
            return nil
        }
        let clip = clips[index]
        let minimumFrames = max(1, minimumFrameCount)
        let currentStart = clip.timelineStartFrame
        let currentEnd = clip.timelineEndFrame
        let currentFrameCount = max(0, currentEnd - currentStart)
        var newStart = currentStart
        var newEnd = currentEnd
        let appliedDelta: Int
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let sourceFPS = FrameClockSync.normalizeFPS(clip.fps)

        switch (edge, direction) {
        case (.leading, .shorten):
            guard availability.canShortenLeading else { return nil }
            let maximumDelta = max(0, currentFrameCount - minimumFrames)
            appliedDelta = min(requestedFrameDelta, maximumDelta)
            guard appliedDelta > 0 else { return nil }
            newStart = currentStart + appliedDelta
        case (.trailing, .shorten):
            guard availability.canShortenTrailing else { return nil }
            let maximumDelta = max(0, currentFrameCount - minimumFrames)
            appliedDelta = min(requestedFrameDelta, maximumDelta)
            guard appliedDelta > 0 else { return nil }
            newEnd = currentEnd - appliedDelta
        case (.leading, .lengthen):
            guard availability.canLengthenLeading else { return nil }
            let sourceAvailableFrames = timelineFrames(
                forSourceFrameCount: clip.sourceStartFrame,
                sourceFPS: sourceFPS,
                timelineFPS: normalizedFPS
            )
            appliedDelta = min(requestedFrameDelta, availability.previousGapFrames, sourceAvailableFrames)
            guard appliedDelta > 0 else { return nil }
            newStart = currentStart - appliedDelta
        case (.trailing, .lengthen):
            guard availability.canLengthenTrailing else { return nil }
            let sourceAvailableFrames = timelineFrames(
                forSourceFrameCount: max(0, clip.sourceMediaFrameCount - clip.sourceEndFrame),
                sourceFPS: sourceFPS,
                timelineFPS: normalizedFPS
            )
            appliedDelta = min(requestedFrameDelta, availability.nextGapFrames, sourceAvailableFrames)
            guard appliedDelta > 0 else { return nil }
            newEnd = currentEnd + appliedDelta
        }

        guard newEnd - newStart >= minimumFrames else { return nil }
        let timelineDuration = FrameClockSync.time(for: newEnd - newStart, fps: normalizedFPS)
        let newSourceFrameCount = max(1, FrameClockSync.frameCount(duration: timelineDuration, fps: sourceFPS))
        let newSourceStartFrame: Int
        let newSourceEndFrame: Int
        switch edge {
        case .leading:
            newSourceEndFrame = clip.sourceEndFrame
            newSourceStartFrame = max(0, newSourceEndFrame - newSourceFrameCount)
        case .trailing:
            newSourceStartFrame = clip.sourceStartFrame
            newSourceEndFrame = min(clip.sourceMediaFrameCount, newSourceStartFrame + newSourceFrameCount)
        }
        var updated = clips
        updated[index] = remappingClip(
            clip,
            timelineStartFrame: newStart,
            timelineEndFrame: newEnd,
            sourceFrameCount: max(1, newSourceEndFrame - newSourceStartFrame),
            sourceDuration: FrameClockSync.time(for: max(1, newSourceEndFrame - newSourceStartFrame), fps: sourceFPS),
            sourceStartFrame: newSourceStartFrame,
            sourceEndFrame: newSourceEndFrame,
            timelineFPS: normalizedFPS
        )
        return ClipAdjustmentResult(
            clipID: clip.id,
            clips: updated,
            edge: edge,
            direction: direction,
            appliedFrameDelta: appliedDelta,
            timelineStartFrame: newStart,
            timelineEndFrame: newEnd,
            timelineTotalFrames: updated.map(\.timelineEndFrame).max() ?? 0
        )
    }

    nonisolated static func joiningAdjacentClip(
        clipID: String,
        direction: ClipJoinDirection,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipJoinResult? {
        guard let current = clips.first(where: { $0.id == clipID }) else { return nil }
        let sameTrack = orderedClips(onSameTrackAs: current, in: clips)
        guard let sameTrackIndex = sameTrack.firstIndex(where: { $0.id == clipID }) else {
            return nil
        }
        let neighbor: AISSProjectMappedClip
        switch direction {
        case .previous:
            guard sameTrackIndex > 0 else { return nil }
            neighbor = sameTrack[sameTrackIndex - 1]
        case .next:
            guard sameTrackIndex + 1 < sameTrack.count else { return nil }
            neighbor = sameTrack[sameTrackIndex + 1]
        }

        let left = current.timelineStartFrame <= neighbor.timelineStartFrame ? current : neighbor
        let right = left.id == current.id ? neighbor : current
        guard left.timelineEndFrame == right.timelineStartFrame,
              canHealJoin(left, right) else {
            return nil
        }

        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let sourceFPS = FrameClockSync.normalizeFPS(left.fps)
        let joinedSourceFrameCount = max(1, right.sourceEndFrame - left.sourceStartFrame)
        let joinedDuration = FrameClockSync.time(for: joinedSourceFrameCount, fps: sourceFPS)
        let joinedClip = remappingClip(
            left,
            timelineStartFrame: left.timelineStartFrame,
            timelineEndFrame: right.timelineEndFrame,
            sourceFrameCount: joinedSourceFrameCount,
            sourceDuration: joinedDuration,
            sourceStartFrame: left.sourceStartFrame,
            sourceEndFrame: right.sourceEndFrame,
            timelineFPS: normalizedFPS
        )
        let updated = clips.compactMap { clip -> AISSProjectMappedClip? in
            if clip.id == left.id {
                return joinedClip
            }
            if clip.id == right.id {
                return nil
            }
            let isSameTimelineTrack =
                clip.timelineTrackID == left.timelineTrackID &&
                clip.timelineTrackType == left.timelineTrackType &&
                clip.timelineTrackOrder == left.timelineTrackOrder
            let adjustedOrder = isSameTimelineTrack && clip.order > right.order
                ? clip.order - 1
                : clip.order
            guard adjustedOrder != clip.order else { return clip }
            return remappingClip(
                clip,
                order: adjustedOrder,
                timelineStartFrame: clip.timelineStartFrame,
                timelineEndFrame: clip.timelineEndFrame,
                timelineFPS: normalizedFPS
            )
        }

        return ClipJoinResult(
            keptClipID: left.id,
            removedClipID: right.id,
            leftClipID: left.id,
            rightClipID: right.id,
            clips: updated,
            timelineStartFrame: left.timelineStartFrame,
            timelineEndFrame: right.timelineEndFrame,
            timelineTotalFrames: updated.map(\.timelineEndFrame).max() ?? 0
        )
    }

    nonisolated static func movingClip(
        clipID: String,
        direction: ClipMoveDirection,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipMoveResult? {
        guard let current = clips.first(where: { $0.id == clipID }) else { return nil }
        let sameTrack = orderedClips(onSameTrackAs: current, in: clips)
        guard let sameTrackIndex = sameTrack.firstIndex(where: { $0.id == clipID }) else {
            return nil
        }
        let neighbor: AISSProjectMappedClip
        switch direction {
        case .previous:
            guard sameTrackIndex > 0 else { return nil }
            neighbor = sameTrack[sameTrackIndex - 1]
        case .next:
            guard sameTrackIndex + 1 < sameTrack.count else { return nil }
            neighbor = sameTrack[sameTrackIndex + 1]
        }

        let left = current.timelineStartFrame <= neighbor.timelineStartFrame ? current : neighbor
        let right = left.id == current.id ? neighbor : current
        let leftFrameCount = max(1, left.timelineEndFrame - left.timelineStartFrame)
        let rightFrameCount = max(1, right.timelineEndFrame - right.timelineStartFrame)
        let gapFrames = max(0, right.timelineStartFrame - left.timelineEndFrame)
        let groupStartFrame = min(left.timelineStartFrame, right.timelineStartFrame)
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)

        let movedFrameCount = current.id == left.id ? leftFrameCount : rightFrameCount
        let displacedFrameCount = neighbor.id == left.id ? leftFrameCount : rightFrameCount
        let displacedStartFrame: Int
        let movedStartFrame: Int
        switch direction {
        case .previous:
            movedStartFrame = groupStartFrame
            displacedStartFrame = movedStartFrame + movedFrameCount + gapFrames
        case .next:
            displacedStartFrame = groupStartFrame
            movedStartFrame = displacedStartFrame + displacedFrameCount + gapFrames
        }
        let movedEndFrame = movedStartFrame + movedFrameCount
        let displacedEndFrame = displacedStartFrame + displacedFrameCount

        let movedClip = remappingClip(
            current,
            order: neighbor.order,
            timelineStartFrame: movedStartFrame,
            timelineEndFrame: movedEndFrame,
            timelineFPS: normalizedFPS
        )
        let displacedClip = remappingClip(
            neighbor,
            order: current.order,
            timelineStartFrame: displacedStartFrame,
            timelineEndFrame: displacedEndFrame,
            timelineFPS: normalizedFPS
        )
        let updated = clips
            .map { clip -> AISSProjectMappedClip in
                if clip.id == current.id { return movedClip }
                if clip.id == neighbor.id { return displacedClip }
                return clip
            }
            .sorted(by: timelineSort)

        return ClipMoveResult(
            movedClipID: current.id,
            displacedClipID: neighbor.id,
            direction: direction,
            fromIndex: sameTrackIndex,
            toIndex: direction == .previous ? sameTrackIndex - 1 : sameTrackIndex + 1,
            clips: updated,
            timelineStartFrame: movedStartFrame,
            timelineEndFrame: movedEndFrame,
            timelineTotalFrames: updated.map(\.timelineEndFrame).max() ?? 0
        )
    }

    private nonisolated static func appendStartFrame(
        existingClips: [AISSProjectMappedClip],
        timelineTrackID: String,
        timelineTrackType: String,
        timelineTrackOrder: Int
    ) -> Int {
        let targetTrackClips = existingClips.filter {
            $0.timelineTrackID == timelineTrackID &&
                $0.timelineTrackType == timelineTrackType &&
                $0.timelineTrackOrder == timelineTrackOrder
        }
        return (targetTrackClips.isEmpty ? existingClips : targetTrackClips)
            .map(\.timelineEndFrame)
            .max() ?? 0
    }

    private nonisolated static func orderedClips(
        onSameTrackAs current: AISSProjectMappedClip,
        in clips: [AISSProjectMappedClip]
    ) -> [AISSProjectMappedClip] {
        clips
            .filter {
                $0.timelineTrackID == current.timelineTrackID &&
                    $0.timelineTrackType == current.timelineTrackType &&
                    $0.timelineTrackOrder == current.timelineTrackOrder
            }
            .sorted { lhs, rhs in
                if lhs.timelineStartFrame == rhs.timelineStartFrame {
                    if lhs.timelineEndFrame == rhs.timelineEndFrame {
                        return lhs.id < rhs.id
                    }
                    return lhs.timelineEndFrame < rhs.timelineEndFrame
                }
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
    }

    private nonisolated static func timelineSort(
        lhs: AISSProjectMappedClip,
        rhs: AISSProjectMappedClip
    ) -> Bool {
        if lhs.timelineTrackOrder == rhs.timelineTrackOrder {
            if lhs.timelineTrackType == rhs.timelineTrackType {
                if lhs.timelineStartFrame == rhs.timelineStartFrame {
                    if lhs.timelineEndFrame == rhs.timelineEndFrame {
                        return lhs.id < rhs.id
                    }
                    return lhs.timelineEndFrame < rhs.timelineEndFrame
                }
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
            return lhs.timelineTrackType < rhs.timelineTrackType
        }
        return lhs.timelineTrackOrder < rhs.timelineTrackOrder
    }

    private nonisolated static func focusClipAfterDeletion(
        deletedClip: AISSProjectMappedClip,
        remainingClips: [AISSProjectMappedClip]
    ) -> AISSProjectMappedClip? {
        let sameTrack = remainingClips
            .filter {
                $0.timelineTrackID == deletedClip.timelineTrackID &&
                    $0.timelineTrackType == deletedClip.timelineTrackType &&
                    $0.timelineTrackOrder == deletedClip.timelineTrackOrder
            }
            .sorted { lhs, rhs in
                if lhs.timelineStartFrame == rhs.timelineStartFrame {
                    return lhs.timelineEndFrame < rhs.timelineEndFrame
                }
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
        return sameTrack.first { $0.timelineStartFrame >= deletedClip.timelineStartFrame }
            ?? sameTrack.last
            ?? remainingClips.sorted { $0.timelineStartFrame < $1.timelineStartFrame }.last
    }

    private nonisolated static func remappingClip(
        _ clip: AISSProjectMappedClip,
        id: String? = nil,
        order: Int? = nil,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        sourceFrameCount: Int? = nil,
        sourceDuration: TimeInterval? = nil,
        sourceStartFrame: Int? = nil,
        sourceEndFrame: Int? = nil,
        timelineFPS: Double
    ) -> AISSProjectMappedClip {
        let resolvedSourceStartFrame = sourceStartFrame ?? clip.sourceStartFrame
        let resolvedSourceEndFrame = sourceEndFrame ?? clip.sourceEndFrame
        let resolvedSourceFrameCount = sourceFrameCount ?? max(1, resolvedSourceEndFrame - resolvedSourceStartFrame)
        let resolvedSourceDuration = sourceDuration ?? FrameClockSync.time(
            for: resolvedSourceFrameCount,
            fps: FrameClockSync.normalizeFPS(clip.fps)
        )
        return AISSProjectMappedClip(
            id: id ?? clip.id,
            timelineTrackID: clip.timelineTrackID,
            timelineTrackType: clip.timelineTrackType,
            timelineTrackOrder: clip.timelineTrackOrder,
            order: order ?? clip.order,
            kind: clip.kind,
            sourceURL: clip.sourceURL,
            displayName: clip.displayName,
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: FrameClockSync.time(for: timelineStartFrame, fps: timelineFPS),
            timelineEnd: FrameClockSync.time(for: timelineEndFrame, fps: timelineFPS),
            sourceFrameCount: resolvedSourceFrameCount,
            sourceDuration: resolvedSourceDuration,
            sourceStartFrame: resolvedSourceStartFrame,
            sourceEndFrame: resolvedSourceEndFrame,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceMediaDuration: clip.sourceMediaDuration,
            fps: clip.fps,
            sourceSize: clip.sourceSize
        )
    }

    private nonisolated static func canHealJoin(
        _ left: AISSProjectMappedClip,
        _ right: AISSProjectMappedClip
    ) -> Bool {
        left.kind == right.kind &&
            left.timelineTrackID == right.timelineTrackID &&
            left.timelineTrackType == right.timelineTrackType &&
            left.timelineTrackOrder == right.timelineTrackOrder &&
            left.sourceURL == right.sourceURL &&
            left.displayName == right.displayName &&
            left.sourceEndFrame == right.sourceStartFrame &&
            left.sourceMediaFrameCount == right.sourceMediaFrameCount &&
            FrameClockSync.normalizeFPS(left.fps) == FrameClockSync.normalizeFPS(right.fps) &&
            (right.id.hasPrefix("\(left.id)_cut_") || left.id.hasPrefix("\(right.id)_cut_"))
    }

    private nonisolated static func timelineFrames(
        forSourceFrameCount sourceFrameCount: Int,
        sourceFPS: Double,
        timelineFPS: Double
    ) -> Int {
        let sourceDuration = FrameClockSync.time(
            for: max(0, sourceFrameCount),
            fps: FrameClockSync.normalizeFPS(sourceFPS)
        )
        return max(0, FrameClockSync.frameCount(duration: sourceDuration, fps: FrameClockSync.normalizeFPS(timelineFPS)))
    }

    private nonisolated static func uniqueSplitClipID(
        baseClipID: String,
        splitFrame: Int,
        existingIDs: Set<String>
    ) -> String {
        let base = "\(baseClipID)_cut_\(splitFrame)"
        guard existingIDs.contains(base) else { return base }
        var suffix = 2
        while existingIDs.contains("\(base)_\(suffix)") {
            suffix += 1
        }
        return "\(base)_\(suffix)"
    }

    private nonisolated static func clipSplitFrame(
        currentFrame: Int,
        clipStartFrame: Int,
        clipEndFrame: Int,
        minimumSideFrames: Int
    ) -> Int? {
        let minimumFrames = max(1, minimumSideFrames)
        guard clipEndFrame - clipStartFrame >= minimumFrames * 2 else {
            return nil
        }
        let lowerBound = clipStartFrame + minimumFrames
        let upperBound = clipEndFrame - minimumFrames
        guard currentFrame >= lowerBound, currentFrame <= upperBound else {
            return nil
        }
        return currentFrame
    }

    private nonisolated static func stableClipID(order: Int, draft: MediaDraft) -> String {
        let source = draft.sourceURL?.deletingPathExtension().lastPathComponent ??
            (draft.displayName as NSString).deletingPathExtension
        let slug = source
            .lowercased()
            .map { character -> Character in
                character.isASCII && (character.isLetter || character.isNumber) ? character : "_"
            }
            .reduce(into: "") { partial, character in
                if character != "_" || partial.last != "_" {
                    partial.append(character)
                }
            }
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let safeSlug = slug.isEmpty ? "media" : String(slug.prefix(32))
        return "clip_\(order)_\(safeSlug)"
    }
}
