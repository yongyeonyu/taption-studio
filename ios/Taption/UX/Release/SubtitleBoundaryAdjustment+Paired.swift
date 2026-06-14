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
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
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
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        var ranges = context?.ranges ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = rows.firstIndex(where: { $0.id == segmentID }),
              let currentRange = ranges[segmentID] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        let durationFrames = max(1, currentRange.endFrame - currentRange.startFrame)
        let inferredTotalFrames = maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, inferredTotalFrames, currentRange.endFrame)
        let requestedCursorFrame = max(0, targetStartFrame)
        let suppressGapCandidateSnap = shouldSuppressGapCandidateSnap(
            from: rows,
            ranges: ranges,
            segmentID: segmentID,
            targetStartFrame: requestedCursorFrame
        )
        let timelineClampedStart = max(
            0,
            min(max(0, resolvedTotalFrames - durationFrames), targetStartFrame)
        )
        let desiredInsertionIndex = wholeSegmentMoveInsertionIndex(
            rows: rows,
            ranges: ranges,
            movingIndex: index,
            targetCursorFrame: requestedCursorFrame
        )
        if desiredInsertionIndex != index {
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
                guard !row.isGap else { return nil }
                return ranges[row.id]?.endFrame
            }
            .first
        let nextBoundaryFrame = rows[(index + 1)...]
            .lazy
            .compactMap { row -> Int? in
                guard !row.isGap else { return nil }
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
        targetCursorFrame: Int
    ) -> Int {
        guard rows.indices.contains(movingIndex) else {
            return movingIndex
        }

        let movingRange = ranges[rows[movingIndex].id] ?? SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 0)
        let durationFrames = max(1, movingRange.endFrame - movingRange.startFrame)
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            targetCursorFrame < movingRange.startFrame
            ? .left
            : (targetCursorFrame > movingRange.startFrame ? .right : .none)

        let cursorFrame = switch direction {
        case .left:
            targetCursorFrame
        case .right:
            targetCursorFrame + durationFrames
        case .none:
            movingRange.startFrame
        }
        let otherRealRows = rows.enumerated().filter {
            $0.offset != movingIndex && !rows[$0.offset].isGap
        }

        let insertionIndex: Int = if cursorFrame == movingRange.startFrame {
            movingIndex
        } else {
            otherRealRows.reduce(0) { currentCount, entry in
                guard let range = ranges[entry.element.id] else {
                    return currentCount
                }

                let isAheadOfCursor: Bool = switch direction {
                case .right:
                    range.startFrame <= cursorFrame
                case .left:
                    range.endFrame <= cursorFrame
                case .none:
                    false
                }

                guard isAheadOfCursor else {
                    return currentCount
                }
                return min(currentCount + 1, max(0, rows.count - 1))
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

        let movingRange = ranges[rows[movingIndex].id] ?? SubtitleBoundaryFrameRange(startFrame: 0, endFrame: 0)
        let durationFrames = max(1, movingRange.endFrame - movingRange.startFrame)
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            targetStartFrame < movingRange.startFrame
            ? .left
            : (targetStartFrame > movingRange.startFrame ? .right : .none)
        let cursorFrame = switch direction {
        case .left:
            targetStartFrame
        case .right:
            targetStartFrame + durationFrames
        case .none:
            movingRange.startFrame
        }
        let otherRealRows = rows.enumerated().filter {
            $0.offset != movingIndex && !rows[$0.offset].isGap
        }

        let insertionIndex: Int = if cursorFrame == movingRange.startFrame {
            movingIndex
        } else {
            otherRealRows.reduce(0) { currentCount, entry in
                guard let range = ranges[entry.element.id],
                      direction != .none,
                      range.endFrame <= cursorFrame else {
                    return currentCount
                }
                return min(currentCount + 1, max(0, rows.count - 1))
            }
        }

        return min(max(insertionIndex, 0), max(0, rows.count - 1))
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
