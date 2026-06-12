import Foundation

enum SubtitleMergeStyle: String, Sendable {
    case singleLine
    case doubleLine
}

struct SubtitleSegmentMergeProposal: Identifiable, Equatable, Sendable {
    enum Target: String, Sendable {
        case previous
        case next
    }

    enum Presentation: String, Sendable {
        case boundary
        case segmentLongPress
    }

    let id: UUID
    let leftSegmentID: UUID
    let rightSegmentID: UUID
    let keepSegmentID: UUID
    let coveredSegmentIDs: [UUID]
    let selectedSegmentIDs: [UUID]
    let draggedSegmentID: UUID
    let isMergeOnly: Bool
    let target: Target
    let proposedStartFrame: Int
    let proposedEndFrame: Int
    let presentation: Presentation
    let previewSubtitles: [SubtitleSegment]

    init(
        leftSegmentID: UUID,
        rightSegmentID: UUID,
        keepSegmentID: UUID,
        coveredSegmentIDs: [UUID],
        selectedSegmentIDs: [UUID]? = nil,
        draggedSegmentID: UUID,
        isMergeOnly: Bool = false,
        target: Target,
        proposedStartFrame: Int,
        proposedEndFrame: Int,
        presentation: Presentation = .boundary,
        previewSubtitles: [SubtitleSegment] = [],
        id: UUID = UUID()
    ) {
        let normalizedCoveredSegmentIDs = coveredSegmentIDs.filter { $0 != keepSegmentID }
        let normalizedSelectedSegmentIDs = selectedSegmentIDs ?? [leftSegmentID, rightSegmentID]
        self.id = id
        self.leftSegmentID = leftSegmentID
        self.rightSegmentID = rightSegmentID
        self.keepSegmentID = keepSegmentID
        self.coveredSegmentIDs = normalizedCoveredSegmentIDs
        self.selectedSegmentIDs = normalizedSelectedSegmentIDs
        self.draggedSegmentID = draggedSegmentID
        self.isMergeOnly = isMergeOnly
        self.target = target
        self.proposedStartFrame = proposedStartFrame
        self.proposedEndFrame = proposedEndFrame
        self.presentation = presentation
        self.previewSubtitles = previewSubtitles
    }

    var mergeSegmentIDs: (left: UUID, right: UUID) {
        (
            selectedSegmentIDs.first ?? leftSegmentID,
            selectedSegmentIDs.last ?? rightSegmentID
        )
    }

    var deleteSegmentID: UUID {
        coveredSegmentIDs.first ?? keepSegmentID
    }

    var selectionCount: Int {
        selectedSegmentIDs.count
    }

    var allowsOverwrite: Bool {
        !isMergeOnly
    }

    var allowsDelete: Bool {
        !isMergeOnly
    }

    static func == (lhs: SubtitleSegmentMergeProposal, rhs: SubtitleSegmentMergeProposal) -> Bool {
        lhs.leftSegmentID == rhs.leftSegmentID &&
            lhs.rightSegmentID == rhs.rightSegmentID &&
            lhs.keepSegmentID == rhs.keepSegmentID &&
            lhs.coveredSegmentIDs == rhs.coveredSegmentIDs &&
            lhs.selectedSegmentIDs == rhs.selectedSegmentIDs &&
            lhs.draggedSegmentID == rhs.draggedSegmentID &&
            lhs.isMergeOnly == rhs.isMergeOnly &&
            lhs.target == rhs.target &&
            lhs.proposedStartFrame == rhs.proposedStartFrame &&
            lhs.proposedEndFrame == rhs.proposedEndFrame &&
            lhs.presentation == rhs.presentation &&
            lhs.previewSubtitles == rhs.previewSubtitles
    }

