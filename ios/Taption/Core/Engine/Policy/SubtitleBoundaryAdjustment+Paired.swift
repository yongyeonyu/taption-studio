import Foundation

extension SubtitleBoundaryAdjustment {
    static func resolvedFrameAdjustment(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        behavior: SubtitleBoundaryDragBehavior,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        allowAttachedGapPairing: Bool = false
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil))
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        var ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = context?.rowIndexByID[segmentID]
            ?? rows.firstIndex(where: { $0.id == segmentID }) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let current = rows[index]
        guard let currentRange = ranges[current.id] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        let isAttachedToEditableNeighbor = isBoundaryAttached(
            rows: rows,
            ranges: ranges,
            index: index,
            edge: edge
        )
        let isAttachedToGap =
            allowAttachedGapPairing
            && isBoundaryAttachedToGap(
                rows: rows,
                ranges: ranges,
                index: index,
                edge: edge
            )
        if behavior == .pairedBoundary,
           !isAttachedToEditableNeighbor,
           !isAttachedToGap {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        if behavior == .singleEdgeMove {
            let targetStartFrame = edge == .start
                ? targetFrame
                : targetFrame - max(1, currentRange.endFrame - currentRange.startFrame)
            return resolvedFrameMove(
                from: rows,
                segmentID: segmentID,
                targetStartFrame: targetStartFrame,
                fps: normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame,
                context: SubtitleBoundaryDragContext(
                    rows: rows,
                    ranges: ranges,
                    normalizedFPS: normalizedFPS,
                    totalFrames: totalFrames
                ),
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                rightMoveInsertionCountsByEndFrame: false
            )
        }
        if behavior == .singleEdge {
            return resolvedSingleEdgeOverwriteAdjustment(
                rows: rows,
                ranges: ranges,
                index: index,
                edge: edge,
                targetFrame: targetFrame,
                normalizedFPS: normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                allowExactGapAttachment: (behavior == .singleEdge)
            )
        }
        let currentStartFrame = currentRange.startFrame
        let currentEndFrame = currentRange.endFrame
        let inferredTotalFrames = context?.maxEndFrame ?? maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, targetFrame, inferredTotalFrames)
        let snapCandidates = enableMagnetSnapping
            ? snapCandidates(
                from: rows,
                ranges: ranges,
                totalFrames: resolvedTotalFrames,
                excluding: segmentID,
                playheadFrame: playheadFrame
            )
            : []
        let originalRanges = ranges
        let neighborMinimumFrames = minimumFrames
        // Owner directive 2026-07-29: the dragged segment's own floor drops to
        // one frame once it is already at or below 0.1s, so a micro cue's
        // paired boundary is not frozen. Neighbour capacity is untouched.
        let draggedMinimumFrames = draggedSegmentMinimumFrames(
            currentDurationFrames: currentEndFrame - currentStartFrame,
            comfortMinimumFrames: minimumFrames
        )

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
            let lowerFrame = moveMinimumFrameCapacity(rows: rows, before: index, minimumFrames: neighborMinimumFrames)
            let upperFrame = currentEndFrame - draggedMinimumFrames
            guard upperFrame >= lowerFrame else {
                return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
            }
            let adjustedFrame = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: lowerFrame,
                maximumFrame: upperFrame,
                excludedOriginalFrames: Set([currentStartFrame]),
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
            let lowerFrame = currentStartFrame + draggedMinimumFrames
            let upperFrame = max(
                0,
                resolvedTotalFrames - moveMinimumFrameCapacity(
                    rows: rows,
                    after: index,
                    minimumFrames: neighborMinimumFrames
                )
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
                excludedOriginalFrames: Set([currentEndFrame]),
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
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

    static func resolvedFrameMove(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        usesGapInclusiveMoveIndex: Bool = true,
        rightMoveInsertionCountsByEndFrame: Bool = true
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        var ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = rows.firstIndex(where: { $0.id == segmentID }),
              let currentRange = ranges[segmentID] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let durationFrames = max(1, currentRange.endFrame - currentRange.startFrame)
        let inferredTotalFrames = context?.maxEndFrame ?? maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, inferredTotalFrames, currentRange.endFrame)
        let requestedStartFrame = FrameClockSync.clampedFrame(targetStartFrame, totalFrames: resolvedTotalFrames)
        let requestedWholeMoveCursorFrame = SubtitleSegmentDragPreviewPolicy.wholeSegmentMoveInsertionCursorFrame(
            originalStartFrame: currentRange.startFrame,
            durationFrames: durationFrames,
            targetStartFrame: requestedStartFrame,
            totalFrames: resolvedTotalFrames
        )
        let moveDirection: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            requestedStartFrame < currentRange.startFrame
            ? .left
            : (requestedStartFrame > currentRange.startFrame ? .right : .none)
        let suppressGapCandidateSnap = usesGapInclusiveMoveIndex
            ? false
            : shouldSuppressGapCandidateSnap(
                from: rows,
                ranges: ranges,
                segmentID: segmentID,
                targetStartFrame: requestedStartFrame
            )
        let timelineClampedStart = max(
            0,
            min(max(0, resolvedTotalFrames - durationFrames), targetStartFrame)
        )
        let resolvedInsertionCursorFrame = usesGapInclusiveMoveIndex
            ? requestedWholeMoveCursorFrame
            : SubtitleSegmentDragPreviewPolicy.constrainedMoveCursorFrame(
                cursorFrame: requestedStartFrame,
                direction: moveDirection,
                source: rows.filter { !$0.isGap || $0.id == segmentID },
                fps: normalizedFPS,
                totalFrames: resolvedTotalFrames,
                excluding: [segmentID]
            )
        let desiredInsertionIndex: Int
        let usesCoveredRowInsertionIndex: Bool
        if usesGapInclusiveMoveIndex,
           !rightMoveInsertionCountsByEndFrame,
           moveDirection == .right,
           let coveredRowInsertionIndex = rightMoveCoveredRowInsertionIndex(
            rows: rows,
            ranges: ranges,
            movingIndex: index,
            cursorFrame: requestedWholeMoveCursorFrame
           ) {
            desiredInsertionIndex = coveredRowInsertionIndex
            usesCoveredRowInsertionIndex = true
        } else {
            let insertionFrame = usesGapInclusiveMoveIndex
                && !rightMoveInsertionCountsByEndFrame
                && moveDirection == .right
                ? targetStartFrame
                : resolvedInsertionCursorFrame
            desiredInsertionIndex = wholeSegmentMoveInsertionIndex(
                rows: rows,
                ranges: ranges,
                movingIndex: index,
                targetCursorFrame: insertionFrame,
                includesGapRows: usesGapInclusiveMoveIndex,
                rightMoveInsertionCountsByEndFrame: rightMoveInsertionCountsByEndFrame
            )
            usesCoveredRowInsertionIndex = false
        }
        if desiredInsertionIndex != index {
            let usesExactTargetBoundary = rows
                .filter { $0.id != segmentID }
                .compactMap { ranges[$0.id] }
                .contains { range in
                    range.startFrame == targetStartFrame || range.endFrame == targetStartFrame
                }
            if !usesGapInclusiveMoveIndex
                || (
                    !rightMoveInsertionCountsByEndFrame
                    && moveDirection == .right
                    && !usesCoveredRowInsertionIndex
                    && usesExactTargetBoundary
                ) {
                return resolvedWholeSegmentReorderFromTargetBoundary(
                    rows: rows,
                    ranges: ranges,
                    movingIndex: index,
                    destinationIndex: desiredInsertionIndex,
                    targetStartFrame: targetStartFrame
                )
            }
            return resolvedWholeSegmentReorder(
                rows: rows,
                ranges: ranges,
                movingIndex: index,
                destinationIndex: desiredInsertionIndex
            )
        }

        let previousBoundaryFrame = rows[..<index]
            .reversed()
            .lazy
            .compactMap { row -> Int? in
                guard usesGapInclusiveMoveIndex || !row.isGap else { return nil }
                return ranges[row.id]?.endFrame
            }
            .first
        let nextBoundaryFrame = rows[(index + 1)...]
            .lazy
            .compactMap { row -> Int? in
                guard usesGapInclusiveMoveIndex || !row.isGap else { return nil }
                return ranges[row.id]?.startFrame
            }
            .first
        let lowerFrame = max(0, previousBoundaryFrame ?? 0)
        let upperFrame = min(
            max(0, resolvedTotalFrames - durationFrames),
            max(0, (nextBoundaryFrame ?? resolvedTotalFrames) - durationFrames)
        )
        guard upperFrame >= lowerFrame else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let clampedStart = max(lowerFrame, min(upperFrame, timelineClampedStart))
        let baseSnapCandidates = snapCandidates(
            from: rows,
            ranges: ranges,
            totalFrames: resolvedTotalFrames,
            excluding: segmentID,
            playheadFrame: playheadFrame
        )
        let snapCandidates = suppressGapCandidateSnap
            ? baseSnapCandidates.filter { $0.kind != "gap" }
            : baseSnapCandidates
        let excludedOriginalFrames = Set([currentRange.startFrame, currentRange.endFrame])
        let startSnapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: clampedStart,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: lowerFrame,
            maximumFrame: upperFrame,
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: clampedStart + durationFrames,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: lowerFrame + durationFrames,
            maximumFrame: upperFrame + durationFrames,
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
            minimumFrame: lowerFrame,
            maximumFrame: upperFrame
        )
        let originalRanges = ranges
        ranges[segmentID] = SubtitleBoundaryFrameRange(
            startFrame: movedStart,
            endFrame: movedStart + durationFrames
        )

        return ResolvedFrameAdjustment(
            rows: rows,
            ranges: ranges,
            didAdjust: ranges != originalRanges
        )
    }

    static func wholeSegmentMoveInsertionIndex(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        targetCursorFrame: Int,
        includesGapRows: Bool = true,
        rightMoveInsertionCountsByEndFrame: Bool = true
    ) -> Int {
        guard rows.indices.contains(movingIndex) else {
            return movingIndex
        }

        guard includesGapRows else {
            return SubtitleSegmentIndexing.subtitleOnlyMoveInsertionIndex(
                rows: rows,
                movingIndex: movingIndex,
                cursorFrame: targetCursorFrame,
                rangeForSegment: { row in
                    ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
                }
            )
        }

        return SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            cursorFrame: targetCursorFrame,
            direction: ranges[rows[movingIndex].id].map { movingRange in
                targetCursorFrame < movingRange.startFrame
                    ? .left
                    : (targetCursorFrame > movingRange.startFrame ? .right : .none)
            } ?? .none,
            countsRightMoveByEndFrame: rightMoveInsertionCountsByEndFrame
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }
    }

    static func rightMoveCoveredRowInsertionIndex(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        cursorFrame: Int
    ) -> Int? {
        guard rows.indices.contains(movingIndex) else {
            return nil
        }
        guard let coveredOffset = rows.indices.first(where: { offset in
            guard offset > movingIndex,
                  let range = ranges[rows[offset].id] else {
                return false
            }
            return range.startFrame <= cursorFrame && cursorFrame <= range.endFrame
        }) else {
            return nil
        }
        var insertionIndex = 0
        for offset in rows.indices where offset != movingIndex {
            insertionIndex += 1
            if offset == coveredOffset {
                break
            }
        }
        return min(max(insertionIndex, 0), max(0, rows.count - 1))
    }

    static func finishedWholeSegmentMoveRows(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [SubtitleSegment] {
        let adjustment = resolvedFinishedWholeSegmentMove(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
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

    static func resolvedFinishedWholeSegmentMove(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        let ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = rows.firstIndex(where: { $0.id == segmentID }),
              let movingRange = ranges[segmentID] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let destinationIndex = finishedWholeSegmentMoveInsertionIndex(
            rows: rows,
            ranges: ranges,
            movingIndex: index,
            targetStartFrame: targetStartFrame
        )
        if destinationIndex != index {
            return resolvedWholeSegmentReorder(
                rows: rows,
                ranges: ranges,
                movingIndex: index,
                destinationIndex: destinationIndex
            )
        }

        return resolvedFrameMove(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: normalizedFPS,
            totalFrames: max(totalFrames, movingRange.endFrame),
            context: context,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    static func finishedWholeSegmentMoveInsertionIndex(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        targetStartFrame: Int
    ) -> Int {
        guard rows.indices.contains(movingIndex) else {
            return movingIndex
        }

        return SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            targetStartFrame: targetStartFrame
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }
    }

    static func resolvedWholeSegmentReorder(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        destinationIndex: Int
    ) -> ResolvedFrameAdjustment {
        guard rows.indices.contains(movingIndex) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        var reorderedRows = rows
        let movingSegment = reorderedRows.remove(at: movingIndex)
        let insertionIndex = min(max(destinationIndex, 0), reorderedRows.count)
        reorderedRows.insert(movingSegment, at: insertionIndex)

        let affectedLowerBound = min(movingIndex, insertionIndex)
        let affectedUpperBound = max(movingIndex, insertionIndex)
        var updatedRanges = ranges
        let affectedRows = Array(reorderedRows[affectedLowerBound...affectedUpperBound])
        let packStartFrame: Int
        if affectedLowerBound > 0,
           let previousRange = ranges[reorderedRows[affectedLowerBound - 1].id] {
            packStartFrame = previousRange.endFrame
        } else {
            packStartFrame = affectedRows.compactMap { ranges[$0.id]?.startFrame }.min() ?? 0
        }

        var cursor = packStartFrame
        for segment in affectedRows {
            guard let originalRange = ranges[segment.id] else { continue }
            let durationFrames = max(1, originalRange.endFrame - originalRange.startFrame)
            updatedRanges[segment.id] = SubtitleBoundaryFrameRange(
                startFrame: cursor,
                endFrame: cursor + durationFrames
            )
            cursor += durationFrames
        }

        let didAdjust = updatedRanges != ranges || reorderedRows.map(\.id) != rows.map(\.id)
        return ResolvedFrameAdjustment(
            rows: reorderedRows,
            ranges: updatedRanges,
            didAdjust: didAdjust
        )
    }

    static func resolvedWholeSegmentReorderFromTargetBoundary(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        destinationIndex: Int,
        targetStartFrame: Int
    ) -> ResolvedFrameAdjustment {
        guard rows.indices.contains(movingIndex) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        var reorderedRows = rows
        let movingSegment = reorderedRows.remove(at: movingIndex)
        let insertionIndex = min(max(destinationIndex, 0), reorderedRows.count)
        reorderedRows.insert(movingSegment, at: insertionIndex)

        var updatedRanges = ranges
        var cursor = targetStartFrame
        if movingIndex < insertionIndex, let _ = ranges[movingSegment.id]?.startFrame {
            // Rightward move: we need to pack the segments before the insertionIndex (which were shifted left)
            // so that the last one ends at targetStartFrame.
            var rightCursor = targetStartFrame
            for offset in (movingIndex..<insertionIndex).reversed() {
                let segment = reorderedRows[offset]
                guard let originalRange = ranges[segment.id] else { continue }
                let durationFrames = max(1, originalRange.endFrame - originalRange.startFrame)
                updatedRanges[segment.id] = SubtitleBoundaryFrameRange(
                    startFrame: rightCursor - durationFrames,
                    endFrame: rightCursor
                )
                rightCursor -= durationFrames
            }

            // Push left any segments before movingIndex if they overlap
            var leftPushCursor = rightCursor
            for offset in (0..<movingIndex).reversed() {
                let segment = reorderedRows[offset]
                guard let originalRange = ranges[segment.id] else { continue }
                if originalRange.endFrame <= leftPushCursor {
                    break // No overlap
                }
                let durationFrames = max(1, originalRange.endFrame - originalRange.startFrame)
                updatedRanges[segment.id] = SubtitleBoundaryFrameRange(
                    startFrame: leftPushCursor - durationFrames,
                    endFrame: leftPushCursor
                )
                leftPushCursor -= durationFrames
            }
        }

        for offset in insertionIndex..<reorderedRows.count {
            let segment = reorderedRows[offset]
            guard let originalRange = ranges[segment.id] else { continue }
            let durationFrames = max(1, originalRange.endFrame - originalRange.startFrame)
            if offset != insertionIndex, cursor <= originalRange.startFrame {
                break
            }
            updatedRanges[segment.id] = SubtitleBoundaryFrameRange(
                startFrame: cursor,
                endFrame: cursor + durationFrames
            )
            cursor += durationFrames
        }

        let didAdjust = updatedRanges != ranges || reorderedRows.map(\.id) != rows.map(\.id)
        return ResolvedFrameAdjustment(
            rows: reorderedRows,
            ranges: updatedRanges,
            didAdjust: didAdjust
        )
    }

    static func shouldSuppressGapCandidateSnap(
        from rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        segmentID: UUID,
        targetStartFrame: Int
    ) -> Bool {
        guard let index = rows.firstIndex(where: { $0.id == segmentID }),
              let currentRange = ranges[segmentID] else {
            return false
        }

        let isMovingLeft = targetStartFrame < currentRange.startFrame
        let isMovingRight = targetStartFrame > currentRange.startFrame

        if isMovingLeft {
            if let previousRealIndex = rows[..<index].lastIndex(where: { !$0.isGap }) {
                return rows[(previousRealIndex + 1)..<index].contains(where: { $0.isGap })
            }
            return rows[..<index].contains(where: { $0.isGap })
        }

        if isMovingRight {
            guard index + 1 < rows.count else {
                return false
            }
            if let nextRealIndex = rows[(index + 1)...].firstIndex(where: { !$0.isGap }) {
                return rows[(index + 1)..<nextRealIndex].contains(where: { $0.isGap })
            }
            return rows[(index + 1)...].contains(where: { $0.isGap })
        }

        return false
    }
}
