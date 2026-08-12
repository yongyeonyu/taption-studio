import Foundation

struct SubtitleSelectionMovePreviewContext {
    let source: SubtitleBoundaryDragContext
    let selectedIDs: Set<UUID>
    let selectionStartFrame: Int
    let selectionEndFrame: Int
    let selectionDurationFrames: Int
    let selectionOrder: Int
    let resolvedTotalFrames: Int
    let snapCandidates: [SubtitleBoundarySnapCandidate]
    let selectionRelativeRanges: [UUID: SubtitleBoundaryFrameRange]
    let unselectedUnits: [SelectionMoveUnit]
    let unselectedDurationPrefix: [Int]
    let unselectedMaximumEndPrefix: [Int]
    let cursorBoundaryFrames: [Int]

    func matches(
        selection: SubtitleSegmentSelectionActionState,
        totalFrames: Int
    ) -> Bool {
        selectedIDs == Set(selection.selectedSegmentIDs)
            && selectionStartFrame == selection.startFrame
            && selectionEndFrame == selection.endFrame
            && resolvedTotalFrames >= totalFrames
    }

    /// Gesture-begin snap candidates are sorted once. Live selection-move
    /// feedback therefore resolves an attached subtitle seam in O(log n)
    /// without rescanning every subtitle or materializing a full frame map.
    func attachedSubtitleCandidateKind(at frame: Int) -> String? {
        var lower = 0
        var upper = snapCandidates.count
        let minimumFrame = frame - 1
        while lower < upper {
            let middle = (lower + upper) / 2
            if snapCandidates[middle].frame < minimumFrame {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        var index = lower
        while index < snapCandidates.count,
              snapCandidates[index].frame <= frame + 1 {
            let kind = snapCandidates[index].kind
            if kind == "subtitle" || kind == "gap" {
                return kind
            }
            index += 1
        }
        return nil
    }
}

extension SubtitleBoundaryAdjustment {
    static func selectionMovePreviewContext(
        from context: SubtitleBoundaryDragContext,
        selection: SubtitleSegmentSelectionActionState,
        totalFrames: Int
    ) -> SubtitleSelectionMovePreviewContext? {
        let selectedIDs = Set(selection.selectedSegmentIDs)
        var selectedRanges: [(UUID, SubtitleBoundaryFrameRange)] = []
        selectedRanges.reserveCapacity(selectedIDs.count)
        var selectionOrder = Int.max
        for segmentID in selection.selectedSegmentIDs {
            guard let rowIndex = context.rowIndexByID[segmentID],
                  let range = context.ranges[segmentID] else {
                return nil
            }
            selectionOrder = min(selectionOrder, rowIndex)
            selectedRanges.append((segmentID, range))
        }
        guard !selectedRanges.isEmpty, selectionOrder != Int.max else {
            return nil
        }

        let selectionSpan = selectionFrameSpan(
            for: selectedRanges,
            default: (selection.startFrame, selection.endFrame)
        )
        let selectionStartFrame = selectionSpan.min
        let selectionEndFrame = selectionSpan.max
        let selectionDurationFrames = max(1, selectionEndFrame - selectionStartFrame)
        let resolvedTotalFrames = max(totalFrames, context.maxEndFrame, selectionEndFrame)
        let snapCandidates = selectionSnapCandidates(
            from: context.rows,
            ranges: context.ranges,
            totalFrames: resolvedTotalFrames,
            excluding: selectedIDs
        )

        var selectionRelativeRanges: [UUID: SubtitleBoundaryFrameRange] = [:]
        selectionRelativeRanges.reserveCapacity(selectedRanges.count)
        for (segmentID, range) in selectedRanges {
            selectionRelativeRanges[segmentID] = SubtitleBoundaryFrameRange(
                startFrame: range.startFrame - selectionStartFrame,
                endFrame: range.endFrame - selectionStartFrame
            )
        }

        var unselectedUnits: [SelectionMoveUnit] = []
        unselectedUnits.reserveCapacity(max(0, context.rows.count - selectedIDs.count))
        var cursorBoundaryFrames: Set<Int> = [0, resolvedTotalFrames]
        cursorBoundaryFrames.reserveCapacity((context.rows.count * 2) + 2)
        for (offset, segment) in context.rows.enumerated() where !selectedIDs.contains(segment.id) {
            guard let range = context.ranges[segment.id] else { continue }
            cursorBoundaryFrames.insert(
                FrameClockSync.clampedFrame(range.startFrame, totalFrames: resolvedTotalFrames)
            )
            cursorBoundaryFrames.insert(
                FrameClockSync.clampedFrame(range.endFrame, totalFrames: resolvedTotalFrames)
            )
            // Gap rows are derived presentation intervals, not persisted edit
            // units. Keep their boundaries available for cursor/magnet feedback,
            // but do not pack them into collision propagation. Counting both
            // subtitle rows and derived gaps fills the entire project duration
            // and turns a one-frame selection move into a full-track rewrite.
            guard !segment.isGap else { continue }
            unselectedUnits.append(
                SelectionMoveUnit(
                    kind: .subtitle(segment.id),
                    originalOrder: offset,
                    proposedStartFrame: range.startFrame,
                    originalEndFrame: range.endFrame,
                    durationFrames: max(1, range.endFrame - range.startFrame)
                )
            )
        }
        unselectedUnits.sort { lhs, rhs in
            if lhs.proposedStartFrame == rhs.proposedStartFrame {
                return lhs.originalOrder < rhs.originalOrder
            }
            return lhs.proposedStartFrame < rhs.proposedStartFrame
        }

        return SubtitleSelectionMovePreviewContext(
            source: context,
            selectedIDs: selectedIDs,
            selectionStartFrame: selectionStartFrame,
            selectionEndFrame: selectionEndFrame,
            selectionDurationFrames: selectionDurationFrames,
            selectionOrder: selectionOrder,
            resolvedTotalFrames: resolvedTotalFrames,
            snapCandidates: snapCandidates,
            selectionRelativeRanges: selectionRelativeRanges,
            unselectedUnits: unselectedUnits,
            unselectedDurationPrefix: selectionMoveDurationsPrefixSum(units: unselectedUnits),
            unselectedMaximumEndPrefix: selectionMoveMaximumEndPrefix(units: unselectedUnits),
            cursorBoundaryFrames: cursorBoundaryFrames.sorted()
        )
    }

    static func resolvedSelectionFrameMove(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        previewContext: SubtitleSelectionMovePreviewContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> ResolvedFrameAdjustment {
        if let previewContext,
           previewContext.matches(selection: selection, totalFrames: totalFrames) {
            if targetStartFrame == previewContext.selectionStartFrame {
                return ResolvedFrameAdjustment(
                    rows: previewContext.source.rows,
                    ranges: previewContext.source.ranges,
                    didAdjust: false
                )
            }
            return resolvedPreparedSelectionFrameMove(
                targetStartFrame: targetStartFrame,
                previewContext: previewContext,
                enableMagnetSnapping: enableMagnetSnapping,
                magnetSnappingStrengthStep: magnetSnappingStrengthStep
            )
        }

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
        if targetStartFrame == selectionStartFrame {
            return ResolvedFrameAdjustment(
                rows: rows,
                ranges: ranges,
                didAdjust: false
            )
        }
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
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            candidatesAreSorted: true
        )
        let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: initialClampedStart + selectionDurationFrames,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: selectionDurationFrames,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            candidatesAreSorted: true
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

    private static func resolvedPreparedSelectionFrameMove(
        targetStartFrame: Int,
        previewContext: SubtitleSelectionMovePreviewContext,
        enableMagnetSnapping: Bool,
        magnetSnappingStrengthStep: Int
    ) -> ResolvedFrameAdjustment {
        let normalizedFPS = previewContext.source.normalizedFPS
        let resolvedTotalFrames = previewContext.resolvedTotalFrames
        let selectionDurationFrames = previewContext.selectionDurationFrames
        let initialClampedStart = max(
            0,
            min(max(0, resolvedTotalFrames - selectionDurationFrames), targetStartFrame)
        )
        let excludedOriginalFrames = Set([
            previewContext.selectionStartFrame,
            previewContext.selectionEndFrame
        ])
        let startSnapped = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: initialClampedStart,
            candidates: previewContext.snapCandidates,
            fps: normalizedFPS,
            minimumFrame: 0,
            maximumFrame: max(0, resolvedTotalFrames - selectionDurationFrames),
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            candidatesAreSorted: true
        )
        let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: initialClampedStart + selectionDurationFrames,
            candidates: previewContext.snapCandidates,
            fps: normalizedFPS,
            minimumFrame: selectionDurationFrames,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            candidatesAreSorted: true
        ) - selectionDurationFrames
        var moveCandidates: [Int] = []
        moveCandidates.reserveCapacity(2)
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

        let units = previewContext.unselectedUnits
        let durationPrefix = previewContext.unselectedDurationPrefix
        var insertionIndex = 0
        var iteration = 0
        while iteration < 4 {
            insertionIndex = selectionBlockInsertionIndex(
                in: units,
                movedBlockStart: movedBlockStart,
                selectionOrder: previewContext.selectionOrder
            )
            let leadingDuration = durationPrefix[insertionIndex]
            let trailingDuration = (durationPrefix.last ?? 0) - durationPrefix[insertionIndex]
            let minimumStart = leadingDuration
            let maximumStart = max(
                minimumStart,
                resolvedTotalFrames - selectionDurationFrames - trailingDuration
            )
            let clampedStart = max(minimumStart, min(maximumStart, movedBlockStart))
            if clampedStart == movedBlockStart {
                break
            }
            movedBlockStart = clampedStart
            iteration += 1
        }
        // Match the legacy bounded convergence exactly: if four clamp passes
        // are exhausted, the final placement uses the unit ordering from the
        // fourth pass rather than starting an unbounded fifth reordering pass.
        let leadingDuration = durationPrefix[insertionIndex]
        let trailingDuration = (durationPrefix.last ?? 0) - durationPrefix[insertionIndex]
        let minimumStart = leadingDuration
        let maximumStart = max(
            minimumStart,
            resolvedTotalFrames - selectionDurationFrames - trailingDuration
        )
        movedBlockStart = max(minimumStart, min(maximumStart, movedBlockStart))

        let originalRanges = previewContext.source.ranges
        var delta = SubtitleBoundaryFrameRangeDelta(baseRanges: originalRanges)
        for (segmentID, relativeRange) in previewContext.selectionRelativeRanges {
            delta[segmentID] = SubtitleBoundaryFrameRange(
                startFrame: movedBlockStart + relativeRange.startFrame,
                endFrame: movedBlockStart + relativeRange.endFrame
            )
        }

        var leftBoundary = movedBlockStart
        if insertionIndex > 0 {
            for unitIndex in stride(from: insertionIndex - 1, through: 0, by: -1) {
                let unit = units[unitIndex]
                guard case .subtitle(let segmentID) = unit.kind else { continue }
                let endFrame = min(unit.originalEndFrame, leftBoundary)
                let startFrame = endFrame - unit.durationFrames
                let adjustedRange = SubtitleBoundaryFrameRange(
                    startFrame: startFrame,
                    endFrame: endFrame
                )
                delta[segmentID] = adjustedRange
                leftBoundary = startFrame
                let precedingMaximumEnd = unitIndex > 0
                    ? previewContext.unselectedMaximumEndPrefix[unitIndex - 1]
                    : Int.min
                if originalRanges[segmentID] == adjustedRange,
                   precedingMaximumEnd <= adjustedRange.startFrame {
                    break
                }
            }
        }

        var rightBoundary = movedBlockStart + selectionDurationFrames
        if insertionIndex < units.count {
            for unitIndex in insertionIndex..<units.count {
                let unit = units[unitIndex]
                guard case .subtitle(let segmentID) = unit.kind else { continue }
                let startFrame = max(unit.proposedStartFrame, rightBoundary)
                let endFrame = startFrame + unit.durationFrames
                let adjustedRange = SubtitleBoundaryFrameRange(
                    startFrame: startFrame,
                    endFrame: endFrame
                )
                delta[segmentID] = adjustedRange
                rightBoundary = endFrame
                let nextStartFrame = unitIndex + 1 < units.count
                    ? units[unitIndex + 1].proposedStartFrame
                    : Int.max
                if originalRanges[segmentID] == adjustedRange,
                   nextStartFrame >= adjustedRange.endFrame {
                    break
                }
            }
        }

        return ResolvedFrameAdjustment(
            rows: previewContext.source.rows,
            baseRanges: originalRanges,
            changedRanges: delta.changedRanges,
            didAdjust: delta.didAdjust
        )
    }

    private static func selectionBlockInsertionIndex(
        in units: [SelectionMoveUnit],
        movedBlockStart: Int,
        selectionOrder: Int
    ) -> Int {
        var lower = 0
        var upper = units.count
        while lower < upper {
            let middle = (lower + upper) / 2
            let unit = units[middle]
            let unitPrecedesSelection =
                unit.proposedStartFrame < movedBlockStart
                || (unit.proposedStartFrame == movedBlockStart
                    && unit.originalOrder < selectionOrder)
            if unitPrecedesSelection {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    static func orderedSelectionMoveUnits(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        selectedIDs: Set<UUID>,
        selectionOrder: Int,
        selectionStartFrame: Int,
        selectionEndFrame: Int,
        movedBlockStart: Int
    ) -> (units: [SelectionMoveUnit], selectionBlockIndex: Int?) {
        var units = rows.enumerated().compactMap { offset, segment -> SelectionMoveUnit? in
            guard !segment.isGap,
                  !selectedIDs.contains(segment.id),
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

    static func selectionMoveDurationsPrefixSum(
        units: [SelectionMoveUnit]
    ) -> [Int] {
        var prefix: [Int] = Array(repeating: 0, count: units.count + 1)
        for index in units.indices {
            prefix[index + 1] = prefix[index] + units[index].durationFrames
        }
        return prefix
    }

    static func selectionMoveMaximumEndPrefix(
        units: [SelectionMoveUnit]
    ) -> [Int] {
        var prefix: [Int] = []
        prefix.reserveCapacity(units.count)
        var maximumEndFrame = Int.min
        for unit in units {
            maximumEndFrame = max(maximumEndFrame, unit.originalEndFrame)
            prefix.append(maximumEndFrame)
        }
        return prefix
    }

    static func leadingDuration(
        before index: Int,
        from prefixSum: [Int]
    ) -> Int {
        guard index > 0 else {
            return 0
        }
        return prefixSum[index]
    }

    static func trailingDuration(
        after index: Int,
        from prefixSum: [Int]
    ) -> Int {
        let totalDuration = prefixSum.last ?? 0
        guard index + 1 < prefixSum.count else {
            return 0
        }
        return totalDuration - prefixSum[index + 1]
    }
}

struct SelectionMoveUnit {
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
