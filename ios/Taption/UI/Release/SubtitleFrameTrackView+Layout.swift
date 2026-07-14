import SwiftUI

enum SubtitleTrackSnapGuideFramePolicy {
    static func segmentMoveGuideFrame(
        isGapCandidateInSegmentMove: Bool,
        insertionCursorFrame: Int?
    ) -> Int? {
        // The insertion cursor is an internal move-resolution aid, not a user
        // snap guide. Rendering it made whole-segment moves look magnetized
        // even when snapping was disabled.
        return nil
    }

    static func resolvedFrame(
        isGapCandidateInSegmentMove: Bool,
        isSingleSegmentMoveActive: Bool,
        snapFeedback: SubtitleBoundarySnapFeedback?,
        activeBoundaryDragFrame: Int?,
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> Int? {
        guard !isGapCandidateInSegmentMove else {
            return nil
        }
        if isSingleSegmentMoveActive,
           let snapFeedback,
           let previewFrameRanges,
           let previewRange = previewFrameRanges[snapFeedback.segmentID],
           let sourceRange = sourceFrameRanges[snapFeedback.segmentID] {
            if previewRange.startFrame < sourceRange.startFrame {
                return previewRange.startFrame
            }
            if previewRange.startFrame > sourceRange.startFrame {
                return previewRange.endFrame
            }
        }
        return snapFeedback?.snapFrame ?? activeBoundaryDragFrame
    }
}

extension SubtitleFrameTrackView {
    func inferredTotalFrames(for subtitles: [SubtitleSegment], fps: Double) -> Int {
        FrameClockSync.maxUpperFrame(for: subtitles, fps: fps)
    }

    func focusedCenterFrame(
        in blockByID: [UUID: SegmentTimelineBlock],
        totalFrames: Int
    ) -> Int? {
        guard context.selectionFocusToken != nil else { return nil }
        if let navigationFocusFrame = context.navigationFocusFrame {
            return FrameClockSync.clampedFrame(navigationFocusFrame, totalFrames: totalFrames)
        }
        let focusedSegmentID = context.selectedSubtitleID ?? context.activeSubtitleID
        return focusedSegmentID.flatMap { focusID in
            guard let block = blockByID[focusID], !block.segment.isGap else { return nil }
            return block.centerFrame
        }
    }

    func overlappingIDsForBlocks(
        _ blocks: [SegmentTimelineBlock],
        fps: Double,
        constrainedTo constrainedIDs: Set<UUID>? = nil
    ) -> Set<UUID> {
        guard !blocks.isEmpty else { return [] }
        if let constrainedIDs, constrainedIDs.isEmpty {
            return []
        }

        var subtitleSegments: [SubtitleSegment] = []
        subtitleSegments.reserveCapacity(blocks.count)
        for block in blocks {
            let segment = block.segment
            guard !segment.isGap else { continue }
            if let constrainedIDs, !constrainedIDs.contains(segment.id) {
                continue
            }
            subtitleSegments.append(segment)
        }
        guard subtitleSegments.count >= 2 else { return [] }
        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: subtitleSegments, fps: fps)
        guard let constrainedIDs else {
            return overlapping
        }
        return overlapping.intersection(constrainedIDs)
    }

