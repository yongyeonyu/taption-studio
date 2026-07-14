import Foundation

extension SubtitleBoundaryAdjustment {
    private static let gapAttachMagnetThresholdFrames = 5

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

    static func resolvedSingleEdgeGapClosingShiftAdjustment(
        rows: [SubtitleSegment],
        ranges sourceRanges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        normalizedFPS: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> ResolvedFrameAdjustment? {
        var ranges = sourceRanges
        guard rows.indices.contains(index) else { return nil }
        let current = rows[index]
        guard let currentRange = ranges[current.id] else { return nil }

        let inferredTotalFrames = maxEndFrame(ranges)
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
        let originalRanges = ranges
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
            let minimumGapFrame = min(currentRange.startFrame, previousRange.endFrame + 1)
            let minimumFrame = gapClosingAttachmentAllowed(
                requestedFrame: targetFrame,
                attachmentFrame: previousRange.endFrame,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
                ? previousRange.endFrame
                : minimumGapFrame
            let adjustedStart = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: minimumFrame,
                maximumFrame: currentRange.startFrame,
                excludedOriginalFrames: Set([currentRange.startFrame]),
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(
                startFrame: adjustedStart,
                endFrame: adjustedStart + (currentRange.endFrame - currentRange.startFrame)
            )

        case .end:
            guard index + 1 < rows.count,
                  let nextRange = ranges[rows[index + 1].id],
                  nextRange.startFrame > currentRange.endFrame + toleranceFrames,
                  targetFrame > currentRange.endFrame,
                  targetFrame <= nextRange.startFrame else {
                return nil
            }
            let maximumGapFrame = max(currentRange.endFrame, nextRange.startFrame - 1)
            let maximumFrame = gapClosingAttachmentAllowed(
                requestedFrame: targetFrame,
                attachmentFrame: nextRange.startFrame,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
                ? nextRange.startFrame
                : maximumGapFrame
            let adjustedEnd = SubtitleBoundarySnapping.snapFrame(
                requestedFrame: targetFrame,
                candidates: snapCandidates,
                fps: normalizedFPS,
                minimumFrame: currentRange.endFrame,
                maximumFrame: maximumFrame,
                excludedOriginalFrames: Set([currentRange.endFrame]),
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            ranges[current.id] = SubtitleBoundaryFrameRange(
                startFrame: adjustedEnd - (currentRange.endFrame - currentRange.startFrame),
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
        allowExactGapAttachment: Bool = false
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
        let snapCandidates = enableMagnetSnapping
            ? snapCandidates(
                from: rows,
                ranges: ranges,
                totalFrames: resolvedTotalFrames,
                excluding: current.id,
                playheadFrame: playheadFrame
            )
            : []
        let originalRanges = ranges
        var deletedIDs = Set<UUID>()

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
            let upperFrame = currentEndFrame - minimumFrames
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
