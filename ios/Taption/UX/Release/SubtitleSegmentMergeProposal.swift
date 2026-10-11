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
        case overwriteSweep
        case silenceNeighbor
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
    let sourceRevision: UInt64?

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
        sourceRevision: UInt64? = nil,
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
        self.sourceRevision = sourceRevision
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

    var allowsMerge: Bool {
        presentation != .overwriteSweep
    }

    var allowsDelete: Bool {
        !isMergeOnly && presentation != .overwriteSweep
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
            lhs.previewSubtitles == rhs.previewSubtitles &&
            lhs.sourceRevision == rhs.sourceRevision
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
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        targetFrameIsAlreadySnapped: Bool = false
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
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            targetFrameIsAlreadySnapped: targetFrameIsAlreadySnapped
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
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        targetFrameIsAlreadySnapped: Bool = false
    ) -> SubtitleSegmentMergeProposal? {
        switch behavior {
        case .singleEdgeMove, .diamondMove:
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
            // The drag policy already exposes a sparse overlay. Consuming its
            // deleted IDs directly avoids copying the complete frame map and
            // rescanning every subtitle on each input sample.
            let adjustment = SubtitleBoundaryAdjustment.resolvedFrameAdjustment(
                from: sourceRows,
                segmentID: segmentID,
                edge: edge,
                targetFrame: targetFrame,
                fps: fps,
                totalFrames: totalFrames,
                behavior: behavior,
                context: resolvedRealRowsContext,
                enableMagnetSnapping: enableMagnetSnapping && !targetFrameIsAlreadySnapped,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
            let coveredSegmentIDs: [UUID]
            let selectedSegmentIDs: [UUID]
            let selectedSegments: [SubtitleSegment]
            if let context = resolvedRealRowsContext,
               let keepIndex = context.rowIndexByID[segmentID],
               context.rows.indices.contains(keepIndex) {
                var coveredRows: [SubtitleSegment] = []
                switch edge {
                case .start:
                    var index = keepIndex - 1
                    while index >= 0,
                          adjustment.deletedIDs.contains(context.rows[index].id) {
                        coveredRows.append(context.rows[index])
                        index -= 1
                    }
                    coveredRows.reverse()
                    selectedSegments = coveredRows + [context.rows[keepIndex]]
                case .end:
                    var index = keepIndex + 1
                    while context.rows.indices.contains(index),
                          adjustment.deletedIDs.contains(context.rows[index].id) {
                        coveredRows.append(context.rows[index])
                        index += 1
                    }
                    selectedSegments = [context.rows[keepIndex]] + coveredRows
                }
                coveredSegmentIDs = coveredRows.map(\.id)
                selectedSegmentIDs = selectedSegments.map(\.id)
            } else {
                coveredSegmentIDs = sourceRows.compactMap { row in
                    adjustment.deletedIDs.contains(row.id) ? row.id : nil
                }
                let coveredIDSet = Set(coveredSegmentIDs)
                selectedSegments = sourceRows.filter {
                    $0.id == segmentID || coveredIDSet.contains($0.id)
                }
                selectedSegmentIDs = selectedSegments.map(\.id)
            }
            // STRICT OVERWRITE CONTRACT: a silence row may suppress the
            // boundary-only gap-close snap, but it must never suppress a
            // proposal after a real subtitle is fully covered. The gesture
            // manager resolves the one-gap attachment before calling here.
            // Returning nil at this point lets `adjustedRows` silently remove
            // the covered real segment with no Merge/Overwrite/Delete popup.
            guard !coveredSegmentIDs.isEmpty,
                  let keepRange = adjustment.changedRanges[segmentID]
                    ?? resolvedRealRowsContext?.ranges[segmentID] else {
                return nil
            }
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

    static func keyboardSourceSegmentID(
        from subtitles: [SubtitleSegment],
        editingSegmentID: UUID?,
        selectedSegmentID: UUID?,
        activeSegmentID: UUID?,
        currentFrame: Int,
        fps: Double
    ) -> UUID? {
        func row(_ id: UUID?) -> SubtitleSegment? {
            guard let id else { return nil }
            return subtitles.first { $0.id == id }
        }
        // A stale editing session must not redirect its command to another row.
        if let editingSegmentID { return row(editingSegmentID)?.id }
        let selected = row(selectedSegmentID)
        let current = subtitles.first { segment in
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            return currentFrame >= range.lowerBound && currentFrame < range.upperBound
        }
        // Frame stepping can retain a previous subtitle or silence selection.
        // On silence, use the playhead row instead of that retained selection.
        if let current, current.isGap { return current.id }
        return selected?.id ?? row(activeSegmentID)?.id ?? current?.id
    }

    /// Keyboard silence merges use adjacent timeline rows, including another
    /// silence. Body long-press keeps its existing real-subtitle semantics.
    static func resolveForKeyboardMerge(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        target: Target,
        fps: Double,
        totalFrames: Int
    ) -> SubtitleSegmentMergeProposal? {
        let rows = orderedSubtitleRows(from: subtitles)
        guard let index = rows.firstIndex(where: { $0.id == segmentID }) else { return nil }
        let current = rows[index]
        guard current.isGap else {
            return resolveForSegmentLongPress(
                from: subtitles,
                segmentID: segmentID,
                target: target,
                fps: fps,
                totalFrames: totalFrames
            )
        }
        let neighborIndex = target == .previous ? index - 1 : index + 1
        guard rows.indices.contains(neighborIndex) else { return nil }
        let neighbor = rows[neighborIndex]
        let currentRange = FrameClockSync.segmentFrameRange(for: current, fps: fps)
        let neighborRange = FrameClockSync.segmentFrameRange(for: neighbor, fps: fps)
        // Absorb only a touching row; never bridge across an omitted interval
        // or swallow overlapping captions from an invalid projection.
        guard target == .previous
            ? neighborRange.upperBound == currentRange.lowerBound
            : currentRange.upperBound == neighborRange.lowerBound else { return nil }
        let startFrame = min(currentRange.lowerBound, neighborRange.lowerBound)
        let endFrame = max(currentRange.upperBound, neighborRange.upperBound)
        guard startFrame >= 0, endFrame > startFrame,
              totalFrames <= 0 || endFrame <= totalFrames else { return nil }
        let selected = target == .previous ? [neighbor, current] : [current, neighbor]
        let keep = neighbor.isGap ? current : neighbor
        return SubtitleSegmentMergeProposal(
            leftSegmentID: selected[0].id,
            rightSegmentID: selected[1].id,
            keepSegmentID: keep.id,
            coveredSegmentIDs: selected.map(\.id).filter { $0 != keep.id },
            draggedSegmentID: current.id,
            isMergeOnly: true,
            target: target,
            proposedStartFrame: startFrame,
            proposedEndFrame: endFrame,
            presentation: .silenceNeighbor
        )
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

    static func previewDeltaRestoringCoveredSegment(
        proposal: SubtitleSegmentMergeProposal?,
        previewDelta: [UUID: SubtitleBoundaryFrameRange]
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        guard let proposal else { return previewDelta }
        var resolved = previewDelta
        for coveredSegmentID in proposal.coveredSegmentIDs {
            resolved.removeValue(forKey: coveredSegmentID)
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
