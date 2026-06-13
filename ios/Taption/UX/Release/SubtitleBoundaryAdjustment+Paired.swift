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
        if behavior == .singleEdge || behavior == .singleEdgeMove {
            if behavior == .singleEdgeMove {
                let oppositeEdge: SubtitleBoundaryEdge = edge == .start ? .end : .start
                let hasOppositeAttachedBoundary = isBoundaryAttached(
                    rows: rows,
                    ranges: ranges,
                    index: index,
                    edge: oppositeEdge
                )
                let hasDraggedAttachedBoundary = isBoundaryAttached(
                    rows: rows,
                    ranges: ranges,
                    index: index,
                    edge: edge
                )
                if hasOppositeAttachedBoundary {
                    if hasDraggedAttachedBoundary {
                        return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
                    }
                    let targetStartFrame = edge == .start
                        ? targetFrame
                        : targetFrame - max(1, currentRange.endFrame - currentRange.startFrame)
                    return resolvedFrameMove(
                        from: rows,
                        segmentID: segmentID,
                        targetStartFrame: targetStartFrame,
                        fps: normalizedFPS,
                        totalFrames: totalFrames,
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
                if !hasOppositeAttachedBoundary {
                    if let gapClosingShift = resolvedSingleEdgeGapClosingShiftAdjustment(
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
                    ) {
                        return gapClosingShift
                    } else {
                        switch edge {
                        case .start:
                            if index > 0,
                               let previousRange = ranges[rows[index - 1].id],
                               previousRange.endFrame < currentRange.startFrame,
                               targetFrame < previousRange.endFrame {
                                let shift = previousRange.endFrame - currentRange.startFrame
                                ranges[current.id] = SubtitleBoundaryFrameRange(
                                    startFrame: previousRange.endFrame,
                                    endFrame: currentRange.endFrame + shift
                                )
                            }
                        case .end:
                            if index + 1 < rows.count,
                               let nextRange = ranges[rows[index + 1].id],
                               nextRange.startFrame > currentRange.endFrame,
                               targetFrame > nextRange.startFrame {
                                let shift = nextRange.startFrame - currentRange.endFrame
                                ranges[current.id] = SubtitleBoundaryFrameRange(
                                    startFrame: currentRange.startFrame + shift,
                                    endFrame: nextRange.startFrame
                                )
                            }
                        }
                    }
                }
            }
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
                allowExactGapAttachmentWithoutMagnet: (behavior == .singleEdge)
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
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil))
        let inferredTotalFrames = maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, inferredTotalFrames, currentRange.endFrame)
        let timelineClampedStart = max(
            0,
            min(max(0, resolvedTotalFrames - durationFrames), targetStartFrame)
        )
        let desiredInsertionIndex = wholeSegmentMoveInsertionIndex(
            rows: rows,
            ranges: ranges,
            movingIndex: index,
            targetStartFrame: timelineClampedStart,
            durationFrames: durationFrames
        )
        if desiredInsertionIndex != index {
            return resolvedWholeSegmentReorder(
                rows: rows,
                ranges: ranges,
                movingIndex: index,
                destinationIndex: desiredInsertionIndex
            )
        }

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

        let clampedStart = max(leadingCapacity, min(upperFrame, timelineClampedStart))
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
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: clampedStart + durationFrames,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: leadingCapacity + durationFrames,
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

    static func wholeSegmentMoveInsertionIndex(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        movingIndex: Int,
        targetStartFrame: Int,
        durationFrames: Int
    ) -> Int {
        let targetCenterFrame = Double(targetStartFrame) + (Double(durationFrames) / 2.0)
        var insertionIndex = 0
        for (index, segment) in rows.enumerated() {
            guard index != movingIndex,
                  let range = ranges[segment.id] else {
                continue
            }
            let centerFrame = (Double(range.startFrame) + Double(range.endFrame)) / 2.0
            if centerFrame < targetCenterFrame || (centerFrame == targetCenterFrame && index < movingIndex) {
                insertionIndex += 1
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
}
