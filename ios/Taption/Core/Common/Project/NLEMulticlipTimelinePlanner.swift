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
        /// True when the cut at this clip's trailing edge can be deleted — i.e.
        /// the next clip is the SAME source video and exactly contiguous
        /// (`canHealJoin`), so the boundary can be removed to merge them back
        /// into one clip (owner 349: delete a video-analysis cut boundary).
        var deletableTrailingBoundary: Bool = false
    }

    nonisolated struct SyncedClipIndex: Equatable, Sendable {
        private let orderedClips: [ClipWindow]
        private let maxEndFramePrefix: [Int]
        private let lastClipIDByEndFrame: [Int: String]
        private let clipsByID: [String: AISSProjectMappedClip]

        nonisolated init(clips: [AISSProjectMappedClip]) {
            let orderedVideoClips = Self.orderedVideoClips(from: clips)
            orderedClips = orderedVideoClips.map(ClipWindow.init)

            var prefix: [Int] = []
            prefix.reserveCapacity(orderedClips.count)
            var runningMaximum = Int.min
            for clip in orderedClips {
                runningMaximum = max(runningMaximum, clip.timelineEndFrame)
                prefix.append(runningMaximum)
            }
            maxEndFramePrefix = prefix

            var boundaryIDs: [Int: String] = [:]
            boundaryIDs.reserveCapacity(orderedClips.count)
            for clip in orderedClips {
                // Preserve the former `last(where: end == frame)` fallback.
                boundaryIDs[clip.timelineEndFrame] = clip.id
            }
            lastClipIDByEndFrame = boundaryIDs

            var idMap: [String: AISSProjectMappedClip] = [:]
            idMap.reserveCapacity(orderedVideoClips.count)
            for clip in orderedVideoClips {
                idMap[clip.id] = clip
            }
            clipsByID = idMap
        }

        nonisolated var clipCount: Int {
            orderedClips.count
        }

        nonisolated func syncedClipID(at frame: Int) -> String? {
            guard !orderedClips.isEmpty else { return nil }
            var offset = lastIndexStarting(atOrBefore: frame)
            var earliestContainingID: String?
            while offset >= 0 {
                // No interval at or before this offset can reach `frame`.
                if maxEndFramePrefix[offset] <= frame { break }
                let clip = orderedClips[offset]
                if frame >= clip.timelineStartFrame && frame < clip.timelineEndFrame {
                    // Walking backward and replacing preserves the former
                    // sorted `first(where:)` winner when clips overlap.
                    earliestContainingID = clip.id
                }
                offset -= 1
            }
            return earliestContainingID ?? lastClipIDByEndFrame[frame]
        }

        nonisolated func clip(id: String) -> AISSProjectMappedClip? {
            clipsByID[id]
        }

        private nonisolated static func orderedVideoClips(
            from clips: [AISSProjectMappedClip]
        ) -> [AISSProjectMappedClip] {
            clips
                .filter(isVideoTimelineClip)
                .sorted(by: syncedClipSort)
        }

        private nonisolated func lastIndexStarting(atOrBefore frame: Int) -> Int {
            var low = 0
            var high = orderedClips.count
            while low < high {
                let middle = low + (high - low) / 2
                if orderedClips[middle].timelineStartFrame <= frame {
                    low = middle + 1
                } else {
                    high = middle
                }
            }
            return low - 1
        }

        private nonisolated struct ClipWindow: Equatable, Sendable {
            let id: String
            let timelineStartFrame: Int
            let timelineEndFrame: Int

            nonisolated init(_ clip: AISSProjectMappedClip) {
                id = clip.id
                timelineStartFrame = clip.timelineStartFrame
                timelineEndFrame = clip.timelineEndFrame
            }
        }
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
        /// Exact trailing-edge source-lengthen room in timeline frames — the
        /// same `min(requested, …)` ceiling `adjustingClip` applies when the
        /// trailing edge lengthens (`sourceMediaFrameCount − sourceEndFrame`
        /// converted to timeline frames). The clip-boundary ghost preview clamps
        /// the trailing shadow to `end + trailingLengthenRoomFrames`, so the
        /// shadow lands exactly where the release commit does (owner 2026-07-11
        /// "클립 경계 그림자 프리뷰"). The leading boundary needs no analogous
        /// field: its earliest reach is bounded by `previousGapFrames` (a
        /// leading-lengthen drag closes the preceding gap; lengthening past the
        /// gap ripples the trailing end, never the leading boundary).
        let trailingLengthenRoomFrames: Int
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

    nonisolated struct ClipPreviousGapSnapResult: Equatable, Sendable {
        let clipID: String
        let clips: [AISSProjectMappedClip]
        let previousClipID: String
        let removedGapStartFrame: Int
        let removedGapEndFrame: Int
        let removedGapFrameCount: Int
        let originalTimelineStartFrame: Int
        let originalTimelineEndFrame: Int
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

    nonisolated struct ClipMergeProposal: Equatable, Identifiable, Sendable {
        enum Target: String, Sendable {
            case previous
            case next
        }

        let clipID: String
        let coveredClipID: String
        let keepClipID: String
        let leftClipID: String
        let rightClipID: String
        let target: Target
        let edge: ClipAdjustmentEdge
        let proposedStartFrame: Int
        let proposedEndFrame: Int
        let allowsMerge: Bool
        let allowsOverwrite: Bool

        var id: String {
            [
                clipID,
                coveredClipID,
                target.rawValue,
                String(proposedStartFrame),
                String(proposedEndFrame)
            ].joined(separator: "|")
        }

        var joinDirection: ClipJoinDirection {
            target == .previous ? .previous : .next
        }
    }

    nonisolated struct ClipJoinBoundaryTarget: Equatable, Sendable {
        let selectedClipID: String
        let leftClipID: String
        let rightClipID: String
        let boundaryFrame: Int
        let frameDistance: Int
        let edge: ClipAdjustmentEdge
        let joinDirection: ClipJoinDirection
    }

    nonisolated struct ClipOverwriteResult: Equatable, Sendable {
        let keptClipID: String
        let removedClipID: String
        let clips: [AISSProjectMappedClip]
        let proposedStartFrame: Int
        let proposedEndFrame: Int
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
                sourceSize: draft.sourceSize,
                // Fresh lineage per media-add (KPD-154 #5): re-adding the same
                // file mints a new instance, so its subtitles stay independent
                // of the earlier instance's.
                sourceInstanceID: UUID().uuidString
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
        let videoClips = clips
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
        return videoClips.enumerated().compactMap { index, clip in
            let startFrame = min(max(0, clip.timelineStartFrame), resolvedTotalFrames)
            let endFrame = min(max(startFrame, clip.timelineEndFrame), resolvedTotalFrames)
            guard endFrame > startFrame else { return nil }
            let total = CGFloat(resolvedTotalFrames)
            // The trailing cut is deletable when the next clip ON THE SAME TRACK
            // is the same source video and exactly contiguous — the join heals
            // them into one. Pair per-track (the merge engine groups per-track);
            // a cross-track clip that interleaves by start-frame is not the
            // neighbor. For a single video track this is just `videoClips[index+1]`.
            let deletableTrailingBoundary: Bool = {
                guard let next = videoClips[(index + 1)...].first(where: {
                    $0.timelineTrackID == clip.timelineTrackID
                }) else { return false }
                return next.timelineStartFrame == clip.timelineEndFrame
                    && canHealJoin(clip, next)
            }()
            return ClipStripBlock(
                id: clip.id,
                displayName: clip.displayName,
                timelineStartFrame: startFrame,
                timelineEndFrame: endFrame,
                leadingFraction: CGFloat(startFrame) / total,
                widthFraction: CGFloat(endFrame - startFrame) / total,
                isSelected: clip.id == selectedClipID,
                deletableTrailingBoundary: deletableTrailingBoundary
            )
        }
    }

    nonisolated static func syncedClipID(
        at frame: Int,
        in clips: [AISSProjectMappedClip]
    ) -> String? {
        SyncedClipIndex(clips: clips).syncedClipID(at: frame)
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
        timelineFPS: Double = FrameClockSync.defaultFPS,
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
        // Exact trailing source-lengthen room in timeline frames, mirroring the
        // `sourceAvailableFrames` ceiling `adjustingClip` applies for a trailing
        // lengthen — so the ghost preview clamps to the same commit destination.
        let trailingLengthenRoomFrames = timelineFrames(
            forSourceFrameCount: max(0, clip.sourceMediaFrameCount - clip.sourceEndFrame),
            sourceFPS: FrameClockSync.normalizeFPS(clip.fps),
            timelineFPS: FrameClockSync.normalizeFPS(timelineFPS)
        )
        let leadingProposal = clipMergeProposal(
            clipID: clipID,
            edge: .leading,
            in: clips,
            timelineFPS: timelineFPS
        )
        let trailingProposal = clipMergeProposal(
            clipID: clipID,
            edge: .trailing,
            in: clips,
            timelineFPS: timelineFPS
        )
        return ClipAdjustmentAvailability(
            clipID: clip.id,
            frameCount: frameCount,
            minimumFrameCount: minimumFrames,
            previousGapFrames: previousGapFrames,
            nextGapFrames: nextGapFrames,
            canShortenLeading: canShorten,
            canShortenTrailing: canShorten,
            canLengthenLeading: hasLeadingSourceCapacity || leadingProposal != nil,
            canLengthenTrailing: hasTrailingSourceCapacity || trailingProposal != nil,
            trailingLengthenRoomFrames: trailingLengthenRoomFrames
        )
    }

    nonisolated static func snappingClipToPreviousGap(
        clipID: String,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipPreviousGapSnapResult? {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return nil }
        let clip = clips[index]
        let sameTrack = orderedClips(onSameTrackAs: clip, in: clips)
        guard let sameTrackIndex = sameTrack.firstIndex(where: { $0.id == clipID }),
              sameTrackIndex > 0 else {
            return nil
        }
        let previous = sameTrack[sameTrackIndex - 1]
        let gapFrames = max(0, clip.timelineStartFrame - previous.timelineEndFrame)
        guard gapFrames > 0 else { return nil }

        let newStartFrame = previous.timelineEndFrame
        let newEndFrame = max(newStartFrame, clip.timelineEndFrame - gapFrames)
        var updated = clips
        updated[index] = remappingClip(
            clip,
            timelineStartFrame: newStartFrame,
            timelineEndFrame: newEndFrame,
            sourceFrameCount: clip.sourceFrameCount,
            sourceDuration: clip.sourceDuration,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            timelineFPS: FrameClockSync.normalizeFPS(timelineFPS)
        )

        return ClipPreviousGapSnapResult(
            clipID: clip.id,
            clips: updated,
            previousClipID: previous.id,
            removedGapStartFrame: previous.timelineEndFrame,
            removedGapEndFrame: clip.timelineStartFrame,
            removedGapFrameCount: gapFrames,
            originalTimelineStartFrame: clip.timelineStartFrame,
            originalTimelineEndFrame: clip.timelineEndFrame,
            timelineStartFrame: newStartFrame,
            timelineEndFrame: newEndFrame,
            timelineTotalFrames: updated.map(\.timelineEndFrame).max() ?? 0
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
              let index = clips.firstIndex(where: { $0.id == clipID }) else {
            return nil
        }
        let clip = clips[index]
        let minimumFrames = max(1, minimumFrameCount)
        let currentStart = clip.timelineStartFrame
        let currentEnd = clip.timelineEndFrame
        let currentFrameCount = max(0, currentEnd - currentStart)
        // Shorten only needs the selected clip's current duration. The full
        // availability query also sorts the track and builds both neighboring
        // merge proposals for lengthen UI, which is redundant on the commit
        // hot path over a 300-clip timeline.
        let availability = direction == .lengthen
            ? adjustmentAvailability(
                for: clipID,
                in: clips,
                timelineFPS: timelineFPS,
                minimumFrameCount: minimumFrameCount
            )
            : nil
        var newStart = currentStart
        var newEnd = currentEnd
        let appliedDelta: Int
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let sourceFPS = FrameClockSync.normalizeFPS(clip.fps)

        switch (edge, direction) {
        case (.leading, .shorten):
            guard currentFrameCount > minimumFrames else { return nil }
            let maximumDelta = max(0, currentFrameCount - minimumFrames)
            appliedDelta = min(requestedFrameDelta, maximumDelta)
            guard appliedDelta > 0 else { return nil }
            // Ripple-trim the removed head out of the sequence. The selected
            // clip stays snapped to its previous boundary while its duration
            // and source range shrink; following clips move left below.
            newEnd = currentEnd - appliedDelta
        case (.trailing, .shorten):
            guard currentFrameCount > minimumFrames else { return nil }
            let maximumDelta = max(0, currentFrameCount - minimumFrames)
            appliedDelta = min(requestedFrameDelta, maximumDelta)
            guard appliedDelta > 0 else { return nil }
            newEnd = currentEnd - appliedDelta
        case (.leading, .lengthen):
            guard let availability else { return nil }
            guard availability.canLengthenLeading else { return nil }
            let sourceAvailableFrames = timelineFrames(
                forSourceFrameCount: clip.sourceStartFrame,
                sourceFPS: sourceFPS,
                timelineFPS: normalizedFPS
            )
            appliedDelta = min(requestedFrameDelta, sourceAvailableFrames)
            guard appliedDelta > 0 else { return nil }
            let gapDelta = min(appliedDelta, availability.previousGapFrames)
            let insertedDelta = appliedDelta - gapDelta
            newStart = currentStart - gapDelta
            newEnd = currentEnd + insertedDelta
        case (.trailing, .lengthen):
            guard let availability else { return nil }
            guard availability.canLengthenTrailing else { return nil }
            let sourceAvailableFrames = timelineFrames(
                forSourceFrameCount: max(0, clip.sourceMediaFrameCount - clip.sourceEndFrame),
                sourceFPS: sourceFPS,
                timelineFPS: normalizedFPS
            )
            appliedDelta = min(requestedFrameDelta, sourceAvailableFrames)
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
        if direction == .shorten {
            updated = rippleShiftingFollowingClips(
                after: clip,
                in: updated,
                by: -appliedDelta,
                timelineFPS: normalizedFPS
            )
        }
        if edge == .leading, direction == .lengthen {
            let insertedFrames = max(0, newEnd - currentEnd)
            if insertedFrames > 0 {
                updated = rippleShiftingFollowingClips(
                    after: clip,
                    in: updated,
                    by: insertedFrames,
                    timelineFPS: normalizedFPS
                )
            }
        }
        if edge == .trailing, direction == .lengthen {
            let sameTrack = orderedClips(onSameTrackAs: clip, in: clips)
            let nextStartFrame = sameTrack
                .filter { $0.id != clip.id && $0.timelineStartFrame >= currentEnd }
                .map(\.timelineStartFrame)
                .min()
            let overflowFrames = nextStartFrame.map { max(0, newEnd - $0) } ?? 0
            if overflowFrames > 0 {
                updated = rippleShiftingFollowingClips(
                    after: clip,
                    in: updated,
                    by: overflowFrames,
                    timelineFPS: normalizedFPS
                )
            }
        }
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

    nonisolated static func clipMergeProposal(
        clipID: String,
        edge: ClipAdjustmentEdge,
        requestedFrameDelta: Int? = nil,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipMergeProposal? {
        guard let current = clips.first(where: { $0.id == clipID }) else { return nil }
        let sameTrack = orderedClips(onSameTrackAs: current, in: clips)
        guard let index = sameTrack.firstIndex(where: { $0.id == clipID }) else { return nil }
        let neighbor: AISSProjectMappedClip
        let target: ClipMergeProposal.Target
        switch edge {
        case .leading:
            guard index > 0 else { return nil }
            neighbor = sameTrack[index - 1]
            let gapFrames = max(0, current.timelineStartFrame - neighbor.timelineEndFrame)
            if let requestedFrameDelta {
                guard requestedFrameDelta > gapFrames else { return nil }
            } else {
                guard gapFrames == 0 else { return nil }
            }
            target = .previous
        case .trailing:
            guard index + 1 < sameTrack.count else { return nil }
            neighbor = sameTrack[index + 1]
            let gapFrames = max(0, neighbor.timelineStartFrame - current.timelineEndFrame)
            if let requestedFrameDelta {
                guard requestedFrameDelta > gapFrames else { return nil }
            } else {
                guard gapFrames == 0 else { return nil }
            }
            target = .next
        }

        let left = current.timelineStartFrame <= neighbor.timelineStartFrame ? current : neighbor
        let right = left.id == current.id ? neighbor : current
        let proposedStartFrame: Int
        let proposedEndFrame: Int
        switch edge {
        case .leading:
            proposedStartFrame = min(neighbor.timelineStartFrame, current.timelineStartFrame)
            proposedEndFrame = current.timelineEndFrame
        case .trailing:
            proposedStartFrame = current.timelineStartFrame
            proposedEndFrame = max(neighbor.timelineEndFrame, current.timelineEndFrame)
        }
        let allowsMerge = left.timelineEndFrame == right.timelineStartFrame && canHealJoin(left, right)
        let allowsOverwrite = overwriteSourceRange(
            for: current,
            edge: edge,
            proposedStartFrame: proposedStartFrame,
            proposedEndFrame: proposedEndFrame,
            timelineFPS: timelineFPS
        ) != nil
        guard allowsMerge || allowsOverwrite else { return nil }

        return ClipMergeProposal(
            clipID: current.id,
            coveredClipID: neighbor.id,
            keepClipID: current.id,
            leftClipID: left.id,
            rightClipID: right.id,
            target: target,
            edge: edge,
            proposedStartFrame: proposedStartFrame,
            proposedEndFrame: proposedEndFrame,
            allowsMerge: allowsMerge,
            allowsOverwrite: allowsOverwrite
        )
    }

    nonisolated static func nearestJoinableClipBoundaryTarget(
        atFrame frame: Int,
        toleranceFrames: Int,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipJoinBoundaryTarget? {
        let tolerance = max(0, toleranceFrames)
        var visitedTrackKeys = Set<String>()
        var best: ClipJoinBoundaryTarget?

        for clip in clips where isVideoTimelineClip(clip) {
            let trackKey = [
                clip.timelineTrackID,
                clip.timelineTrackType,
                String(clip.timelineTrackOrder)
            ].joined(separator: "\u{1F}")
            guard visitedTrackKeys.insert(trackKey).inserted else { continue }

            let sameTrack = orderedClips(onSameTrackAs: clip, in: clips)
                .filter { isVideoTimelineClip($0) }
            guard sameTrack.count >= 2 else { continue }

            for index in sameTrack.indices.dropLast() {
                let left = sameTrack[index]
                let right = sameTrack[index + 1]
                let boundaryFrame = left.timelineEndFrame
                let distance = abs(frame - boundaryFrame)
                guard distance <= tolerance,
                      left.timelineEndFrame == right.timelineStartFrame,
                      canHealJoin(left, right),
                      clipMergeProposal(
                        clipID: left.id,
                        edge: .trailing,
                        requestedFrameDelta: nil,
                        in: clips,
                        timelineFPS: timelineFPS
                      )?.allowsMerge == true else {
                    continue
                }

                let target = ClipJoinBoundaryTarget(
                    selectedClipID: left.id,
                    leftClipID: left.id,
                    rightClipID: right.id,
                    boundaryFrame: boundaryFrame,
                    frameDistance: distance,
                    edge: .trailing,
                    joinDirection: .next
                )
                if isBetterJoinBoundaryTarget(target, than: best) {
                    best = target
                }
            }
        }

        return best
    }

    nonisolated static func overwritingClip(
        proposal: ClipMergeProposal,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipOverwriteResult? {
        guard proposal.allowsOverwrite,
              let current = clips.first(where: { $0.id == proposal.clipID }),
              let covered = clips.first(where: { $0.id == proposal.coveredClipID }),
              let sourceRange = overwriteSourceRange(
                for: current,
                edge: proposal.edge,
                proposedStartFrame: proposal.proposedStartFrame,
                proposedEndFrame: proposal.proposedEndFrame,
                timelineFPS: timelineFPS
              ) else {
            return nil
        }

        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let keptOrder = min(current.order, covered.order)
        let removedOrder = covered.order
        let overwrittenClip = remappingClip(
            current,
            order: keptOrder,
            timelineStartFrame: proposal.proposedStartFrame,
            timelineEndFrame: proposal.proposedEndFrame,
            sourceFrameCount: sourceRange.frameCount,
            sourceDuration: sourceRange.duration,
            sourceStartFrame: sourceRange.startFrame,
            sourceEndFrame: sourceRange.endFrame,
            timelineFPS: normalizedFPS
        )
        let updated = clips.compactMap { clip -> AISSProjectMappedClip? in
            if clip.id == current.id { return overwrittenClip }
            if clip.id == covered.id { return nil }
            let isSameTimelineTrack =
                clip.timelineTrackID == current.timelineTrackID &&
                clip.timelineTrackType == current.timelineTrackType &&
                clip.timelineTrackOrder == current.timelineTrackOrder
            let adjustedOrder = isSameTimelineTrack && clip.order > removedOrder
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
        .sorted(by: timelineSort)

        return ClipOverwriteResult(
            keptClipID: current.id,
            removedClipID: covered.id,
            clips: updated,
            proposedStartFrame: proposal.proposedStartFrame,
            proposedEndFrame: proposal.proposedEndFrame,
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

    /// vad-fresh-reset: collapse every video timeline clip back into one by
    /// repeatedly healing the leading adjacent pair. Returns the merged clip set, or
    /// nil if any adjacent pair cannot be joined (reordered / trimmed /
    /// non-contiguous clips), so a "start VAD fresh" reset declines rather than
    /// corrupt a timeline it cannot cleanly collapse.
    nonisolated static func mergingAllVideoClipsToSingle(
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> [AISSProjectMappedClip]? {
        var working = clips
        let maxIterations = clips.count + 1
        var iterations = 0
        while working.filter({ isVideoTimelineClip($0) }).count > 1 {
            iterations += 1
            guard iterations <= maxIterations else { return nil }
            let orderedVideo = working
                .filter { isVideoTimelineClip($0) }
                .sorted(by: syncedClipSort)
            guard let first = orderedVideo.first,
                  let joined = joiningAdjacentClip(
                    clipID: first.id,
                    direction: .next,
                    in: working,
                    timelineFPS: timelineFPS
                  ) else {
                return nil
            }
            working = joined.clips
        }
        return working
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
        let targetIndex: Int
        switch direction {
        case .previous:
            guard sameTrackIndex > 0 else { return nil }
            targetIndex = sameTrackIndex - 1
        case .next:
            guard sameTrackIndex + 1 < sameTrack.count else { return nil }
            targetIndex = sameTrackIndex + 1
        }
        return movingClip(
            clipID: clipID,
            toSameTrackIndex: targetIndex,
            in: clips,
            timelineFPS: timelineFPS
        )
    }

    /// Reorders one clip to an exact final index on its video track. Timeline
    /// gaps stay attached to their boundary slots, while every clip keeps its
    /// exact source range. This makes a multi-neighbour drag/drop one immutable
    /// edit instead of a series of adjacent moves, undo registrations and player
    /// rebuilds.
    nonisolated static func movingClip(
        clipID: String,
        toSameTrackIndex targetIndex: Int,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipMoveResult? {
        guard let current = clips.first(where: { $0.id == clipID }) else { return nil }
        let sameTrack = orderedClips(onSameTrackAs: current, in: clips)
        guard let sourceIndex = sameTrack.firstIndex(where: { $0.id == clipID }),
              sameTrack.indices.contains(targetIndex),
              sourceIndex != targetIndex else {
            return nil
        }

        var reordered = sameTrack
        let moved = reordered.remove(at: sourceIndex)
        reordered.insert(moved, at: targetIndex)

        let boundaryGapFrames = sameTrack.indices.dropLast().map { index in
            max(0, sameTrack[index + 1].timelineStartFrame - sameTrack[index].timelineEndFrame)
        }
        let slotOrders = sameTrack.map(\.order)
        let trackStartFrame = sameTrack.first?.timelineStartFrame ?? 0
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        var nextStartFrame = trackStartFrame
        var remappedByID: [String: AISSProjectMappedClip] = [:]
        for index in reordered.indices {
            let clip = reordered[index]
            let frameCount = max(1, clip.timelineEndFrame - clip.timelineStartFrame)
            let remapped = remappingClip(
                clip,
                order: slotOrders[index],
                timelineStartFrame: nextStartFrame,
                timelineEndFrame: nextStartFrame + frameCount,
                timelineFPS: normalizedFPS
            )
            remappedByID[clip.id] = remapped
            nextStartFrame = remapped.timelineEndFrame
            if boundaryGapFrames.indices.contains(index) {
                nextStartFrame += boundaryGapFrames[index]
            }
        }
        let updated = clips
            .map { clip -> AISSProjectMappedClip in
                remappedByID[clip.id] ?? clip
            }
            .sorted(by: timelineSort)
        guard let movedClip = remappedByID[current.id] else { return nil }
        let direction: ClipMoveDirection = targetIndex < sourceIndex ? .previous : .next

        return ClipMoveResult(
            movedClipID: current.id,
            displacedClipID: sameTrack[targetIndex].id,
            direction: direction,
            fromIndex: sourceIndex,
            toIndex: targetIndex,
            clips: updated,
            timelineStartFrame: movedClip.timelineStartFrame,
            timelineEndFrame: movedClip.timelineEndFrame,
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
        let allOnTargetTrack = clips.allSatisfy {
            $0.timelineTrackID == current.timelineTrackID &&
                $0.timelineTrackType == current.timelineTrackType &&
                $0.timelineTrackOrder == current.timelineTrackOrder
        }
        let matching = allOnTargetTrack
            ? clips
            : clips.filter {
                $0.timelineTrackID == current.timelineTrackID &&
                    $0.timelineTrackType == current.timelineTrackType &&
                    $0.timelineTrackOrder == current.timelineTrackOrder
            }
        let isAlreadyOrdered = matching.indices.dropFirst().allSatisfy { index in
            let lhs = matching[index - 1]
            let rhs = matching[index]
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                if lhs.timelineEndFrame == rhs.timelineEndFrame {
                    return lhs.id <= rhs.id
                }
                return lhs.timelineEndFrame <= rhs.timelineEndFrame
            }
            return lhs.timelineStartFrame <= rhs.timelineStartFrame
        }
        guard !isAlreadyOrdered else { return matching }
        return matching.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                if lhs.timelineEndFrame == rhs.timelineEndFrame {
                    return lhs.id < rhs.id
                }
                return lhs.timelineEndFrame < rhs.timelineEndFrame
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
    }

    private nonisolated static func isBetterJoinBoundaryTarget(
        _ candidate: ClipJoinBoundaryTarget,
        than current: ClipJoinBoundaryTarget?
    ) -> Bool {
        guard let current else { return true }
        if candidate.frameDistance != current.frameDistance {
            return candidate.frameDistance < current.frameDistance
        }
        if candidate.boundaryFrame != current.boundaryFrame {
            return candidate.boundaryFrame < current.boundaryFrame
        }
        return candidate.selectedClipID < current.selectedClipID
    }

    private nonisolated static func isVideoTimelineClip(_ clip: AISSProjectMappedClip) -> Bool {
        clip.kind == .video || clip.timelineTrackType == "video"
    }

    private nonisolated static func syncedClipSort(
        lhs: AISSProjectMappedClip,
        rhs: AISSProjectMappedClip
    ) -> Bool {
        if lhs.timelineStartFrame == rhs.timelineStartFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.timelineStartFrame < rhs.timelineStartFrame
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
            sourceSize: clip.sourceSize,
            // Every derive-from-existing edit (split left+right, trim/adjust,
            // join, move, delete-shift, gap-snap, overwrite) flows through here,
            // so copying the lineage keeps split-derived pieces sharing (KPD-117
            // split contract) while independent instances stay separate.
            sourceInstanceID: clip.sourceInstanceID
        )
    }

    private nonisolated static func rippleShiftingFollowingClips(
        after sourceClip: AISSProjectMappedClip,
        in clips: [AISSProjectMappedClip],
        by frameDelta: Int,
        timelineFPS: Double
    ) -> [AISSProjectMappedClip] {
        guard frameDelta != 0 else { return clips }
        return clips.map { clip in
            let isSameTimelineTrack =
                clip.timelineTrackID == sourceClip.timelineTrackID &&
                clip.timelineTrackType == sourceClip.timelineTrackType &&
                clip.timelineTrackOrder == sourceClip.timelineTrackOrder
            guard clip.id != sourceClip.id,
                  isSameTimelineTrack,
                  clip.timelineStartFrame >= sourceClip.timelineEndFrame else {
                return clip
            }
            return remappingClip(
                clip,
                timelineStartFrame: clip.timelineStartFrame + frameDelta,
                timelineEndFrame: clip.timelineEndFrame + frameDelta,
                timelineFPS: timelineFPS
            )
        }
    }

    private nonisolated static func canHealJoin(
        _ left: AISSProjectMappedClip,
        _ right: AISSProjectMappedClip
    ) -> Bool {
        let sharesInstanceLineage = !left.sourceInstanceID.isEmpty
            && left.sourceInstanceID == right.sourceInstanceID
        let hasLegacyDerivedID = right.id.hasPrefix("\(left.id)_cut_")
            || left.id.hasPrefix("\(right.id)_cut_")
        return left.kind == right.kind &&
            left.timelineTrackID == right.timelineTrackID &&
            left.timelineTrackType == right.timelineTrackType &&
            left.timelineTrackOrder == right.timelineTrackOrder &&
            left.sourceURL == right.sourceURL &&
            left.displayName == right.displayName &&
            left.sourceEndFrame == right.sourceStartFrame &&
            left.sourceMediaFrameCount == right.sourceMediaFrameCount &&
            FrameClockSync.normalizeFPS(left.fps) == FrameClockSync.normalizeFPS(right.fps) &&
            (sharesInstanceLineage || hasLegacyDerivedID)
    }

    private nonisolated static func overwriteSourceRange(
        for clip: AISSProjectMappedClip,
        edge: ClipAdjustmentEdge,
        proposedStartFrame: Int,
        proposedEndFrame: Int,
        timelineFPS: Double
    ) -> (startFrame: Int, endFrame: Int, frameCount: Int, duration: TimeInterval)? {
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let sourceFPS = FrameClockSync.normalizeFPS(clip.fps)
        let proposedFrameCount = max(1, proposedEndFrame - proposedStartFrame)
        let proposedTimelineDuration = FrameClockSync.time(
            for: proposedFrameCount,
            fps: normalizedTimelineFPS
        )
        let proposedSourceFrameCount = max(
            1,
            FrameClockSync.frameCount(duration: proposedTimelineDuration, fps: sourceFPS)
        )
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        switch edge {
        case .leading:
            sourceEndFrame = clip.sourceEndFrame
            sourceStartFrame = sourceEndFrame - proposedSourceFrameCount
            guard sourceStartFrame >= 0 else { return nil }
        case .trailing:
            sourceStartFrame = clip.sourceStartFrame
            sourceEndFrame = sourceStartFrame + proposedSourceFrameCount
            guard sourceEndFrame <= clip.sourceMediaFrameCount else { return nil }
        }
        guard sourceEndFrame > sourceStartFrame else { return nil }
        let sourceFrameCount = sourceEndFrame - sourceStartFrame
        return (
            startFrame: sourceStartFrame,
            endFrame: sourceEndFrame,
            frameCount: sourceFrameCount,
            duration: FrameClockSync.time(for: sourceFrameCount, fps: sourceFPS)
        )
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
