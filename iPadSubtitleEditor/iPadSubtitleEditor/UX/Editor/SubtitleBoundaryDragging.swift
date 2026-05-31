import Foundation

struct SubtitleBoundaryDragSession: Equatable, Sendable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let behavior: SubtitleBoundaryDragBehavior
    let originalSubtitles: [SubtitleSegment]
    let dragContext: SubtitleBoundaryDragContext
}

struct SubtitleSegmentMoveSession: Equatable, Sendable {
    let segmentID: UUID
    let originalSubtitles: [SubtitleSegment]
    let moveContext: SubtitleBoundaryDragContext
}

struct SubtitleSelectionMoveSession: Equatable, Sendable {
    let selection: SubtitleSegmentSelectionActionState
    let originalSubtitles: [SubtitleSegment]
    let moveContext: SubtitleBoundaryDragContext
}

struct SubtitleBoundaryDragContext: Equatable, Sendable {
    let rows: [SubtitleSegment]
    let ranges: [UUID: SubtitleBoundaryFrameRange]
    let normalizedFPS: Double
    let totalFrames: Int
}

struct SubtitleBoundaryFrameRange: Equatable, Sendable {
    let startFrame: Int
    let endFrame: Int

    init(startFrame: Int, endFrame: Int) {
        self.startFrame = max(0, startFrame)
        self.endFrame = max(self.startFrame + 1, endFrame)
    }
}

struct SubtitleBoundaryHandleKey: Hashable, Sendable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
}

enum SubtitleBoundaryAdjustment {
    static func dragContext(
        from subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> SubtitleBoundaryDragContext {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = SubtitleTimelineRows.renumber(subtitles)
        let ranges = frameRangesByID(from: rows, fps: normalizedFPS)
        return SubtitleBoundaryDragContext(
            rows: rows,
            ranges: ranges,
            normalizedFPS: normalizedFPS,
            totalFrames: max(1, totalFrames)
        )
    }

    static func isAttachedBoundary(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        fps: Double,
        frameRanges overrideFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil
    ) -> Bool {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = SubtitleTimelineRows.renumber(subtitles)
        let ranges = overrideFrameRanges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = rows.firstIndex(where: { $0.id == segmentID }) else {
            return false
        }
        return isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: edge)
    }

