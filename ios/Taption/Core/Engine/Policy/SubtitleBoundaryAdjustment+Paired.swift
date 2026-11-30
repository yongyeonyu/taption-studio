import Foundation
import TaptionCoreEngine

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
        allowAttachedGapPairing: Bool = false,
        materializeReorderedRows: Bool = true
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil))
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        let ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = context?.rowIndexByID[segmentID]
            ?? rows.firstIndex(where: { $0.id == segmentID }) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let current = rows[index]
        guard let currentRange = ranges[current.id] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        if current.isGap {
            return resolvedSilenceBoundaryAdjustment(
                rows: rows,
                ranges: ranges,
                index: index,
                edge: edge,
                targetFrame: targetFrame,
                totalFrames: totalFrames
            )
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
                rightMoveInsertionCountsByEndFrame: false,
                materializeReorderedRows: materializeReorderedRows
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
                allowExactGapAttachment: (behavior == .singleEdge),
                inferredMaxEndFrame: context?.maxEndFrame
            )
        }
        if behavior == .diamondMove {
            return resolvedDetachedDiamondAdjustment(
                rows: rows,
                ranges: ranges,
                index: index,
                edge: edge,
                targetFrame: targetFrame,
                normalizedFPS: normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
        var delta = SubtitleBoundaryFrameRangeDelta(baseRanges: ranges)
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
            delta[current.id] = SubtitleBoundaryFrameRange(
                startFrame: adjustedFrame,
                endFrame: currentEndFrame
            )
            if let attachedPreviousIndex {
                setEndAndPushLeft(
                    delta: &delta,
                    rows: rows,
                    index: attachedPreviousIndex,
                    endFrame: adjustedFrame,
                    minimumFrames: neighborMinimumFrames
                )
            } else {
                pushLeft(
                    delta: &delta,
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
            delta[current.id] = SubtitleBoundaryFrameRange(
                startFrame: currentStartFrame,
                endFrame: adjustedFrame
            )
            if let attachedNextIndex {
                setStartAndPushRight(
                    delta: &delta,
                    rows: rows,
                    index: attachedNextIndex,
                    startFrame: adjustedFrame,
                    minimumFrames: neighborMinimumFrames
                )
            } else {
                pushRight(
                    delta: &delta,
                    rows: rows,
                    from: index + 1,
                    boundaryFrame: adjustedFrame,
                    minimumFrames: neighborMinimumFrames
                )
            }
        }

        return ResolvedFrameAdjustment(
            rows: rows,
            baseRanges: ranges,
            changedRanges: delta.changedRanges,
            didAdjust: delta.didAdjust
        )
    }

    /// A selected detached diamond owns exactly one edge. It may traverse the
    /// surrounding silence but never pushes, trims, merges, or deletes another
    /// subtitle.
    static func resolvedDetachedDiamondAdjustment(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        normalizedFPS: Double,
        totalFrames: Int,
        playheadFrame: Int?,
        enableMagnetSnapping: Bool,
        magnetSnappingStrengthStep: Int
    ) -> ResolvedFrameAdjustment {
        guard rows.indices.contains(index),
              let currentRange = ranges[rows[index].id] else {
            return ResolvedFrameAdjustment(
                rows: rows,
                ranges: ranges,
                didAdjust: false
            )
        }
        let minimumFrames = max(
            1,
            FrameClockSync.frame(
                for: 0.1,
                fps: normalizedFPS,
                mode: .ceil
            )
        )
        let draggedMinimumFrames = draggedSegmentMinimumFrames(
            currentDurationFrames:
                currentRange.endFrame - currentRange.startFrame,
            comfortMinimumFrames: minimumFrames
        )
        let resolvedTotalFrames = max(
            totalFrames,
            targetFrame,
            maxEndFrame(ranges)
        )
        let candidates = enableMagnetSnapping
            ? snapCandidates(
                from: rows,
                ranges: ranges,
                totalFrames: resolvedTotalFrames,
                excluding: rows[index].id,
                playheadFrame: playheadFrame
            )
            : []
        let minimumFrame: Int
        let maximumFrame: Int
        let originalFrame: Int
        switch edge {
        case .start:
            minimumFrame = rows[..<index]
                .last(where: { !$0.isGap })
                .flatMap { ranges[$0.id]?.endFrame }
                ?? 0
            maximumFrame = currentRange.endFrame - draggedMinimumFrames
            originalFrame = currentRange.startFrame
        case .end:
            minimumFrame = currentRange.startFrame + draggedMinimumFrames
            maximumFrame = rows[(index + 1)...]
                .first(where: { !$0.isGap })
                .flatMap { ranges[$0.id]?.startFrame }
                ?? resolvedTotalFrames
            originalFrame = currentRange.endFrame
        }
        guard maximumFrame >= minimumFrame else {
            return ResolvedFrameAdjustment(
                rows: rows,
                ranges: ranges,
                didAdjust: false
            )
        }
        let adjustedFrame = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: targetFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: minimumFrame,
            maximumFrame: maximumFrame,
            excludedOriginalFrames: Set([originalFrame]),
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        var delta = SubtitleBoundaryFrameRangeDelta(baseRanges: ranges)
        switch edge {
        case .start:
            delta[rows[index].id] = SubtitleBoundaryFrameRange(
                startFrame: adjustedFrame,
                endFrame: currentRange.endFrame
            )
        case .end:
            delta[rows[index].id] = SubtitleBoundaryFrameRange(
                startFrame: currentRange.startFrame,
                endFrame: adjustedFrame
            )
        }
        resizeStoredSilenceRows(
            besideDiamondAt: index,
            edge: edge,
            originalFrame: originalFrame,
            adjustedFrame: adjustedFrame,
            minimumSilenceFrames: minimumFrames,
            rows: rows,
            ranges: ranges,
            delta: &delta
        )
        return ResolvedFrameAdjustment(
            rows: rows,
            baseRanges: ranges,
            changedRanges: delta.changedRanges,
            deletedIDs: delta.deletedIDs,
            didAdjust: delta.didAdjust
        )
    }

    /// SEGEDT1130: recognition stores silence as real rows. A diamond that
    /// travels through that silence keeps the rows in step: a silence row the
    /// edge enters is trimmed (removed once nothing is left), and the silence
    /// row that touched the edge follows it when the edge retreats. A silence
    /// row left shorter than the 0.1 s row minimum is removed as well: the
    /// seconds seam would pad it back to 0.1 s, over the subtitle. Other
    /// subtitles are never touched.
    static func resizeStoredSilenceRows(
        besideDiamondAt index: Int,
        edge: SubtitleBoundaryEdge,
        originalFrame: Int,
        adjustedFrame: Int,
        minimumSilenceFrames: Int,
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        delta: inout SubtitleBoundaryFrameRangeDelta
    ) {
        guard diamondResizesStoredSilenceRows else { return }
        switch edge {
        case .end:
            var isNearest = true
            for row in rows[(index + 1)...] {
                guard row.isGap, let range = ranges[row.id] else { break }
                let touchedEdge = isNearest && abs(range.startFrame - originalFrame) <= 1
                isNearest = false
                let resizes = range.startFrame < adjustedFrame
                    || (touchedEdge && adjustedFrame < range.startFrame)
                if resizes, range.endFrame - adjustedFrame < minimumSilenceFrames {
                    delta[row.id] = nil
                } else if range.startFrame < adjustedFrame
                            || (touchedEdge && adjustedFrame < range.startFrame) {
                    delta[row.id] = SubtitleBoundaryFrameRange(
                        startFrame: adjustedFrame,
                        endFrame: range.endFrame
                    )
                }
            }
        case .start:
            var isNearest = true
            for row in rows[..<index].reversed() {
                guard row.isGap, let range = ranges[row.id] else { break }
                let touchedEdge = isNearest && abs(range.endFrame - originalFrame) <= 1
                isNearest = false
                let resizes = range.endFrame > adjustedFrame
                    || (touchedEdge && adjustedFrame > range.endFrame)
                if resizes, adjustedFrame - range.startFrame < minimumSilenceFrames {
                    delta[row.id] = nil
                } else if range.endFrame > adjustedFrame
                            || (touchedEdge && adjustedFrame > range.endFrame) {
                    delta[row.id] = SubtitleBoundaryFrameRange(
                        startFrame: range.startFrame,
                        endFrame: adjustedFrame
                    )
                }
            }
        }
    }

    static let diamondResizesStoredSilenceRows = true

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
        rightMoveInsertionCountsByEndFrame: Bool = true,
        materializeReorderedRows: Bool = true
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        let ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = context?.rowIndexByID[segmentID]
                ?? rows.firstIndex(where: { $0.id == segmentID }),
              let currentRange = ranges[segmentID] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        // Exact self-snap is a terminal no-op. Resolve it before cursor/index
        // work so preview and commit cannot repack unrelated rows.
        if targetStartFrame == currentRange.startFrame {
            return ResolvedFrameAdjustment(
                rows: rows,
                ranges: ranges,
                didAdjust: false
            )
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
            let usesExactTargetBoundary = rows.lazy.contains { row in
                guard row.id != segmentID,
                      let range = ranges[row.id] else { return false }
                return range.startFrame == targetStartFrame
                    || range.endFrame == targetStartFrame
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
                    targetStartFrame: targetStartFrame,
                    materializeRows: materializeReorderedRows
                )
            }
            return resolvedWholeSegmentReorder(
                rows: rows,
                ranges: ranges,
                movingIndex: index,
                destinationIndex: desiredInsertionIndex,
                materializeRows: materializeReorderedRows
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
        let movedStart: Int
        if enableMagnetSnapping {
            let baseSnapCandidates = snapCandidates(
                from: rows,
                ranges: ranges,
                totalFrames: resolvedTotalFrames,
                excluding: segmentID,
                playheadFrame: playheadFrame
            )
            let resolvedSnapCandidates = suppressGapCandidateSnap
                ? baseSnapCandidates.filter { $0.kind != "gap" }
                : baseSnapCandidates
            let excludedOriginalFrames = Set([
                currentRange.startFrame,
                currentRange.endFrame
            ])
            let startSnapped = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: clampedStart,
                candidates: resolvedSnapCandidates,
                fps: normalizedFPS,
                minimumFrame: lowerFrame,
                maximumFrame: upperFrame,
                excludedOriginalFrames: excludedOriginalFrames,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: clampedStart + durationFrames,
                candidates: resolvedSnapCandidates,
                fps: normalizedFPS,
                minimumFrame: lowerFrame + durationFrames,
                maximumFrame: upperFrame + durationFrames,
                excludedOriginalFrames: excludedOriginalFrames,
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
            movedStart = closestFrame(
                to: clampedStart,
                candidates: moveCandidates,
                minimumFrame: lowerFrame,
                maximumFrame: upperFrame
            )
        } else {
            movedStart = clampedStart
        }
        var delta = SubtitleBoundaryFrameRangeDelta(baseRanges: ranges)
        delta[segmentID] = SubtitleBoundaryFrameRange(
            startFrame: movedStart,
            endFrame: movedStart + durationFrames
        )

        return ResolvedFrameAdjustment(
            rows: rows,
            baseRanges: ranges,
            changedRanges: delta.changedRanges,
            didAdjust: delta.didAdjust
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
            return subtitles
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let materializedRanges = adjustment.ranges
        let rows = adjustment.rows.compactMap { segment -> SubtitleSegment? in
            guard !adjustment.deletedIDs.contains(segment.id) else {
                return nil
            }
            guard let range = materializedRanges[segment.id] else {
                return segment
            }
            return segment.updatingTiming(startFrame: range.startFrame, endFrame: range.endFrame, fps: normalizedFPS)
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
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        precomputedDestinationIndex: Int? = nil,
        materializeReorderedRows: Bool = true
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        let ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = context?.rowIndexByID[segmentID]
                ?? rows.firstIndex(where: { $0.id == segmentID }),
              let movingRange = ranges[segmentID] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        if targetStartFrame == movingRange.startFrame {
            return ResolvedFrameAdjustment(
                rows: rows,
                ranges: ranges,
                didAdjust: false
            )
        }

        let destinationIndex = precomputedDestinationIndex.map {
            min(max($0, 0), max(0, rows.count - 1))
        } ?? finishedWholeSegmentMoveInsertionIndex(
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
                destinationIndex: destinationIndex,
                materializeRows: materializeReorderedRows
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
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            materializeReorderedRows: materializeReorderedRows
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
        destinationIndex: Int,
        materializeRows: Bool = true
    ) -> ResolvedFrameAdjustment {
        let packaged = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows,
            ranges: ranges,
            movingIndex: movingIndex,
            destinationIndex: destinationIndex,
            materializeRows: materializeRows,
            id: \.id,
            frameRange: {
                PackagedSubtitleSegmentFrameRange(
                    startFrame: $0.startFrame,
                    endFrame: $0.endFrame,
                    allowsZeroDuration: $0.startFrame == $0.endFrame
                )
            },
            makeFrameRange: {
                SubtitleBoundaryFrameRange(
                    startFrame: $0,
                    endFrame: $1,
                    allowsZeroDuration: $0 == $1
                )
            }
        )
        return ResolvedFrameAdjustment(
            rows: packaged.rows,
            baseRanges: ranges,
            changedRanges: packaged.changedRanges,
            affectedSegmentIDs: packaged.affectedSegmentIDs,
            didAdjust: packaged.didAdjust
        )
    }

    static func resolvedWholeSegmentReorderFromTargetBoundary(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        destinationIndex: Int,
        targetStartFrame: Int,
        materializeRows: Bool = true
    ) -> ResolvedFrameAdjustment {
        guard rows.indices.contains(movingIndex) else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        let insertionIndex = min(max(destinationIndex, 0), rows.count - 1)
        guard insertionIndex != movingIndex else {
            return ResolvedFrameAdjustment(
                rows: rows,
                ranges: ranges,
                didAdjust: false
            )
        }
        let movingSegment = rows[movingIndex]
        let reorderedAffectedRows: [SubtitleSegment]
        if movingIndex < insertionIndex {
            reorderedAffectedRows = Array(rows[movingIndex...insertionIndex])
        } else {
            reorderedAffectedRows = Array(rows[insertionIndex...movingIndex])
        }
        func reorderedRow(at offset: Int) -> SubtitleSegment {
            if offset == insertionIndex {
                return movingSegment
            }
            if movingIndex < insertionIndex,
               offset >= movingIndex,
               offset < insertionIndex {
                return rows[offset + 1]
            }
            if movingIndex > insertionIndex,
               offset > insertionIndex,
               offset <= movingIndex {
                return rows[offset - 1]
            }
            return rows[offset]
        }

        var delta = SubtitleBoundaryFrameRangeDelta(baseRanges: ranges)
        var cursor = targetStartFrame
        if movingIndex < insertionIndex, let _ = ranges[movingSegment.id]?.startFrame {
            // Rightward move: we need to pack the segments before the insertionIndex (which were shifted left)
            // so that the last one ends at targetStartFrame.
            var rightCursor = targetStartFrame
            for offset in (movingIndex..<insertionIndex).reversed() {
                let segment = reorderedRow(at: offset)
                guard let originalRange = ranges[segment.id] else { continue }
                let durationFrames = max(1, originalRange.endFrame - originalRange.startFrame)
                delta[segment.id] = SubtitleBoundaryFrameRange(
                    startFrame: rightCursor - durationFrames,
                    endFrame: rightCursor
                )
                rightCursor -= durationFrames
            }

            // Push left any segments before movingIndex if they overlap
            var leftPushCursor = rightCursor
            for offset in (0..<movingIndex).reversed() {
                let segment = reorderedRow(at: offset)
                guard let originalRange = ranges[segment.id] else { continue }
                if originalRange.endFrame <= leftPushCursor {
                    break // No overlap
                }
                let durationFrames = max(1, originalRange.endFrame - originalRange.startFrame)
                delta[segment.id] = SubtitleBoundaryFrameRange(
                    startFrame: leftPushCursor - durationFrames,
                    endFrame: leftPushCursor
                )
                leftPushCursor -= durationFrames
            }
        }

        for offset in insertionIndex..<rows.count {
            let segment = reorderedRow(at: offset)
            guard let originalRange = ranges[segment.id] else { continue }
            let durationFrames = max(1, originalRange.endFrame - originalRange.startFrame)
            if offset != insertionIndex, cursor <= originalRange.startFrame {
                break
            }
            delta[segment.id] = SubtitleBoundaryFrameRange(
                startFrame: cursor,
                endFrame: cursor + durationFrames
            )
            cursor += durationFrames
        }

        let outputRows: [SubtitleSegment]
        if materializeRows {
            outputRows = rows.indices.map(reorderedRow(at:))
        } else {
            outputRows = rows
        }
        return ResolvedFrameAdjustment(
            rows: outputRows,
            baseRanges: ranges,
            changedRanges: delta.changedRanges,
            affectedSegmentIDs: Set(reorderedAffectedRows.map(\.id))
                .union(delta.changedRanges.keys),
            didAdjust: true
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
