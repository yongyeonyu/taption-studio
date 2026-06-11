import Foundation

extension SubtitleBoundaryAdjustment {
    static func resolvedSelectionFrameMove(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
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
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let endSnappedStart = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: initialClampedStart + selectionDurationFrames,
            candidates: snapCandidates,
            fps: normalizedFPS,
            minimumFrame: selectionDurationFrames,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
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
            guard !selectedIDs.contains(segment.id),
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
