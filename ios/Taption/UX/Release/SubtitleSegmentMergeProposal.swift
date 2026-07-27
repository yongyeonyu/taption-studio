import Foundation

enum SubtitleMergeStyle: String, Sendable {
    case singleLine
    case multiLine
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
        dragContext: SubtitleBoundaryDragContext? = nil,
        realRowsContext: SubtitleBoundaryDragContext? = nil,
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
            dragContext: dragContext,
            realRowsContext: realRowsContext,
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
        dragContext: SubtitleBoundaryDragContext? = nil,
        realRowsContext: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> SubtitleSegmentMergeProposal? {
        switch behavior {
        case .singleEdgeMove:
            return nil
        case .singleEdge:
            let allSourceRows = dragContext?.rows ?? orderedSubtitleRows(from: subtitles)
            let resolvedRealRowsContext: SubtitleBoundaryDragContext?
            let sourceRows: [SubtitleSegment]
            if let realRowsContext {
                sourceRows = realRowsContext.rows
                resolvedRealRowsContext = realRowsContext
            } else if allSourceRows.contains(where: \.isGap) {
                sourceRows = allSourceRows.filter { !$0.isGap }
                resolvedRealRowsContext = nil
            } else {
                sourceRows = allSourceRows
                resolvedRealRowsContext = dragContext
            }
            // Boundary dragging only needs the resulting frame ranges to decide
            // which neighboring rows are covered. Avoid materializing and copying
            // every subtitle into `previewSubtitles` on every finger update; the
            // confirmed action applies the proposal to the full source once.
            let previewRanges = SubtitleBoundaryAdjustment.adjustedFrameRanges(
                from: sourceRows,
                segmentID: segmentID,
                edge: edge,
                targetFrame: targetFrame,
                fps: fps,
                totalFrames: totalFrames,
                behavior: behavior,
                context: resolvedRealRowsContext,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            let coveredSegmentIDs = sourceRows
                .map(\.id)
                .filter { $0 != segmentID && previewRanges[$0] == nil }
            guard !hasSilenceGapBetween(
                segmentID: segmentID,
                coveredSegmentIDs: coveredSegmentIDs,
                rows: allSourceRows
            ) else {
                return nil
            }
            guard !coveredSegmentIDs.isEmpty,
                  let keepRange = previewRanges[segmentID] else {
                return nil
            }
            let coveredIDSet = Set(coveredSegmentIDs)
            let selectedSegmentIDs = sourceRows
                .map(\.id)
                .filter { $0 == segmentID || coveredIDSet.contains($0) }
            let selectedIDSet = Set(selectedSegmentIDs)
            let selectedSegments = sourceRows.filter { selectedIDSet.contains($0.id) }
            return SubtitleSegmentMergeProposal(
                leftSegmentID: selectedSegmentIDs.first ?? segmentID,
                rightSegmentID: selectedSegmentIDs.last ?? segmentID,
                keepSegmentID: segmentID,
                coveredSegmentIDs: coveredSegmentIDs,
                selectedSegmentIDs: selectedSegmentIDs,
                draggedSegmentID: segmentID,
                isMergeOnly: selectedSegments.contains(where: \.isBlankManualAddRow),
                target: edge == .start ? .previous : .next,
                proposedStartFrame: keepRange.startFrame,
                proposedEndFrame: keepRange.endFrame,
                previewSubtitles: []
            )
        case .pairedBoundary:
            return nil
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
        fps: Double,
        originalFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        guard let proposal else { return previewFrameRanges }
        var resolved = previewFrameRanges
        let originalRanges = originalFrameRanges
            ?? SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: fps)
        for coveredSegmentID in proposal.coveredSegmentIDs {
            if let coveredRange = originalRanges[coveredSegmentID] {
                resolved[coveredSegmentID] = coveredRange
            }
        }
        return resolved
    }

    private static func orderedSubtitleRows(from subtitles: [SubtitleSegment]) -> [SubtitleSegment] {
        SubtitleTimelineRows.renumber(subtitles)
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
    }

    private static func hasSilenceGapBetween(
        segmentID: UUID,
        coveredSegmentIDs: [UUID],
        rows: [SubtitleSegment]
    ) -> Bool {
        guard !coveredSegmentIDs.isEmpty,
              let draggedIndex = rows.firstIndex(where: { $0.id == segmentID }) else {
            return false
        }
        let coveredIDSet = Set(coveredSegmentIDs)
        var firstCoveredIndex = Int.max
        var lastCoveredIndex = Int.min
        for index in rows.indices where coveredIDSet.contains(rows[index].id) {
            if index < firstCoveredIndex {
                firstCoveredIndex = index
            }
            if index > lastCoveredIndex {
                lastCoveredIndex = index
            }
        }
        guard firstCoveredIndex != Int.max else { return false }
        let lower = min(draggedIndex, firstCoveredIndex)
        let upper = max(draggedIndex, lastCoveredIndex)
        guard lower + 1 < upper else { return false }
        return rows[(lower + 1)..<upper].contains(where: \.isGap)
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