    func changedSegmentIDs(
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> Set<UUID> {
        guard let previewFrameRanges else {
            return []
        }
        return Set(previewFrameRanges.compactMap { segmentID, previewRange in
            guard let sourceRange = sourceFrameRanges[segmentID] else { return nil }
            return sourceRange == previewRange ? nil : segmentID
        })
    }

    func resolveTrackSegmentSelectionState(
        anchorSegmentID: UUID,
        targetFrame: Int,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
    ) -> SubtitleSegmentSelectionActionState? {
        guard let anchorRange = resolutionContext.frameRanges[anchorSegmentID] else {
            return nil
        }
        let translationX = targetFrame == anchorRange.startFrame
            ? 0
            : (targetFrame < anchorRange.startFrame ? -1 : 1)
        return SubtitleSegmentSelectionActionState.resolve(
            using: resolutionContext,
            anchorSegmentID: anchorSegmentID,
            translationX: CGFloat(translationX),
            targetFrame: targetFrame
        )
    }

    func segmentIDForLocation(
        _ location: CGPoint,
        in blocks: [SegmentTimelineBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> UUID? {
        guard let segmentHit = segmentForLocation(
            location,
            in: blocks,
            layout: layout,
            totalFrames: totalFrames,
            segmentCenterY: segmentCenterY,
            segmentBlockHeight: segmentBlockHeight
        ) else {
            return nil
        }
        return segmentHit.segment.id
    }

    func segmentForLocation(
        _ location: CGPoint,
        in blocks: [SegmentTimelineBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> (segment: SegmentTimelineBlock, isOnSegment: Bool)? {
        let segmentCenterYRange = (
            lower: segmentCenterY - segmentBlockHeight / 2,
            upper: segmentCenterY + segmentBlockHeight / 2
        )
        guard location.y >= segmentCenterYRange.lower && location.y <= segmentCenterYRange.upper else {
            return nil
        }
        let clampedX = min(max(location.x, 0), max(layout.viewportWidth, 1))
        let targetFrame = layout.frame(atViewportX: clampedX, totalFrames: max(totalFrames, 1))
        let clampedFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
        let blockIndexLookup = TimelineSubtitleSegmentTouchSelectionPolicy.segmentIndexForFrame(
            clampedFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame }
        )
        guard let blockLookup = blockIndexLookup else { return nil }

        return (segment: blocks[blockLookup.index], isOnSegment: blockLookup.isInside)
    }

    func segmentIDForFrame(
        _ targetFrame: Int,
        in blocks: [SegmentTimelineBlock],
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        locationY: CGFloat
    ) -> UUID? {
        let segmentCenterYRange = (
            lower: segmentCenterY - segmentBlockHeight / 2,
            upper: segmentCenterY + segmentBlockHeight / 2
        )
        guard locationY >= segmentCenterYRange.lower && locationY <= segmentCenterYRange.upper else { return nil }
        let clampedFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
        return TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(
            clampedFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame },
            idAt: { blocks[$0].segment.id }
        )
    }

    func pinnedSegmentIDs(
        extraPinnedSegmentIDs: Set<UUID> = []
    ) -> Set<UUID> {
        var ids = Set([context.activeSubtitleID, context.selectedSubtitleID, context.editingSubtitleID].compactMap { $0 })
        if let id = dragSegmentID(from: gestureManager.activeBoundaryDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: gestureManager.activeSegmentMoveDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: gestureManager.activeSelectionMoveDragKey) {
            ids.insert(id)
        }
        if let subtitleSelectionMoveState = context.subtitleSelectionMoveState {
            ids.formUnion(subtitleSelectionMoveState.selectedSegmentIDs)
        }
        ids.formUnion(extraPinnedSegmentIDs)
        return ids
    }

    func dragSegmentID(from key: String?) -> UUID? {
        guard let key, key.count >= 36 else { return nil }
        return UUID(uuidString: String(key.prefix(36)))
    }

    func visibleTimelineBlocks(
        _ blocks: [SegmentTimelineBlock],
        blockLookup: [UUID: SegmentTimelineBlock],
        pinnedIDs: Set<UUID>,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        renderFrameRange overrideRenderFrameRange: ClosedRange<Int>? = nil
    ) -> [SegmentTimelineBlock] {
        guard !blocks.isEmpty else { return [] }
        let renderFrameRange = overrideRenderFrameRange ?? SubtitleSegmentRenderWindow.frameRange(
            for: layout,
            totalFrames: totalFrames
        )
        let visibleRange = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: blocks.count,
            lowerBoundFrame: renderFrameRange.lowerBound,
            upperBoundFrame: renderFrameRange.upperBound,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame }
        )
        var visible: [SegmentTimelineBlock] = []
        if let visibleRange {
            visible.reserveCapacity(visibleRange.count)
            visible.append(contentsOf: blocks[visibleRange])
        }

        guard !pinnedIDs.isEmpty else {
            return visible
        }

        var visibleIDs = Set<UUID>()
        visibleIDs.reserveCapacity(visible.count)
        for block in visible {
            visibleIDs.insert(block.segment.id)
        }

        for pinnedID in pinnedIDs where !visibleIDs.contains(pinnedID) {
            if let pinnedBlock = blockLookup[pinnedID] {
                insertPinnedBlock(
                    pinnedBlock,
                    into: &visible,
                    visibleIDs: &visibleIDs
                )
            }
        }

        return visible
    }

    func frameSpan(of ranges: [ClosedRange<Int>]) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.lowerBound)
            maxFrame = max(maxFrame, range.upperBound)
        }

        if minFrame == Int.max {
            return (0, 0)
        }

        return (minFrame, maxFrame)
    }

    func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)]
    ) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.startFrame)
            maxFrame = max(maxFrame, range.endFrame)
        }

        if minFrame == Int.max {
            return (0, 0)
        }

        return (minFrame, maxFrame)
    }

    func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)],
        default: (min: Int, max: Int)
    ) -> (min: Int, max: Int) {
        guard !ranges.isEmpty else {
            return `default`
        }

        return frameSpan(of: ranges)
    }

    func forcedSelectionMoveState(
        in subtitles: [SubtitleSegment],
        fps: Double
    ) -> SubtitleSegmentSelectionActionState? {
        let realSubtitles = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 3 else { return nil }
        let selected = Array(realSubtitles.prefix(2))
        let third = realSubtitles[2]
        let selectionRanges = selected.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) }
        let selectionSpan = frameSpan(of: selectionRanges)
        let selectionStart = selectionSpan.min
        let selectionEnd = selectionSpan.max
        return SubtitleSegmentSelectionActionState(
            anchorSegmentID: selected[0].id,
            selectedSegmentIDs: selected.map(\.id),
            targetSegmentID: third.id,
            direction: .next,
            startFrame: selectionStart,
            endFrame: selectionEnd
        )
    }

    func forcedSelectionMoveFrameRanges(
        for selection: SubtitleSegmentSelectionActionState,
        in subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        magnetSnappingStrengthStep: Int
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        let realSubtitles = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard let targetSegmentID = selection.targetSegmentID,
              let targetSegment = realSubtitles.first(where: { $0.id == targetSegmentID }) else {
            return SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: fps)
        }
        let targetRange = FrameClockSync.segmentFrameRange(for: targetSegment, fps: fps)
        let selectionDuration = max(1, selection.endFrame - selection.startFrame)
        let movedStartFrame = max(0, targetRange.lowerBound - selectionDuration)
        return SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: realSubtitles,
            selection: selection,
            targetStartFrame: movedStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    var forceSegmentLongPressMergePreview: Bool {
        SubtitleSegmentLongPressMergeGesturePolicy.isEnabled && (
            ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_POPUP"] == "1" ||
            ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_PREVIEW"] == "1"
        )
    }

    var forceSegmentSelectionMovePreview: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_SELECTION_MOVE"] == "1"
    }

    func revealMovingSegment(
        targetStartFrame: Int,
        durationFrames: Int,
        totalFrames: Int,
        layout: TimelineViewportLayout,
        requestedStartFrame: Int? = nil
    ) {
        guard !context.zoomState.wrappedValue.isFitToView else { return }
        let safeTotalFrames = max(totalFrames, 1)
        let safeDurationFrames = max(1, durationFrames)
        let previewStartFrame = requestedStartFrame ?? targetStartFrame
        let previewEndFrame = previewStartFrame + safeDurationFrames
        let previewStartContentX = SubtitleSegmentDragPreviewPolicy.unclampedContentX(
            frame: previewStartFrame,
            totalFrames: safeTotalFrames,
            contentWidth: layout.contentWidth
        )
        let previewEndContentX = SubtitleSegmentDragPreviewPolicy.unclampedContentX(
            frame: previewEndFrame,
            totalFrames: safeTotalFrames,
            contentWidth: layout.contentWidth
        )
        context.viewportState.wrappedValue.revealContentRange(
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            startContentX: previewStartContentX,
            endContentX: previewEndContentX,
            edgeInset: 120
        )
    }

    func timelineBlocks(
        for subtitles: [SubtitleSegment],
        totalFrames: Int,
        fps: Double,
        frameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> SegmentTimelineBlockCollection {
        let sortedSubtitles: [SubtitleSegment]
        if subtitles.count <= 1 || subtitles.indices.dropFirst().allSatisfy({
            let previous = subtitles[$0 - 1]
            let current = subtitles[$0]
            if previous.start == current.start {
                if previous.end == current.end {
                    return previous.index <= current.index
                }
                return previous.end <= current.end
            }
            return previous.start <= current.start
        }) {
            sortedSubtitles = subtitles
        } else {
            sortedSubtitles = subtitles.sorted {
                if $0.start == $1.start {
                    if $0.end == $1.end {
                        return $0.index < $1.index
                    }
                    return $0.end < $1.end
                }
                return $0.start < $1.start
            }
        }

        var blocks: [SegmentTimelineBlock] = []
        var blocksByID: [UUID: SegmentTimelineBlock] = [:]
        var blockIndexByID: [UUID: Int] = [:]
        blocks.reserveCapacity(sortedSubtitles.count)
        blocksByID.reserveCapacity(sortedSubtitles.count)
        blockIndexByID.reserveCapacity(sortedSubtitles.count)
        for (index, segment) in sortedSubtitles.enumerated() {
            let overrideRange = frameRanges?[segment.id]
            let startFrame: Int
            let endFrame: Int
            if let overrideRange {
                startFrame = FrameClockSync.clampedFrame(overrideRange.startFrame, totalFrames: totalFrames)
                endFrame = FrameClockSync.clampedFrame(overrideRange.endFrame, totalFrames: totalFrames)
            } else {
                let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                startFrame = FrameClockSync.clampedFrame(segmentRange.lowerBound, totalFrames: totalFrames)
                endFrame = FrameClockSync.clampedFrame(segmentRange.upperBound, totalFrames: totalFrames)
            }
            let block = SegmentTimelineBlock(
                id: segment.id,
                segment: segment,
                startFrame: startFrame,
                endFrame: max(startFrame + 1, endFrame)
            )
            blocks.append(block)
            blocksByID[segment.id] = block
            blockIndexByID[segment.id] = index
        }
        return SegmentTimelineBlockCollection(
            blocks: blocks,
            blocksByID: blocksByID,
            blockIndexByID: blockIndexByID
        )
    }

    func insertPinnedBlock(
        _ pinnedBlock: SegmentTimelineBlock,
        into visible: inout [SegmentTimelineBlock],
        visibleIDs: inout Set<UUID>
    ) {
        guard !visibleIDs.contains(pinnedBlock.segment.id) else { return }
        let insertionIndex = insertionIndexForBlock(pinnedBlock, in: visible)
        visible.insert(pinnedBlock, at: insertionIndex)
        visibleIDs.insert(pinnedBlock.segment.id)
    }

    func insertionIndexForBlock(
        _ candidate: SegmentTimelineBlock,
        in visible: [SegmentTimelineBlock]
    ) -> Int {
        guard !visible.isEmpty else { return 0 }
        var low = 0
        var high = visible.count
        while low < high {
            let mid = (low + high) / 2
            let current = visible[mid]
            if shouldOrderBlock(current, before: candidate) {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    func shouldOrderBlock(
        _ lhs: SegmentTimelineBlock,
        before rhs: SegmentTimelineBlock
    ) -> Bool {
        if lhs.startFrame == rhs.startFrame {
            return lhs.segment.index < rhs.segment.index
        }
        return lhs.startFrame < rhs.startFrame
    }
}