    static func resolve(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> SubtitleSegmentMergeProposal? {
        resolveForDrag(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: targetFrame,
            fps: fps,
            totalFrames: totalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    static func resolveForDrag(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> SubtitleSegmentMergeProposal? {
        switch behavior {
        case .singleEdge, .singleEdgeMove:
            let sourceRows = orderedRealSubtitleRows(from: subtitles)
            if behavior == .singleEdge,
               let exactGapClosureProposal = exactDetachedGapClosureProposal(
                    from: sourceRows,
                    segmentID: segmentID,
                    edge: edge,
                    targetFrame: targetFrame,
                    fps: fps
               ) {
                return exactGapClosureProposal
            }
            let previewRows = orderedRealSubtitleRows(
                from: SubtitleBoundaryAdjustment.adjustedRows(
                    from: sourceRows,
                    segmentID: segmentID,
                    edge: edge,
                    targetFrame: targetFrame,
                    fps: fps,
                    totalFrames: totalFrames,
                    behavior: behavior,
                    enableMagnetSnapping: enableMagnetSnapping,
                    magnetSnappingStrengthStep: magnetSnappingStrengthStep
                )
            )
            let previewIDs = Set(previewRows.map(\.id))
            let coveredSegmentIDs = sourceRows
                .map(\.id)
                .filter { $0 != segmentID && !previewIDs.contains($0) }
            guard !coveredSegmentIDs.isEmpty,
                  let keepSegment = previewRows.first(where: { $0.id == segmentID }) else {
                return nil
            }
            let selectedSegmentIDs = sourceRows
                .map(\.id)
                .filter { $0 == segmentID || coveredSegmentIDs.contains($0) }
            let selectedSegments = sourceRows.filter { selectedSegmentIDs.contains($0.id) }
            let keepRange = FrameClockSync.segmentFrameRange(for: keepSegment, fps: fps)
            return SubtitleSegmentMergeProposal(
                leftSegmentID: selectedSegmentIDs.first ?? segmentID,
                rightSegmentID: selectedSegmentIDs.last ?? segmentID,
                keepSegmentID: segmentID,
                coveredSegmentIDs: coveredSegmentIDs,
                selectedSegmentIDs: selectedSegmentIDs,
                draggedSegmentID: segmentID,
                isMergeOnly: selectedSegments.contains(where: \.isBlankManualAddRow),
                target: edge == .start ? .previous : .next,
                proposedStartFrame: keepRange.lowerBound,
                proposedEndFrame: keepRange.upperBound,
                previewSubtitles: previewRows
            )
        case .pairedBoundary:
            return nil
        }
    }

    private static func exactDetachedGapClosureProposal(
        from sourceRows: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double
    ) -> SubtitleSegmentMergeProposal? {
        guard let index = sourceRows.firstIndex(where: { $0.id == segmentID }) else { return nil }
        let ranges = SubtitleBoundaryAdjustment.frameRanges(from: sourceRows, fps: fps)
        let current = sourceRows[index]
        guard let currentRange = ranges[current.id] else { return nil }

        switch edge {
        case .start:
            guard index > 0 else { return nil }
            let previous = sourceRows[index - 1]
            guard let previousRange = ranges[previous.id],
                  previousRange.endFrame < currentRange.startFrame,
                  targetFrame == previousRange.endFrame else {
                return nil
            }
            let previewRows = SubtitleTimelineRows.renumber(
                sourceRows
                    .filter { $0.id != previous.id }
                    .map { segment in
                        guard segment.id == current.id else { return segment }
                        return segment.updatingTiming(
                            start: FrameClockSync.time(for: previousRange.endFrame, fps: fps),
                            end: FrameClockSync.time(for: currentRange.endFrame, fps: fps)
                        )
                    }
            )
            return SubtitleSegmentMergeProposal(
                leftSegmentID: previous.id,
                rightSegmentID: current.id,
                keepSegmentID: current.id,
                coveredSegmentIDs: [previous.id],
                selectedSegmentIDs: [previous.id, current.id],
                draggedSegmentID: current.id,
                isMergeOnly: [previous, current].contains(where: \.isBlankManualAddRow),
                target: .previous,
                proposedStartFrame: previousRange.endFrame,
                proposedEndFrame: currentRange.endFrame,
                previewSubtitles: previewRows
            )

        case .end:
            guard index + 1 < sourceRows.count else { return nil }
            let next = sourceRows[index + 1]
            guard let nextRange = ranges[next.id],
                  nextRange.startFrame > currentRange.endFrame,
                  targetFrame == nextRange.startFrame else {
                return nil
            }
            let previewRows = SubtitleTimelineRows.renumber(
                sourceRows
                    .filter { $0.id != next.id }
                    .map { segment in
                        guard segment.id == current.id else { return segment }
                        return segment.updatingTiming(
                            start: FrameClockSync.time(for: currentRange.startFrame, fps: fps),
                            end: FrameClockSync.time(for: nextRange.startFrame, fps: fps)
                        )
                    }
            )
            return SubtitleSegmentMergeProposal(
                leftSegmentID: current.id,
                rightSegmentID: next.id,
                keepSegmentID: current.id,
                coveredSegmentIDs: [next.id],
                selectedSegmentIDs: [current.id, next.id],
                draggedSegmentID: current.id,
                isMergeOnly: [current, next].contains(where: \.isBlankManualAddRow),
                target: .next,
                proposedStartFrame: currentRange.startFrame,
                proposedEndFrame: nextRange.startFrame,
                previewSubtitles: previewRows
            )
        }
    }

    static func resolveForSegmentLongPress(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        target: Target,
        fps: Double,
        totalFrames: Int
    ) -> SubtitleSegmentMergeProposal? {
        let rows = SubtitleTimelineRows.renumber(subtitles)
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
        guard let index = rows.firstIndex(where: { $0.id == segmentID }) else { return nil }
        let ranges = SubtitleBoundaryAdjustment.frameRanges(from: rows, fps: fps)
        let resolvedTotalFrames = max(totalFrames, maxEndFrame(in: ranges), 1)

        switch target {
        case .previous:
            guard index > 0 else { return nil }
            let previous = rows[index - 1]
            let current = rows[index]
            guard let previousRange = ranges[previous.id],
                  let currentRange = ranges[current.id] else {
                return nil
            }
            return SubtitleSegmentMergeProposal(
                leftSegmentID: previous.id,
                rightSegmentID: current.id,
                keepSegmentID: current.id,
                coveredSegmentIDs: [previous.id],
                draggedSegmentID: current.id,
                isMergeOnly: [previous, current].contains(where: \.isBlankManualAddRow),
                target: .previous,
                proposedStartFrame: FrameClockSync.clampedFrame(previousRange.startFrame, totalFrames: resolvedTotalFrames),
                proposedEndFrame: FrameClockSync.clampedFrame(currentRange.endFrame, totalFrames: resolvedTotalFrames),
                presentation: .segmentLongPress
            )

        case .next:
            guard index + 1 < rows.count else { return nil }
            let current = rows[index]
            let next = rows[index + 1]
            guard let currentRange = ranges[current.id],
                  let nextRange = ranges[next.id] else {
                return nil
            }
            return SubtitleSegmentMergeProposal(
                leftSegmentID: current.id,
                rightSegmentID: next.id,
                keepSegmentID: current.id,
                coveredSegmentIDs: [next.id],
                draggedSegmentID: current.id,
                isMergeOnly: [current, next].contains(where: \.isBlankManualAddRow),
                target: .next,
                proposedStartFrame: FrameClockSync.clampedFrame(currentRange.startFrame, totalFrames: resolvedTotalFrames),
                proposedEndFrame: FrameClockSync.clampedFrame(nextRange.endFrame, totalFrames: resolvedTotalFrames),
                presentation: .segmentLongPress
            )
        }
    }

    static func previewFrameRangesRestoringCoveredSegment(
        proposal: SubtitleSegmentMergeProposal?,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        from subtitles: [SubtitleSegment],
        fps: Double
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        guard let proposal else { return previewFrameRanges }
        var resolved = previewFrameRanges
        let originalRanges = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: fps)
        for coveredSegmentID in proposal.coveredSegmentIDs {
            if let coveredRange = originalRanges[coveredSegmentID] {
                resolved[coveredSegmentID] = coveredRange
            }
        }
        return resolved
    }

    private static func orderedRealSubtitleRows(from subtitles: [SubtitleSegment]) -> [SubtitleSegment] {
        SubtitleTimelineRows.renumber(subtitles)
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
    }

    private static func maxEndFrame(in ranges: [UUID: SubtitleBoundaryFrameRange]) -> Int {
        var maxEndFrame = 1
        for range in ranges.values {
            if range.endFrame > maxEndFrame {
                maxEndFrame = range.endFrame
            }
        }
        return maxEndFrame
    }
}
