import Foundation

extension SubtitleBoundaryAdjustment {
    private static let gapAttachMagnetThresholdFrames = 5

    /// SILSHR1130 (owner 2026-11-30): shrinking a silence row by one edge is a
    /// local trim. The neighbours stay where they are and the freed frames
    /// show as a new silence row (the timeline derives one for empty space).
    /// Negative-check switch: false restores the ripple on shrink.
    static let silenceShrinkIsLocalTrim = true

    /// A silence row is a first-class frame interval. Dragging one edge changes
    /// that interval and ripples the complete prefix/suffix rigidly, preserving
    /// every real subtitle duration. Adjacent silence rows share the seam and
    /// redistribute only their combined span. No overwrite/merge policy enters
    /// this route.
    static func resolvedSilenceBoundaryAdjustment(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        totalFrames: Int
    ) -> ResolvedFrameAdjustment {
        guard rows.indices.contains(index),
              rows[index].isGap,
              let currentRange = ranges[rows[index].id] else {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        let resolvedTotalFrames = max(1, totalFrames)

        // The outside edge of a leading/trailing silence row is the media
        // boundary and cannot move.
        if edge == .start, currentRange.startFrame == 0 {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }
        if edge == .end, currentRange.endFrame == resolvedTotalFrames {
            return ResolvedFrameAdjustment(rows: rows, ranges: ranges, didAdjust: false)
        }

        var delta = SubtitleBoundaryFrameRangeDelta(baseRanges: ranges)
        switch edge {
        case .start:
            if index > 0,
               rows[index - 1].isGap,
               let previousRange = ranges[rows[index - 1].id],
               previousRange.endFrame == currentRange.startFrame {
                let seam = min(
                    max(targetFrame, previousRange.startFrame),
                    currentRange.endFrame
                )
                assignSilenceRange(
                    segmentID: rows[index - 1].id,
                    startFrame: previousRange.startFrame,
                    endFrame: seam,
                    delta: &delta
                )
                assignSilenceRange(
                    segmentID: rows[index].id,
                    startFrame: seam,
                    endFrame: currentRange.endFrame,
                    delta: &delta
                )
            } else if silenceShrinkIsLocalTrim,
                      targetFrame > currentRange.startFrame,
                      targetFrame < currentRange.endFrame {
                assignSilenceRange(
                    segmentID: rows[index].id,
                    startFrame: targetFrame,
                    endFrame: currentRange.endFrame,
                    delta: &delta
                )
            } else {
                let earliestPrefixStart = rows[..<index].compactMap {
                    ranges[$0.id]?.startFrame
                }.min() ?? 0
                let pinnedLeadingGapID: UUID? = rows[..<index].first.flatMap { row in
                    guard row.isGap,
                          ranges[row.id]?.startFrame == 0 else { return nil }
                    return row.id
                }
                let minimumDelta: Int
                if let pinnedLeadingGapID,
                   let pinnedRange = ranges[pinnedLeadingGapID] {
                    // Ripple every earlier row, but let the leading silence
                    // absorb the overflow so its outside edge stays at frame 0.
                    minimumDelta = -pinnedRange.endFrame
                } else {
                    minimumDelta = -earliestPrefixStart
                }
                let requestedDelta = min(targetFrame, currentRange.endFrame)
                    - currentRange.startFrame
                let frameDelta = max(requestedDelta, minimumDelta)
                let resolvedStartFrame = currentRange.startFrame + frameDelta
                for row in rows[..<index] {
                    guard let range = ranges[row.id] else { continue }
                    if row.id == pinnedLeadingGapID {
                        assignSilenceRange(
                            segmentID: row.id,
                            startFrame: 0,
                            endFrame: range.endFrame + frameDelta,
                            delta: &delta
                        )
                    } else {
                        delta[row.id] = SubtitleBoundaryFrameRange(
                            startFrame: range.startFrame + frameDelta,
                            endFrame: range.endFrame + frameDelta
                        )
                    }
                }
                assignSilenceRange(
                    segmentID: rows[index].id,
                    startFrame: resolvedStartFrame,
                    endFrame: currentRange.endFrame,
                    delta: &delta
                )
            }

        case .end:
            // Shrinking the leading silence is a local trim: keep the first
            // real cue at its original frame so the newly exposed remainder
            // stays visible as silence. Expansion still uses the ripple path
            // below, which prevents the gap from overlapping that cue.
            let hasAdjacentNextGap = index + 1 < rows.count
                && rows[index + 1].isGap
                && ranges[rows[index + 1].id]?.startFrame == currentRange.endFrame
            if silenceShrinkIsLocalTrim || currentRange.startFrame == 0,
               !hasAdjacentNextGap,
               targetFrame > currentRange.startFrame,
               targetFrame < currentRange.endFrame {
                assignSilenceRange(
                    segmentID: rows[index].id,
                    startFrame: currentRange.startFrame,
                    endFrame: targetFrame,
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
            if index + 1 < rows.count,
               rows[index + 1].isGap,
               let nextRange = ranges[rows[index + 1].id],
               nextRange.startFrame == currentRange.endFrame {
                let seam = min(
                    max(targetFrame, currentRange.startFrame),
                    nextRange.endFrame
                )
                assignSilenceRange(
                    segmentID: rows[index].id,
                    startFrame: currentRange.startFrame,
                    endFrame: seam,
                    delta: &delta
                )
                assignSilenceRange(
                    segmentID: rows[index + 1].id,
                    startFrame: seam,
                    endFrame: nextRange.endFrame,
                    delta: &delta
                )
            } else {
                let latestSuffixEnd: Int
                if index + 1 < rows.count {
                    latestSuffixEnd = rows[(index + 1)...].compactMap {
                        ranges[$0.id]?.endFrame
                    }.max() ?? currentRange.endFrame
                } else {
                    latestSuffixEnd = currentRange.endFrame
                }
                let pinnedTrailingGapID: UUID? = index + 1 < rows.count
                    ? rows[(index + 1)...].last.flatMap { row in
                        guard row.isGap,
                              ranges[row.id]?.endFrame == resolvedTotalFrames else {
                            return nil
                        }
                        return row.id
                    }
                    : nil
                let maximumDelta: Int
                if let pinnedTrailingGapID,
                   let pinnedRange = ranges[pinnedTrailingGapID] {
                    // Mirror the leading rule: the trailing silence absorbs
                    // the ripple while its outside edge stays at media end.
                    maximumDelta = resolvedTotalFrames - pinnedRange.startFrame
                } else {
                    maximumDelta = resolvedTotalFrames - latestSuffixEnd
                }
                let requestedDelta = max(targetFrame, currentRange.startFrame)
                    - currentRange.endFrame
                let frameDelta = min(requestedDelta, maximumDelta)
                let resolvedEndFrame = currentRange.endFrame + frameDelta
                assignSilenceRange(
                    segmentID: rows[index].id,
                    startFrame: currentRange.startFrame,
                    endFrame: resolvedEndFrame,
                    delta: &delta
                )
                if index + 1 < rows.count {
                    for row in rows[(index + 1)...] {
                        guard let range = ranges[row.id] else { continue }
                        if row.id == pinnedTrailingGapID {
                            assignSilenceRange(
                                segmentID: row.id,
                                startFrame: range.startFrame + frameDelta,
                                endFrame: resolvedTotalFrames,
                                delta: &delta
                            )
                        } else {
                            delta[row.id] = SubtitleBoundaryFrameRange(
                                startFrame: range.startFrame + frameDelta,
                                endFrame: range.endFrame + frameDelta
                            )
                        }
                    }
                }
            }
        }

        var previewRanges = delta.changedRanges
        for deletedID in delta.deletedIDs {
            let collapseFrame: Int
            if deletedID == rows[index].id {
                collapseFrame = edge == .start
                    ? currentRange.endFrame
                    : currentRange.startFrame
            } else if edge == .start {
                collapseFrame = ranges[deletedID]?.startFrame
                    ?? currentRange.startFrame
            } else {
                collapseFrame = ranges[deletedID]?.endFrame
                    ?? currentRange.endFrame
            }
            previewRanges[deletedID] = SubtitleBoundaryFrameRange(
                startFrame: collapseFrame,
                endFrame: collapseFrame,
                allowsZeroDuration: true
            )
        }
        return ResolvedFrameAdjustment(
            rows: rows,
            baseRanges: ranges,
            changedRanges: previewRanges,
            deletedIDs: delta.deletedIDs,
            didAdjust: delta.didAdjust
        )
    }

    private static func assignSilenceRange(
        segmentID: UUID,
        startFrame: Int,
        endFrame: Int,
        delta: inout SubtitleBoundaryFrameRangeDelta
    ) {
        if endFrame <= startFrame {
            delta[segmentID] = nil
        } else {
            delta[segmentID] = SubtitleBoundaryFrameRange(
                startFrame: startFrame,
                endFrame: endFrame
            )
        }
    }

    private static func gapClosingAttachmentAllowed(
        requestedFrame: Int,
        attachmentFrame: Int,
        enableMagnetSnapping: Bool,
        magnetSnappingStrengthStep: Int,
        allowExactAttachment: Bool = false
    ) -> Bool {
        if requestedFrame == attachmentFrame {
            return true
        }
        guard enableMagnetSnapping else { return false }
        return (allowExactAttachment && requestedFrame == attachmentFrame)
            || abs(requestedFrame - attachmentFrame)
                <= SubtitleBoundarySnapping.scaledThresholdFrames(
                    baseFrames: gapAttachMagnetThresholdFrames,
                    magnetSnappingStrengthStep: magnetSnappingStrengthStep
                )
    }

    static func resolvedSingleEdgeOverwriteAdjustment(
        rows: [SubtitleSegment],
        ranges sourceRanges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        normalizedFPS: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        allowExactGapAttachment: Bool = false,
        inferredMaxEndFrame: Int? = nil
    ) -> ResolvedFrameAdjustment {
        let ranges = sourceRanges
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
        // Owner directive 2026-07-29: an already sub-0.1s cue keeps only the
        // hard one-frame floor, so its own boundary can still be dragged.
        let draggedMinimumFrames = draggedSegmentMinimumFrames(
            currentDurationFrames: currentEndFrame - currentStartFrame,
            comfortMinimumFrames: minimumFrames
        )
        let inferredTotalFrames = inferredMaxEndFrame ?? maxEndFrame(ranges)
        let resolvedTotalFrames = max(totalFrames, targetFrame, inferredTotalFrames)
        let snapCandidates = enableMagnetSnapping
            ? snapCandidates(
                from: rows,
                ranges: ranges,
                totalFrames: resolvedTotalFrames,
                excluding: current.id,
                playheadFrame: playheadFrame
            )
            : []
        var delta = SubtitleBoundaryFrameRangeDelta(baseRanges: ranges)

        switch edge {
        case .start:
            var lowerFrame = 0
            if index > 0, let previousRange = ranges[rows[index - 1].id] {
                let hasGap = previousRange.endFrame < currentStartFrame
                if hasGap {
                    // A gap closes normally at the adjacent edge. Once the owner
                    // drags past that real subtitle edge, the pointer becomes the
                    // overwrite boundary and may trim/delete the crossed rows.
                    if targetFrame < previousRange.endFrame {
                        lowerFrame = 0
                    } else {
                        let minimumGapFrame = min(currentStartFrame, previousRange.endFrame + 1)
                        lowerFrame = gapClosingAttachmentAllowed(
                            requestedFrame: targetFrame,
                            attachmentFrame: previousRange.endFrame,
                            enableMagnetSnapping: enableMagnetSnapping,
                            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                            allowExactAttachment: allowExactGapAttachment
                        )
                            ? previousRange.endFrame
                            : minimumGapFrame
                    }
                } else {
                    if targetFrame < previousRange.endFrame {
                        lowerFrame = 0
                    } else {
                        lowerFrame = previousRange.endFrame
                    }
                }
            }
            let upperFrame = currentEndFrame - draggedMinimumFrames
            guard upperFrame >= 0 else {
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
            guard let trimmedRange = SubtitleSegmentInteractionEngineAdapter.trimRange(
                currentRange,
                edge: .start,
                targetFrame: adjustedFrame,
                totalFrames: resolvedTotalFrames,
                minimumDurationFrames: draggedMinimumFrames
            ) else {
                return ResolvedFrameAdjustment(
                    rows: rows,
                    ranges: ranges,
                    didAdjust: false
                )
            }
            delta[current.id] = trimmedRange
            if adjustedFrame < currentStartFrame {
                trimPreviousOverwrittenRows(
                    delta: &delta,
                    rows: rows,
                    from: index - 1,
                    boundaryFrame: adjustedFrame,
                    minimumFrames: minimumFrames,
                    fps: normalizedFPS
                )
            }

        case .end:
            let lowerFrame = currentStartFrame + draggedMinimumFrames
            var upperFrame = resolvedTotalFrames
            if index + 1 < rows.count, let nextRange = ranges[rows[index + 1].id] {
                let hasGap = nextRange.startFrame > currentEndFrame
                if hasGap {
                    // Keep an exact edge attachment non-destructive, but treat a
                    // real crossing as an overwrite even when a silence gap was
                    // traversed first.
                    if targetFrame > nextRange.startFrame {
                        upperFrame = resolvedTotalFrames
                    } else {
                        let maximumGapFrame = max(currentEndFrame, nextRange.startFrame - 1)
                        upperFrame = gapClosingAttachmentAllowed(
                            requestedFrame: targetFrame,
                            attachmentFrame: nextRange.startFrame,
                            enableMagnetSnapping: enableMagnetSnapping,
                            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                            allowExactAttachment: allowExactGapAttachment
                        )
                            ? nextRange.startFrame
                            : maximumGapFrame
                    }
                } else {
                    if targetFrame > nextRange.startFrame {
                        upperFrame = resolvedTotalFrames
                    } else {
                        upperFrame = nextRange.startFrame
                    }
                }
            }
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
            guard let trimmedRange = SubtitleSegmentInteractionEngineAdapter.trimRange(
                currentRange,
                edge: .end,
                targetFrame: adjustedFrame,
                totalFrames: resolvedTotalFrames,
                minimumDurationFrames: draggedMinimumFrames
            ) else {
                return ResolvedFrameAdjustment(
                    rows: rows,
                    ranges: ranges,
                    didAdjust: false
                )
            }
            delta[current.id] = trimmedRange
            if adjustedFrame > currentEndFrame {
                trimNextOverwrittenRows(
                    delta: &delta,
                    rows: rows,
                    from: index + 1,
                    boundaryFrame: adjustedFrame,
                    minimumFrames: minimumFrames,
                    fps: normalizedFPS
                )
            }
        }

        return ResolvedFrameAdjustment(
            rows: rows,
            baseRanges: ranges,
            changedRanges: delta.changedRanges,
            deletedIDs: delta.deletedIDs,
            didAdjust: delta.didAdjust
        )
    }

    static func trimPreviousOverwrittenRows(
        delta: inout SubtitleBoundaryFrameRangeDelta,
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
            guard let range = delta[segment.id] else {
                rowIndex -= 1
                continue
            }
            let deleteTolerance = deletionToleranceFrames(
                for: segment,
                minimumFrames: minimumFrames,
                fps: fps
            )
            if boundary <= range.startFrame + deleteTolerance {
                delta[segment.id] = nil
                rowIndex -= 1
                continue
            }
            guard range.endFrame > boundary else { break }
            delta[segment.id] = SubtitleBoundaryFrameRange(
                startFrame: range.startFrame,
                endFrame: boundary
            )
            break
        }
    }

    static func trimNextOverwrittenRows(
        delta: inout SubtitleBoundaryFrameRangeDelta,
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
            guard let range = delta[segment.id] else {
                rowIndex += 1
                continue
            }
            let deleteTolerance = deletionToleranceFrames(
                for: segment,
                minimumFrames: minimumFrames,
                fps: fps
            )
            if boundary >= range.endFrame - deleteTolerance {
                delta[segment.id] = nil
                rowIndex += 1
                continue
            }
            guard range.startFrame < boundary else { break }
            delta[segment.id] = SubtitleBoundaryFrameRange(
                startFrame: boundary,
                endFrame: range.endFrame
            )
            break
        }
    }

    static func trimPreviousOverwrittenRows(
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
            let deleteTolerance = deletionToleranceFrames(for: segment, minimumFrames: minimumFrames, fps: fps)
            if boundary <= range.startFrame + deleteTolerance {
                deletedIDs.insert(segment.id)
                ranges.removeValue(forKey: segment.id)
                rowIndex -= 1
                continue
            }
            guard range.endFrame > boundary else { break }
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: range.startFrame, endFrame: boundary)
            break
        }
    }

    static func trimNextOverwrittenRows(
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
            let deleteTolerance = deletionToleranceFrames(for: segment, minimumFrames: minimumFrames, fps: fps)
            if boundary >= range.endFrame - deleteTolerance {
                deletedIDs.insert(segment.id)
                ranges.removeValue(forKey: segment.id)
                rowIndex += 1
                continue
            }
            guard range.startFrame < boundary else { break }
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: boundary, endFrame: range.endFrame)
            break
        }
    }

    static func deletionToleranceFrames(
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