    static func attachedBoundaryHandleKeys(
        from subtitles: [SubtitleSegment],
        fps: Double,
        frameRanges overrideFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil
    ) -> Set<SubtitleBoundaryHandleKey> {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = SubtitleTimelineRows.renumber(subtitles)
        let ranges = overrideFrameRanges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        var keys: Set<SubtitleBoundaryHandleKey> = []
        for index in rows.indices where !rows[index].isGap {
            let segmentID = rows[index].id
            if isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .start) {
                keys.insert(SubtitleBoundaryHandleKey(segmentID: segmentID, edge: .start))
            }
            if isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .end) {
                keys.insert(SubtitleBoundaryHandleKey(segmentID: segmentID, edge: .end))
            }
        }
        return keys
    }

    static func frameRanges(
        from subtitles: [SubtitleSegment],
        fps: Double
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        frameRangesByID(from: SubtitleTimelineRows.renumber(subtitles), fps: FrameClockSync.normalizeFPS(fps))
    }

    static func adjustedFrameRanges(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        context: SubtitleBoundaryDragContext? = nil
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedFrameAdjustment(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: fps,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            behavior: behavior,
            context: context
        ).ranges
    }

    static func adjustedRows(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        context: SubtitleBoundaryDragContext? = nil
    ) -> [SubtitleSegment] {
        let adjustment = resolvedFrameAdjustment(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: fps,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            behavior: behavior,
            context: context
        )
        guard adjustment.didAdjust else {
            return adjustment.rows
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = adjustment.rows.compactMap { segment -> SubtitleSegment? in
            guard !adjustment.deletedIDs.contains(segment.id) else {
                return nil
            }
            guard let range = adjustment.ranges[segment.id] else {
                return segment
            }
            return segment.updatingTiming(
                start: FrameClockSync.time(for: range.startFrame, fps: normalizedFPS),
                end: FrameClockSync.time(for: range.endFrame, fps: normalizedFPS)
            )
        }
        return SubtitleTimelineRows.renumber(rows)
    }

    static func movedFrameRanges(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedFrameMove(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context
        ).ranges
    }

    static func movedRows(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> [SubtitleSegment] {
        let adjustment = resolvedFrameMove(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context
        )
        guard adjustment.didAdjust else {
            return adjustment.rows
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = adjustment.rows.compactMap { segment -> SubtitleSegment? in
            guard !adjustment.deletedIDs.contains(segment.id) else {
                return nil
            }
            guard let range = adjustment.ranges[segment.id] else {
                return segment
            }
            return segment.updatingTiming(
                start: FrameClockSync.time(for: range.startFrame, fps: normalizedFPS),
                end: FrameClockSync.time(for: range.endFrame, fps: normalizedFPS)
            )
        }
        return SubtitleTimelineRows.renumber(rows)
    }

    static func movedSelectionFrameRanges(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedSelectionFrameMove(
            from: subtitles,
            selection: selection,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context
        ).ranges
    }

    static func movedSelectionRows(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> [SubtitleSegment] {
        let adjustment = resolvedSelectionFrameMove(
            from: subtitles,
            selection: selection,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context
        )
        guard adjustment.didAdjust else {
            return adjustment.rows
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = adjustment.rows.compactMap { segment -> SubtitleSegment? in
            guard let range = adjustment.ranges[segment.id] else {
                return segment
            }
            return segment.updatingTiming(
                start: FrameClockSync.time(for: range.startFrame, fps: normalizedFPS),
                end: FrameClockSync.time(for: range.endFrame, fps: normalizedFPS)
            )
        }
        return SubtitleTimelineRows.renumber(rows)
    }

    private static func resolvedFrameAdjustment(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        behavior: SubtitleBoundaryDragBehavior,
        context: SubtitleBoundaryDragContext? = nil
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil))
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        var ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = rows.firstIndex(where: { $0.id == segmentID }) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let current = rows[index]
        guard let currentRange = ranges[current.id] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        if behavior == .pairedBoundary,
           !isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: edge) {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        if behavior == .singleEdge {
            let oppositeEdge: SubtitleBoundaryEdge = edge == .start ? .end : .start
            let hasOppositeAttachedBoundary = isBoundaryAttached(
                rows: rows,
                ranges: ranges,
                index: index,
                edge: oppositeEdge
            )
            if !hasOppositeAttachedBoundary,
               let gapClosingShift = resolvedSingleEdgeGapClosingShiftAdjustment(
                    rows: rows,
                    ranges: ranges,
                    index: index,
                    edge: edge,
                    targetFrame: targetFrame,
                    normalizedFPS: normalizedFPS,
                    totalFrames: totalFrames,
                    playheadFrame: playheadFrame
               ) {
                return gapClosingShift
            }
            return resolvedSingleEdgeOverwriteAdjustment(
                rows: rows,
                ranges: ranges,
                index: index,
                edge: edge,
                targetFrame: targetFrame,
                normalizedFPS: normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame
            )
        }
        let currentStartFrame = currentRange.startFrame
        let currentEndFrame = currentRange.endFrame
        let inferredTotalFrames = maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, targetFrame, inferredTotalFrames)
        let snapCandidates = snapCandidates(
            from: rows,
            ranges: ranges,
            totalFrames: resolvedTotalFrames,
            excluding: segmentID,
            playheadFrame: playheadFrame
        )
        let originalRanges = ranges
        let neighborMinimumFrames = minimumFrames

        switch edge {
        case .start:
            var attachedPreviousIndex: Int?
            if index > 0 {
                let previous = rows[index - 1]
                guard let previousRange = ranges[previous.id] else {
                    return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
                }
                let previousEndFrame = previousRange.endFrame
                if behavior == .pairedBoundary, abs(previousEndFrame - currentStartFrame) <= 1 {
                    attachedPreviousIndex = index - 1
                }
            }
            let lowerFrame = minimumFrameCapacity(before: index, minimumFrames: neighborMinimumFrames)
            let upperFrame = currentEndFrame - minimumFrames
            guard upperFrame >= lowerFrame else {
                return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
            }
            let adjustedFrame = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: lowerFrame,
                maximumFrame: upperFrame,
                excludedOriginalFrames: Set([currentStartFrame])
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(startFrame: adjustedFrame, endFrame: currentEndFrame)
            if let attachedPreviousIndex {
                setEndAndPushLeft(
                    ranges: &ranges,
                    rows: rows,
                    index: attachedPreviousIndex,
                    endFrame: adjustedFrame,
                    minimumFrames: neighborMinimumFrames
                )
            } else {
                pushLeft(
                    ranges: &ranges,
                    rows: rows,
                    from: index - 1,
                    boundaryFrame: adjustedFrame,
                    minimumFrames: neighborMinimumFrames
                )
            }

        case .end:
            var attachedNextIndex: Int?
            if index < rows.count - 1 {
                let next = rows[index + 1]
                guard let nextRange = ranges[next.id] else {
                    return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
                }
                let nextStartFrame = nextRange.startFrame
                if behavior == .pairedBoundary, abs(nextStartFrame - currentEndFrame) <= 1 {
                    attachedNextIndex = index + 1
                }
            }
            let lowerFrame = currentStartFrame + minimumFrames
            let upperFrame = maximumFrameWithTrailingCapacity(
                after: index,
                totalFrames: resolvedTotalFrames,
                rowCount: rows.count,
                minimumFrames: neighborMinimumFrames
            )
            guard upperFrame >= lowerFrame else {
                return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
            }
            let adjustedFrame = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: lowerFrame,
                maximumFrame: upperFrame,
                excludedOriginalFrames: Set([currentEndFrame])
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(startFrame: currentStartFrame, endFrame: adjustedFrame)
            if let attachedNextIndex {
                setStartAndPushRight(
                    ranges: &ranges,
                    rows: rows,
                    index: attachedNextIndex,
                    startFrame: adjustedFrame,
                    minimumFrames: neighborMinimumFrames
                )
            } else {
                pushRight(
                    ranges: &ranges,
                    rows: rows,
                    from: index + 1,
                    boundaryFrame: adjustedFrame,
                    minimumFrames: neighborMinimumFrames
                )
            }
        }

        let didAdjust = ranges != originalRanges
        return ResolvedFrameAdjustment(rows: rows, ranges: ranges, deletedIDs: [], didAdjust: didAdjust)
    }

    private static func isBoundaryAttached(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        toleranceFrames: Int = 1
    ) -> Bool {
        switch edge {
        case .start:
            guard index > 0,
                  !rows[index - 1].isGap,
                  let previousRange = ranges[rows[index - 1].id],
                  let currentRange = ranges[rows[index].id] else {
                return false
            }
            return abs(previousRange.endFrame - currentRange.startFrame) <= toleranceFrames
        case .end:
            guard index + 1 < rows.count,
                  !rows[index + 1].isGap,
                  let nextRange = ranges[rows[index + 1].id],
                  let currentRange = ranges[rows[index].id] else {
                return false
            }
            return abs(nextRange.startFrame - currentRange.endFrame) <= toleranceFrames
        }
    }

    private static func resolvedSingleEdgeGapClosingShiftAdjustment(
        rows: [SubtitleSegment],
        ranges sourceRanges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        normalizedFPS: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil
    ) -> ResolvedFrameAdjustment? {
        var ranges = sourceRanges
        guard rows.indices.contains(index) else { return nil }
        let current = rows[index]
        guard let currentRange = ranges[current.id] else { return nil }

        let durationFrames = max(1, currentRange.endFrame - currentRange.startFrame)
        let inferredTotalFrames = maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, targetFrame, inferredTotalFrames)
        let snapCandidates = snapCandidates(
            from: rows,
            ranges: ranges,
            totalFrames: resolvedTotalFrames,
            excluding: current.id,
            playheadFrame: playheadFrame
        )
        let originalRanges = ranges
        // CORE UX FEATURE: keep short silence gaps editable like normal attach behavior.
        // Short gaps can be 1 frame; blocking them here disables snap/stop expectations.
        // 삭제 금지: short-gap boundary closing is required for stable gap-attaching.
        let toleranceFrames = 0

        switch edge {
        case .start:
            guard index > 0,
                  let previousRange = ranges[rows[index - 1].id],
                  previousRange.endFrame < currentRange.startFrame - toleranceFrames,
                  targetFrame < currentRange.startFrame,
                  targetFrame >= previousRange.endFrame else {
                return nil
            }
            let adjustedStart = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: previousRange.endFrame,
                maximumFrame: currentRange.startFrame,
                excludedOriginalFrames: Set([currentRange.startFrame])
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(
                startFrame: adjustedStart,
                endFrame: adjustedStart + durationFrames
            )

        case .end:
            guard index + 1 < rows.count,
                  let nextRange = ranges[rows[index + 1].id],
                  nextRange.startFrame > currentRange.endFrame + toleranceFrames,
                  targetFrame > currentRange.endFrame,
                  targetFrame <= nextRange.startFrame else {
                return nil
            }
            let adjustedEnd = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: currentRange.endFrame,
                maximumFrame: nextRange.startFrame,
                excludedOriginalFrames: Set([currentRange.endFrame])
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(
                startFrame: adjustedEnd - durationFrames,
                endFrame: adjustedEnd
            )
        }

        return ResolvedFrameAdjustment(
            rows: rows,
            ranges: ranges,
            deletedIDs: [],
            didAdjust: ranges != originalRanges
        )
    }

    private static func resolvedSingleEdgeOverwriteAdjustment(
        rows: [SubtitleSegment],
        ranges sourceRanges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        normalizedFPS: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil
    ) -> ResolvedFrameAdjustment {
        var ranges = sourceRanges
        guard rows.indices.contains(index) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        let current = rows[index]
        guard let currentRange = ranges[current.id] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil))
        let currentStartFrame = currentRange.startFrame
        let currentEndFrame = currentRange.endFrame
        let inferredTotalFrames = maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, targetFrame, inferredTotalFrames)
        let snapCandidates = snapCandidates(
            from: rows,
            ranges: ranges,
            totalFrames: resolvedTotalFrames,
            excluding: current.id,
            playheadFrame: playheadFrame
        )
        let originalRanges = ranges
        var deletedIDs = Set<UUID>()

        switch edge {
        case .start:
            let upperFrame = currentEndFrame - minimumFrames
            guard upperFrame >= 0 else {
                return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
            }
            let adjustedFrame = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: 0,
                maximumFrame: upperFrame,
                excludedOriginalFrames: Set([currentStartFrame])
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(startFrame: adjustedFrame, endFrame: currentEndFrame)
            if adjustedFrame < currentStartFrame {
                trimPreviousOverwrittenRows(
                    ranges: &ranges,
                    deletedIDs: &deletedIDs,
                    rows: rows,
                    from: index - 1,
                    boundaryFrame: adjustedFrame,
                    minimumFrames: minimumFrames,
                    fps: normalizedFPS
                )
            }

        case .end:
            let lowerFrame = currentStartFrame + minimumFrames
            guard resolvedTotalFrames >= lowerFrame else {
                return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
            }
            let adjustedFrame = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: lowerFrame,
                maximumFrame: resolvedTotalFrames,
                excludedOriginalFrames: Set([currentEndFrame])
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(startFrame: currentStartFrame, endFrame: adjustedFrame)
            if adjustedFrame > currentEndFrame {
                trimNextOverwrittenRows(
                    ranges: &ranges,
                    deletedIDs: &deletedIDs,
                    rows: rows,
                    from: index + 1,
                    boundaryFrame: adjustedFrame,
                    minimumFrames: minimumFrames,
                    fps: normalizedFPS
                )
            }
        }

        let didAdjust = ranges != originalRanges || !deletedIDs.isEmpty
        return ResolvedFrameAdjustment(rows: rows, ranges: ranges, deletedIDs: deletedIDs, didAdjust: didAdjust)
    }

    private static func resolvedFrameMove(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil))
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        var ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = rows.firstIndex(where: { $0.id == segmentID }),
              let currentRange = ranges[segmentID] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let durationFrames = max(1, currentRange.endFrame - currentRange.startFrame)
        let inferredTotalFrames = maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, inferredTotalFrames, currentRange.endFrame)
        let leadingCapacity = moveMinimumFrameCapacity(
            rows: rows,
            before: index,
            minimumFrames: minimumFrames
        )
        let trailingCapacity = moveMinimumFrameCapacity(
            rows: rows,
            after: index,
            minimumFrames: minimumFrames
        )
        let upperFrame = max(
            leadingCapacity,
            resolvedTotalFrames - durationFrames - trailingCapacity
        )
        guard upperFrame >= leadingCapacity else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let clampedStart = max(leadingCapacity, min(upperFrame, targetStartFrame))
        let snapCandidates = snapCandidates(
            from: rows,
            ranges: ranges,
            totalFrames: resolvedTotalFrames,
            excluding: segmentID
        )
        let excludedOriginalFrames = Set([currentRange.startFrame, currentRange.endFrame])
        let startSnapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: clampedStart,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: leadingCapacity,
            maximumFrame: upperFrame,
            excludedOriginalFrames: excludedOriginalFrames
        )
        let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: clampedStart + durationFrames,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: leadingCapacity + durationFrames,
            maximumFrame: upperFrame + durationFrames,
            excludedOriginalFrames: excludedOriginalFrames
        ) - durationFrames
        var moveCandidates: [Int] = []
        if startSnapped != clampedStart {
            moveCandidates.append(startSnapped)
        }
        if endSnappedStart != clampedStart {
            moveCandidates.append(endSnappedStart)
        }
        if moveCandidates.isEmpty {
            moveCandidates.append(clampedStart)
        }
        let movedStart = closestFrame(
            to: clampedStart,
            candidates: moveCandidates,
            minimumFrame: leadingCapacity,
            maximumFrame: upperFrame
        )
        let originalRanges = ranges
        ranges[segmentID] = SubtitleBoundaryFrameRange(
            startFrame: movedStart,
            endFrame: movedStart + durationFrames
        )
        pushLeft(
            ranges: &ranges,
            rows: rows,
            from: index - 1,
            boundaryFrame: movedStart,
            minimumFrames: minimumFrames
        )
        pushRight(
            ranges: &ranges,
            rows: rows,
            from: index + 1,
            boundaryFrame: movedStart + durationFrames,
            minimumFrames: minimumFrames
        )

        return ResolvedFrameAdjustment(
            rows: rows,
            ranges: ranges,
            didAdjust: ranges != originalRanges
        )
    }

    private static func resolvedSelectionFrameMove(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        var ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        let selectedIDs = Set(selection.selectedSegmentIDs)
        let selectedRows = rows.filter { selectedIDs.contains($0.id) }
        guard !selectedRows.isEmpty else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let selectedRanges = selectedRows.compactMap { segment in
            ranges[segment.id].map { (segment.id, $0) }
        }
        guard selectedRanges.count == selectedRows.count else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let selectionSpan = selectionFrameSpan(
            for: selectedRanges,
            default: (selection.startFrame, selection.endFrame)
        )
        let selectionStartFrame = selectionSpan.min
        let selectionEndFrame = selectionSpan.max
        let selectionDurationFrames = max(1, selectionEndFrame - selectionStartFrame)
        let inferredTotalFrames = maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, inferredTotalFrames, selectionEndFrame)
        let initialClampedStart = max(0, min(max(0, resolvedTotalFrames - selectionDurationFrames), targetStartFrame))
        let snapCandidates = selectionSnapCandidates(
            from: rows,
            ranges: ranges,
            totalFrames: resolvedTotalFrames,
            excluding: selectedIDs
        )
        let selectionOrder = rows.firstIndex { selectedIDs.contains($0.id) } ?? 0
        let excludedOriginalFrames = Set([selectionStartFrame, selectionEndFrame])
        let startSnapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: initialClampedStart,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: 0,
            maximumFrame: max(0, resolvedTotalFrames - selectionDurationFrames),
            excludedOriginalFrames: excludedOriginalFrames
        )
        let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: initialClampedStart + selectionDurationFrames,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: selectionDurationFrames,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: excludedOriginalFrames
        ) - selectionDurationFrames
        var moveCandidates: [Int] = []
        if startSnapped != initialClampedStart {
            moveCandidates.append(startSnapped)
        }
        if endSnappedStart != initialClampedStart {
            moveCandidates.append(endSnappedStart)
        }
        if moveCandidates.isEmpty {
            moveCandidates.append(initialClampedStart)
        }
        var movedBlockStart = closestFrame(
            to: initialClampedStart,
            candidates: moveCandidates,
            minimumFrame: 0,
            maximumFrame: max(0, resolvedTotalFrames - selectionDurationFrames)
        )

        let selectionRelativeRanges = Dictionary(uniqueKeysWithValues: selectedRanges.map { id, range in
            (
                id,
                SubtitleBoundaryFrameRange(
                    startFrame: range.startFrame - selectionStartFrame,
                    endFrame: range.endFrame - selectionStartFrame
                )
            )
        })
        let originalRanges = ranges
        var orderedUnits: [SelectionMoveUnit] = []
        var selectedUnitIndex = 0
        var durationPrefix: [Int] = []

        var iteration = 0
        while iteration < 4 {
            let orderedSelection = orderedSelectionMoveUnits(
                rows: rows,
                ranges: originalRanges,
                selectedIDs: selectedIDs,
                selectionOrder: selectionOrder,
                selectionStartFrame: selectionStartFrame,
                selectionEndFrame: selectionEndFrame,
                movedBlockStart: movedBlockStart
            )
            guard let resolvedIndex = orderedSelection.selectionBlockIndex else {
                return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
            }
            orderedUnits = orderedSelection.units
            selectedUnitIndex = resolvedIndex
            durationPrefix = selectionMoveDurationsPrefixSum(units: orderedUnits)
            let leadingDuration = leadingDuration(before: selectedUnitIndex, from: durationPrefix)
            let trailingDuration = trailingDuration(after: selectedUnitIndex, from: durationPrefix)
            let minimumStart = leadingDuration
            let maximumStart = max(minimumStart, resolvedTotalFrames - selectionDurationFrames - trailingDuration)
            let clampedStart = max(minimumStart, min(maximumStart, movedBlockStart))
            if clampedStart == movedBlockStart {
                break
            }
            movedBlockStart = clampedStart
            iteration += 1
        }

        guard orderedUnits.indices.contains(selectedUnitIndex) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        if durationPrefix.isEmpty || durationPrefix.count != orderedUnits.count + 1 {
            durationPrefix = selectionMoveDurationsPrefixSum(units: orderedUnits)
        }
        let leadingDuration = leadingDuration(before: selectedUnitIndex, from: durationPrefix)
        let trailingDuration = trailingDuration(after: selectedUnitIndex, from: durationPrefix)
        let minimumStart = leadingDuration
        let maximumStart = max(minimumStart, resolvedTotalFrames - selectionDurationFrames - trailingDuration)
        movedBlockStart = max(minimumStart, min(maximumStart, movedBlockStart))

        for (segmentID, relativeRange) in selectionRelativeRanges {
            ranges[segmentID] = SubtitleBoundaryFrameRange(
                startFrame: movedBlockStart + relativeRange.startFrame,
                endFrame: movedBlockStart + relativeRange.endFrame
            )
        }

        var leftBoundary = movedBlockStart
        if selectedUnitIndex > 0 {
            for unit in orderedUnits[..<selectedUnitIndex].reversed() {
                guard case .subtitle(let segmentID) = unit.kind else { continue }
                let endFrame = min(unit.originalEndFrame, leftBoundary)
                let startFrame = endFrame - unit.durationFrames
                ranges[segmentID] = SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame)
                leftBoundary = startFrame
            }
        }

        var rightBoundary = movedBlockStart + selectionDurationFrames
        if selectedUnitIndex + 1 < orderedUnits.count {
            for unit in orderedUnits[(selectedUnitIndex + 1)...] {
                guard case .subtitle(let segmentID) = unit.kind else { continue }
                let startFrame = max(unit.proposedStartFrame, rightBoundary)
                let endFrame = startFrame + unit.durationFrames
                ranges[segmentID] = SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame)
                rightBoundary = endFrame
            }
        }

        return ResolvedFrameAdjustment(
            rows: rows,
            ranges: ranges,
            didAdjust: ranges != originalRanges
        )
    }

    private static func frameRangesByID(
        from rows: [SubtitleSegment],
        fps: Double
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        var ranges: [UUID: SubtitleBoundaryFrameRange] = [:]
        for segment in rows {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: range.lowerBound, endFrame: range.upperBound)
        }
        return ranges
    }

    private static func maxEndFrame(_ ranges: [UUID: SubtitleBoundaryFrameRange]) -> Int {
        var maxEndFrame = 0
        for range in ranges.values {
            if range.endFrame > maxEndFrame {
                maxEndFrame = range.endFrame
            }
        }
        return maxEndFrame
    }

    private static func selectionFrameSpan(
        for selectedRanges: [(UUID, SubtitleBoundaryFrameRange)],
        default: (min: Int, max: Int)
    ) -> (min: Int, max: Int) {
        guard !selectedRanges.isEmpty else {
            return `default`
        }
        var minStart = Int.max
        var maxEnd = Int.min
        for (_, range) in selectedRanges {
            minStart = min(minStart, range.startFrame)
            maxEnd = max(maxEnd, range.endFrame)
        }
        return (min: minStart, max: maxEnd)
    }

    private static func snapCandidates(
        from rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        totalFrames: Int,
        excluding segmentID: UUID,
        playheadFrame: Int? = nil
    ) -> [SubtitleBoundarySnapCandidate] {
        let durationFrame = max(0, totalFrames)
        var candidates: [SubtitleBoundarySnapCandidate] = []
        candidates.reserveCapacity((rows.count * 2) + 3)
        candidates.append(
            SubtitleBoundarySnapCandidate(frame: 0, segmentID: nil, kind: "timeline")
        )
        candidates.append(
            SubtitleBoundarySnapCandidate(
                frame: max(0, durationFrame),
                segmentID: nil,
                kind: "timeline"
            )
        )
        if let playheadFrame {
            candidates.append(
                SubtitleBoundarySnapCandidate(
                    frame: max(0, min(durationFrame, playheadFrame)),
                    segmentID: nil,
                    kind: "playhead"
                )
            )
        }
        for segment in rows where segment.id != segmentID {
            guard let range = ranges[segment.id] else { continue }
            let kind = segment.isGap ? "gap" : "subtitle"
            candidates.append(SubtitleBoundarySnapCandidate(frame: range.startFrame, segmentID: segment.id, kind: kind))
            candidates.append(SubtitleBoundarySnapCandidate(frame: range.endFrame, segmentID: segment.id, kind: kind))
        }
        return SubtitleBoundarySnapping.deduplicatedCandidates(candidates)
    }

    private static func selectionSnapCandidates(
        from rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        totalFrames: Int,
        excluding selectedIDs: Set<UUID>
    ) -> [SubtitleBoundarySnapCandidate] {
        let durationFrame = max(0, totalFrames)
        var candidates: [SubtitleBoundarySnapCandidate] = []
        candidates.reserveCapacity((rows.count * 2) + 2)
        candidates.append(
            SubtitleBoundarySnapCandidate(frame: 0, segmentID: nil, kind: "timeline")
        )
        candidates.append(
            SubtitleBoundarySnapCandidate(
                frame: max(0, durationFrame),
                segmentID: nil,
                kind: "timeline"
            )
        )
        for segment in rows where !selectedIDs.contains(segment.id) {
            guard let range = ranges[segment.id] else { continue }
            candidates.append(SubtitleBoundarySnapCandidate(frame: range.startFrame, segmentID: segment.id, kind: "subtitle"))
            candidates.append(SubtitleBoundarySnapCandidate(frame: range.endFrame, segmentID: segment.id, kind: "subtitle"))
        }
        return SubtitleBoundarySnapping.deduplicatedCandidates(candidates)
    }

    private static func orderedSelectionMoveUnits(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        selectedIDs: Set<UUID>,
        selectionOrder: Int,
        selectionStartFrame: Int,
        selectionEndFrame: Int,
        movedBlockStart: Int
    ) -> (units: [SelectionMoveUnit], selectionBlockIndex: Int?) {
        var units = rows.enumerated().compactMap { offset, segment -> SelectionMoveUnit? in
            guard !selectedIDs.contains(segment.id),
                  let range = ranges[segment.id] else {
                return nil
            }
            return SelectionMoveUnit(
                kind: .subtitle(segment.id),
                originalOrder: offset,
                proposedStartFrame: range.startFrame,
                originalEndFrame: range.endFrame,
                durationFrames: max(1, range.endFrame - range.startFrame)
            )
        }
        units.append(
            SelectionMoveUnit(
                kind: .selectionBlock,
                originalOrder: selectionOrder,
                proposedStartFrame: movedBlockStart,
                originalEndFrame: movedBlockStart + max(1, selectionEndFrame - selectionStartFrame),
                durationFrames: max(1, selectionEndFrame - selectionStartFrame)
            )
        )
        let sortedUnits = units.sorted { lhs, rhs in
            if lhs.proposedStartFrame == rhs.proposedStartFrame {
                return lhs.originalOrder < rhs.originalOrder
            }
            return lhs.proposedStartFrame < rhs.proposedStartFrame
        }
        let selectionBlockIndex = sortedUnits.firstIndex(where: { $0.kind == .selectionBlock })
        return (units: sortedUnits, selectionBlockIndex: selectionBlockIndex)
    }

    private static func selectionMoveDurationsPrefixSum(
        units: [SelectionMoveUnit]
    ) -> [Int] {
        var prefix: [Int] = Array(repeating: 0, count: units.count + 1)
        for index in units.indices {
            prefix[index + 1] = prefix[index] + units[index].durationFrames
        }
        return prefix
    }

    private static func leadingDuration(
        before index: Int,
        from prefixSum: [Int]
    ) -> Int {
        guard index > 0 else {
            return 0
        }
        return prefixSum[index]
    }

    private static func trailingDuration(
        after index: Int,
        from prefixSum: [Int]
    ) -> Int {
        let totalDuration = prefixSum.last ?? 0
        guard index + 1 < prefixSum.count else {
            return 0
        }
        return totalDuration - prefixSum[index + 1]
    }

    private static func minimumFrameCapacity(before index: Int, minimumFrames: Int) -> Int {
        max(0, index) * max(1, minimumFrames)
    }

    private static func maximumFrameWithTrailingCapacity(
        after index: Int,
        totalFrames: Int,
        rowCount: Int,
        minimumFrames: Int
    ) -> Int {
        let trailingCount = max(0, rowCount - index - 1)
        return max(0, totalFrames - trailingCount * max(1, minimumFrames))
    }

    private static func moveMinimumFrameCapacity(
        rows: [SubtitleSegment],
        before index: Int,
        minimumFrames: Int
    ) -> Int {
        guard index > 0 else { return 0 }
        return rows[..<index].reduce(0) { total, segment in
            total + (segment.isGap ? 0 : max(1, minimumFrames))
        }
    }

    private static func moveMinimumFrameCapacity(
        rows: [SubtitleSegment],
        after index: Int,
        minimumFrames: Int
    ) -> Int {
        guard index < rows.count - 1 else { return 0 }
        return rows[(index + 1)...].reduce(0) { total, segment in
            total + (segment.isGap ? 0 : max(1, minimumFrames))
        }
    }

    private static func closestFrame(
        to requestedFrame: Int,
        candidates: [Int],
        minimumFrame: Int,
        maximumFrame: Int
    ) -> Int {
        let clampedMinimum = max(minimumFrame, min(maximumFrame, requestedFrame))
        guard !candidates.isEmpty else {
            return clampedMinimum
        }

        var bestFrame = clampedMinimum
        var bestDistance = Int.max

        for candidate in candidates {
            let clampedCandidate = max(minimumFrame, min(maximumFrame, candidate))
            let distance = abs(clampedCandidate - requestedFrame)
            if distance < bestDistance || (distance == bestDistance && clampedCandidate < bestFrame) {
                bestDistance = distance
                bestFrame = clampedCandidate
            }
        }

        return bestFrame
    }

    private static func setEndAndPushLeft(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        index: Int,
        endFrame: Int,
        minimumFrames: Int
    ) {
        guard rows.indices.contains(index) else { return }
        let segment = rows[index]
        guard let range = ranges[segment.id] else { return }
        let minFrames = max(1, minimumFrames)
        let startFrame = min(range.startFrame, max(0, endFrame - minFrames))
        ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame)
        pushLeft(
            ranges: &ranges,
            rows: rows,
            from: index - 1,
            boundaryFrame: startFrame,
            minimumFrames: minFrames
        )
    }

    private static func pushLeft(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        from index: Int,
        boundaryFrame: Int,
        minimumFrames: Int
    ) {
        guard index >= 0 else { return }
        let minFrames = max(1, minimumFrames)
        var boundary = max(0, boundaryFrame)
        var rowIndex = index
        while rowIndex >= 0 {
            let segment = rows[rowIndex]
            guard let range = ranges[segment.id] else {
                rowIndex -= 1
                continue
            }
            guard range.endFrame > boundary else { break }
            let endFrame = boundary
            let startFrame = min(range.startFrame, max(0, endFrame - minFrames))
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame)
            boundary = startFrame
            rowIndex -= 1
        }
    }

    private static func setStartAndPushRight(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        index: Int,
        startFrame: Int,
        minimumFrames: Int
    ) {
        guard rows.indices.contains(index) else { return }
        let segment = rows[index]
        guard let range = ranges[segment.id] else { return }
        let minFrames = max(1, minimumFrames)
        let endFrame = max(range.endFrame, startFrame + minFrames)
        ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame)
        pushRight(
            ranges: &ranges,
            rows: rows,
            from: index + 1,
            boundaryFrame: endFrame,
            minimumFrames: minFrames
        )
    }

    private static func pushRight(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        from index: Int,
        boundaryFrame: Int,
        minimumFrames: Int
    ) {
        guard index < rows.count else { return }
        let minFrames = max(1, minimumFrames)
        var boundary = max(0, boundaryFrame)
        var rowIndex = index
        while rowIndex < rows.count {
            let segment = rows[rowIndex]
            guard let range = ranges[segment.id] else {
                rowIndex += 1
                continue
            }
            guard range.startFrame < boundary else { break }
            let startFrame = boundary
            let endFrame = max(range.endFrame, startFrame + minFrames)
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame)
            boundary = endFrame
            rowIndex += 1
        }
    }

    private static func trimPreviousOverwrittenRows(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        deletedIDs: inout Set<UUID>,
        rows: [SubtitleSegment],
        from index: Int,
        boundaryFrame: Int,
        minimumFrames: Int,
        fps: Double
    ) {
        guard index >= 0 else { return }
        var rowIndex = index
        let boundary = max(0, boundaryFrame)
        while rowIndex >= 0 {
            let segment = rows[rowIndex]
            guard let range = ranges[segment.id] else {
                rowIndex -= 1
                continue
            }
            guard range.endFrame > boundary else { break }
            let deleteTolerance = deletionToleranceFrames(for: segment, minimumFrames: minimumFrames, fps: fps)
            if boundary <= range.startFrame + deleteTolerance {
                deletedIDs.insert(segment.id)
                ranges.removeValue(forKey: segment.id)
                rowIndex -= 1
                continue
            }
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: range.startFrame, endFrame: boundary)
            break
        }
    }

    private static func trimNextOverwrittenRows(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        deletedIDs: inout Set<UUID>,
        rows: [SubtitleSegment],
        from index: Int,
        boundaryFrame: Int,
        minimumFrames: Int,
        fps: Double
    ) {
        guard index < rows.count else { return }
        var rowIndex = index
        let boundary = max(0, boundaryFrame)
        while rowIndex < rows.count {
            let segment = rows[rowIndex]
            guard let range = ranges[segment.id] else {
                rowIndex += 1
                continue
            }
            guard range.startFrame < boundary else { break }
            let deleteTolerance = deletionToleranceFrames(for: segment, minimumFrames: minimumFrames, fps: fps)
            if boundary >= range.endFrame - deleteTolerance {
                deletedIDs.insert(segment.id)
                ranges.removeValue(forKey: segment.id)
                rowIndex += 1
                continue
            }
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: boundary, endFrame: range.endFrame)
            break
        }
    }

    private static func deletionToleranceFrames(
        for segment: SubtitleSegment,
        minimumFrames: Int,
        fps: Double
    ) -> Int {
        if segment.isGap {
            return max(1, FrameClockSync.frame(for: 0.05, fps: fps, mode: .ceil))
        }
        return max(1, minimumFrames)
    }

}

private struct SelectionMoveUnit {
    enum Kind: Equatable {
        case subtitle(UUID)
        case selectionBlock
    }

    let kind: Kind
    let originalOrder: Int
    let proposedStartFrame: Int
    let originalEndFrame: Int
    let durationFrames: Int
}

private struct ResolvedFrameAdjustment {
    let rows: [SubtitleSegment]
    let ranges: [UUID: SubtitleBoundaryFrameRange]
    var deletedIDs: Set<UUID> = []
    let didAdjust: Bool
}
