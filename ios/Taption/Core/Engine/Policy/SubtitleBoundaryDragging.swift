import Foundation

struct SubtitleBoundaryDragSession: Equatable, Sendable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let behavior: SubtitleBoundaryDragBehavior
    let originalSubtitles: [SubtitleSegment]
    /// Canonical document at gesture begin. `originalSubtitles` may also
    /// contain timeline-materialized silence rows so a silence handle can use
    /// the same frame-native policy as a real subtitle without widening the
    /// undo baseline.
    let canonicalSubtitles: [SubtitleSegment]
    let dragContext: SubtitleBoundaryDragContext

    init(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        originalSubtitles: [SubtitleSegment],
        canonicalSubtitles: [SubtitleSegment]? = nil,
        dragContext: SubtitleBoundaryDragContext
    ) {
        self.segmentID = segmentID
        self.edge = edge
        self.behavior = behavior
        self.originalSubtitles = originalSubtitles
        self.canonicalSubtitles = canonicalSubtitles ?? originalSubtitles
        self.dragContext = dragContext
    }
}

struct SubtitleSegmentMoveSession: Equatable, Sendable {
    let segmentID: UUID
    let originalSubtitles: [SubtitleSegment]
    let canonicalSubtitles: [SubtitleSegment]
    let moveContext: SubtitleBoundaryDragContext

    init(
        segmentID: UUID,
        originalSubtitles: [SubtitleSegment],
        canonicalSubtitles: [SubtitleSegment]? = nil,
        moveContext: SubtitleBoundaryDragContext
    ) {
        self.segmentID = segmentID
        self.originalSubtitles = originalSubtitles
        self.canonicalSubtitles = canonicalSubtitles ?? originalSubtitles
        self.moveContext = moveContext
    }
}

struct SubtitleSelectionMoveSession: Equatable, Sendable {
    let selection: SubtitleSegmentSelectionActionState
    let originalSubtitles: [SubtitleSegment]
    let moveContext: SubtitleBoundaryDragContext
}

enum TimelineDragSession: Equatable, Sendable {
    case boundary(SubtitleBoundaryDragSession)
    case segmentMove(SubtitleSegmentMoveSession)
    case selectionMove(SubtitleSelectionMoveSession)

    var boundary: SubtitleBoundaryDragSession? {
        guard case .boundary(let session) = self else { return nil }
        return session
    }

    var segmentMove: SubtitleSegmentMoveSession? {
        guard case .segmentMove(let session) = self else { return nil }
        return session
    }

    var selectionMove: SubtitleSelectionMoveSession? {
        guard case .selectionMove(let session) = self else { return nil }
        return session
    }
}

nonisolated struct SubtitleBoundaryDragContext: Equatable, Sendable {
    struct BoundaryLookupCandidate: Equatable, Sendable {
        let rowIndex: Int
        let frame: Int
        let edge: SubtitleBoundaryEdge
        let isAttached: Bool
    }

    let rows: [SubtitleSegment]
    let ranges: [UUID: SubtitleBoundaryFrameRange]
    let rowIndexByID: [UUID: Int]
    let realRowIndices: [Int]
    let realRowStartFrames: [Int]
    let realRowPrefixMaxEndFrames: [Int]
    let orderedBoundaryCandidates: [BoundaryLookupCandidate]
    let orderedAttachedBoundaryCandidates: [BoundaryLookupCandidate]
    let maxEndFrame: Int
    let normalizedFPS: Double
    let totalFrames: Int

    init(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        normalizedFPS: Double,
        totalFrames: Int
    ) {
        self.rows = rows
        self.ranges = ranges
        var rowIndexByID: [UUID: Int] = [:]
        rowIndexByID.reserveCapacity(rows.count)
        for (index, row) in rows.enumerated() {
            rowIndexByID[row.id] = index
        }
        self.rowIndexByID = rowIndexByID
        var realRowIndices: [Int] = []
        var realRowStartFrames: [Int] = []
        var realRowPrefixMaxEndFrames: [Int] = []
        var boundaryCandidates: [BoundaryLookupCandidate] = []
        realRowIndices.reserveCapacity(rows.count)
        realRowStartFrames.reserveCapacity(rows.count)
        realRowPrefixMaxEndFrames.reserveCapacity(rows.count)
        boundaryCandidates.reserveCapacity(rows.count * 2)
        var prefixMaxEndFrame = 0
        for (index, row) in rows.enumerated() where !row.isGap {
            guard let range = ranges[row.id] else { continue }
            realRowIndices.append(index)
            realRowStartFrames.append(range.startFrame)
            prefixMaxEndFrame = max(prefixMaxEndFrame, range.endFrame)
            realRowPrefixMaxEndFrames.append(prefixMaxEndFrame)

            let startAttached: Bool
            if index > 0,
               !rows[index - 1].isGap,
               let previousRange = ranges[rows[index - 1].id] {
                startAttached =
                    abs(previousRange.endFrame - range.startFrame) <= 1
            } else {
                startAttached = false
            }
            let endAttached: Bool
            if index + 1 < rows.count,
               !rows[index + 1].isGap,
               let nextRange = ranges[rows[index + 1].id] {
                endAttached =
                    abs(nextRange.startFrame - range.endFrame) <= 1
            } else {
                endAttached = false
            }
            boundaryCandidates.append(
                BoundaryLookupCandidate(
                    rowIndex: index,
                    frame: range.startFrame,
                    edge: .start,
                    isAttached: startAttached
                )
            )
            boundaryCandidates.append(
                BoundaryLookupCandidate(
                    rowIndex: index,
                    frame: range.endFrame,
                    edge: .end,
                    isAttached: endAttached
                )
            )
        }
        boundaryCandidates.sort {
            if $0.frame != $1.frame {
                return $0.frame < $1.frame
            }
            if $0.rowIndex != $1.rowIndex {
                return $0.rowIndex < $1.rowIndex
            }
            return $0.edge == .start && $1.edge == .end
        }
        self.realRowIndices = realRowIndices
        self.realRowStartFrames = realRowStartFrames
        self.realRowPrefixMaxEndFrames = realRowPrefixMaxEndFrames
        orderedBoundaryCandidates = boundaryCandidates
        orderedAttachedBoundaryCandidates = boundaryCandidates.filter(\.isAttached)
        // Invariant for the lifetime of a drag (ranges are a fixed snapshot),
        // so precompute once here instead of rescanning ranges every tick.
        self.maxEndFrame = SubtitleBoundaryAdjustment.maxEndFrame(ranges)
        self.normalizedFPS = normalizedFPS
        self.totalFrames = totalFrames
    }
}

nonisolated struct SubtitleBoundaryFrameRange: Equatable, Sendable {
    let startFrame: Int
    let endFrame: Int

    nonisolated init(startFrame: Int, endFrame: Int, allowsZeroDuration: Bool = false) {
        self.startFrame = max(0, startFrame)
        let minimumEndFrame = allowsZeroDuration ? self.startFrame : self.startFrame + 1
        self.endFrame = max(minimumEndFrame, endFrame)
    }
}

nonisolated struct SubtitleBoundaryHandleKey: Hashable, Sendable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
}

enum AttachedBoundaryPlayheadSnapPolicy {
    static func shouldUsePlayheadSnap(
        feedback: SubtitleBoundarySnapFeedback?,
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        boundaryFrame: Int,
        subtitles: [SubtitleSegment],
        fps: Double,
        frameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil
    ) -> Bool {
        guard let feedback,
              feedback.candidateKind == "playhead" else {
            return false
        }

        if feedback.segmentID == segmentID && feedback.edge == edge {
            return true
        }

        guard feedback.snapFrame == boundaryFrame else {
            return false
        }

        return SubtitleBoundaryAdjustment.isAttachedBoundary(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            fps: fps,
            frameRanges: frameRanges
        )
    }
}

enum SubtitleBoundaryAdjustment {
    static func dragContext(
        from subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> SubtitleBoundaryDragContext {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = SubtitleTimelineRows.renumber(subtitles)
        let ranges = frameRangesByID(from: rows, fps: normalizedFPS)
        return SubtitleBoundaryDragContext(
            rows: rows,
            ranges: ranges,
            normalizedFPS: normalizedFPS,
            totalFrames: max(1, totalFrames)
        )
    }

    /// Lightweight read/resolve context for one-shot commands such as the
    /// transport `I` alignment action. Persistent indices are not rewritten:
    /// already-ordered documents reuse their array storage and unsorted input
    /// is sorted once only when required.
    nonisolated static func lookupContext(
        from subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> SubtitleBoundaryDragContext {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = SubtitleTimelineRows.ordered(subtitles)
        let ranges = frameRangesByID(from: rows, fps: normalizedFPS)
        return SubtitleBoundaryDragContext(
            rows: rows,
            ranges: ranges,
            normalizedFPS: normalizedFPS,
            totalFrames: max(1, totalFrames)
        )
    }

    static func isAttachedBoundary(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        fps: Double,
        frameRanges overrideFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil,
        context: SubtitleBoundaryDragContext? = nil
    ) -> Bool {
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? SubtitleTimelineRows.renumber(subtitles)
        let ranges = overrideFrameRanges ?? context?.ranges
            ?? frameRangesByID(from: rows, fps: normalizedFPS)
        guard let index = context?.rowIndexByID[segmentID]
            ?? rows.firstIndex(where: { $0.id == segmentID }) else {
            return false
        }
        return isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: edge)
    }

    static func attachedBoundaryHandleKeys(
        from subtitles: [SubtitleSegment],
        fps: Double,
        frameRanges overrideFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil
    ) -> Set<SubtitleBoundaryHandleKey> {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = SubtitleTimelineRows.renumber(subtitles)
        var ranges = frameRangesByID(from: rows, fps: normalizedFPS)
        if let overrideFrameRanges {
            ranges.merge(overrideFrameRanges) { _, preview in preview }
        }
        var keys: Set<SubtitleBoundaryHandleKey> = []
        for index in rows.indices {
            let segmentID = rows[index].id
            if isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .start) {
                keys.insert(SubtitleBoundaryHandleKey(segmentID: segmentID, edge: .start))
            }
            if isBoundaryAttached(rows: rows, ranges: ranges, index: index, edge: .end) {
                keys.insert(SubtitleBoundaryHandleKey(segmentID: segmentID, edge: .end))
            }
        }
        return keys
    }

    static func canEnterWholeSegmentMove(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        fps: Double,
        frameRanges _: [UUID: SubtitleBoundaryFrameRange]? = nil
    ) -> Bool {
        _ = fps
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return false
        }
        return canEnterWholeSegmentMove(segment: segment)
    }

    /// O(1) render-path form. Every displayed timeline row is a first-class
    /// fixed-duration move target, including persisted or generated silence.
    static func canEnterWholeSegmentMove(segment: SubtitleSegment) -> Bool {
        segment.end > segment.start
    }

    nonisolated static func frameRanges(
        from subtitles: [SubtitleSegment],
        fps: Double
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        frameRangesByID(from: SubtitleTimelineRows.renumber(subtitles), fps: FrameClockSync.normalizeFPS(fps))
    }

    static func adjustedFrameRanges(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedFrameAdjustment(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: fps,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            behavior: behavior,
            context: context,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        ).ranges
    }

    /// Sparse live-preview form. Unlike `adjustedFrameRanges`, this never
    /// materializes the immutable drag-begin map.
    static func adjustedFrameRangeDelta(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedFrameAdjustment(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: fps,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            behavior: behavior,
            context: context,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            materializeReorderedRows: false
        ).changedRanges
    }

    static func adjustedRows(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        targetFrame: Int,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        behavior: SubtitleBoundaryDragBehavior = .pairedBoundary,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        allowAttachedGapPairing: Bool = false,
        renumberResult: Bool = true
    ) -> [SubtitleSegment] {
        let adjustment = resolvedFrameAdjustment(
            from: subtitles,
            segmentID: segmentID,
            edge: edge,
            targetFrame: targetFrame,
            fps: fps,
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            behavior: behavior,
            context: context,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            allowAttachedGapPairing: allowAttachedGapPairing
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
            guard SubtitleTimelineRows.storedSilenceRowSurvives(
                segment,
                startFrame: range.startFrame,
                endFrame: range.endFrame,
                fps: normalizedFPS
            ) else {
                return nil
            }
            return segment.updatingTiming(startFrame: range.startFrame, endFrame: range.endFrame, fps: normalizedFPS)
        }
        // SEGEDT1130: a release that squeezes subtitles may leave a stored
        // silence row under one of them; the silence row gives way.
        let ordered = SubtitleTimelineRows.ordered(rows)
        let fitted = SubtitleTimelineRows.fittingStoredSilenceRows(
            in: ordered,
            fps: normalizedFPS
        ) ?? ordered
        return renumberResult
            ? SubtitleTimelineRows.renumber(fitted)
            : fitted
    }

    static func movedFrameRanges(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedFrameMove(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        ).ranges
    }

    /// Sparse whole-segment live-preview form. Reordered rows are not
    /// materialized; only the moving row and the actually crossed span are
    /// returned.
    static func movedFrameRangeDelta(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedFrameMove(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            materializeReorderedRows: false
        ).changedRanges
    }

    static func movedRows(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [SubtitleSegment] {
        let adjustment = resolvedFrameMove(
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

    static func movedSelectionFrameRanges(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        previewContext: SubtitleSelectionMovePreviewContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        resolvedSelectionFrameMove(
            from: subtitles,
            selection: selection,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            previewContext: previewContext,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        ).ranges
    }

    /// Sparse multi-selection live-preview form. The immutable drag-begin
    /// snapshot is retained by the session, while this result contains only
    /// selected rows and the rows whose positions were actually displaced.
    static func movedSelectionFrameRangeDelta(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        previewContext: SubtitleSelectionMovePreviewContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        let adjustment = resolvedSelectionFrameMove(
            from: subtitles,
            selection: selection,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            context: context,
            previewContext: previewContext,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        if !adjustment.changedRanges.isEmpty || !adjustment.didAdjust {
            return adjustment.changedRanges
        }
        // Direct policy callers may omit the gesture-begin preview context.
        // Keep that compatibility path correct; the retained interaction path
        // always supplies the prepared context and never reaches this scan.
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let sourceRanges = context?.ranges
            ?? frameRangesByID(
                from: context?.rows ?? SubtitleTimelineRows.renumber(subtitles),
                fps: normalizedFPS
            )
        return SubtitleDragPreviewOverlay.changedFrameRanges(
            source: sourceRanges,
            preview: adjustment.ranges
        )
    }

    static func movedSelectionRows(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        context: SubtitleBoundaryDragContext? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [SubtitleSegment] {
        let adjustment = resolvedSelectionFrameMove(
            from: subtitles,
            selection: selection,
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
            guard let range = materializedRanges[segment.id] else {
                return segment
            }
            return segment.updatingTiming(startFrame: range.startFrame, endFrame: range.endFrame, fps: normalizedFPS)
        }
        // PROPTS1130: the move places subtitles only. A stored silence row
        // that was not selected stays where it was, so the block or a pushed
        // subtitle can land on it; it gives way like after any other edit
        // (SEGEDT1130).
        let ordered = rows.enumerated().sorted { lhs, rhs in
            lhs.element.start == rhs.element.start
                ? lhs.offset < rhs.offset
                : lhs.element.start < rhs.element.start
        }.map(\.element)
        // A selected silence row travels with the block and is as solid as a
        // subtitle here; only the silence rows left behind give way.
        let selectedIDs = Set(selection.selectedSegmentIDs)
        func yields(_ row: SubtitleSegment) -> Bool { row.isGap && !selectedIDs.contains(row.id) }
        guard SubtitleTimelineRows.fitsStoredSilenceRows, ordered.contains(where: yields) else {
            return SubtitleTimelineRows.renumber(rows)
        }
        let frames = ordered.map { FrameClockSync.segmentFrameRange(for: $0, fps: normalizedFPS) }
        var nextSolidStart = [Int](repeating: Int.max, count: ordered.count)
        var upcoming = Int.max
        for offset in ordered.indices.reversed() {
            nextSolidStart[offset] = upcoming
            if !yields(ordered[offset]) { upcoming = frames[offset].lowerBound }
        }
        var fitted: [SubtitleSegment] = []
        fitted.reserveCapacity(ordered.count)
        var previousEnd = Int.min
        var didChange = false
        for (offset, row) in ordered.enumerated() {
            let range = frames[offset]
            guard yields(row) else {
                previousEnd = max(previousEnd, range.upperBound)
                fitted.append(row)
                continue
            }
            let start = max(range.lowerBound, previousEnd)
            let end = min(range.upperBound, nextSolidStart[offset])
            if start == range.lowerBound, end == range.upperBound {
                previousEnd = max(previousEnd, end)
                fitted.append(row)
                continue
            }
            didChange = true
            guard SubtitleTimelineRows.storedSilenceRowSurvives(
                row, startFrame: start, endFrame: end, fps: normalizedFPS
            ) else { continue }
            previousEnd = max(previousEnd, end)
            fitted.append(row.updatingTiming(startFrame: start, endFrame: end, fps: normalizedFPS))
        }
        return SubtitleTimelineRows.renumber(didChange ? fitted : rows)
    }
}

struct ResolvedFrameAdjustment {
    let rows: [SubtitleSegment]
    private let baseRanges: [UUID: SubtitleBoundaryFrameRange]
    let changedRanges: [UUID: SubtitleBoundaryFrameRange]
    /// Rows whose canonical artwork must be replaced during a reorder even if
    /// one of their frame ranges happens to be numerically unchanged.
    let affectedSegmentIDs: Set<UUID>
    let deletedIDs: Set<UUID>
    let didAdjust: Bool

    /// Full frame maps are a release/model concern. Live gesture owners consume
    /// `changedRanges` so a 1,296-row timeline never becomes a per-sample copy.
    var ranges: [UUID: SubtitleBoundaryFrameRange] {
        guard didAdjust else { return baseRanges }
        var materialized = baseRanges
        for segmentID in deletedIDs {
            materialized.removeValue(forKey: segmentID)
        }
        for (segmentID, range) in changedRanges where !deletedIDs.contains(segmentID) {
            materialized[segmentID] = range
        }
        return materialized
    }

    init(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        deletedIDs: Set<UUID> = [],
        didAdjust: Bool
    ) {
        self.rows = rows
        self.baseRanges = ranges
        self.changedRanges = [:]
        self.affectedSegmentIDs = []
        self.deletedIDs = deletedIDs
        self.didAdjust = didAdjust
    }

    init(
        rows: [SubtitleSegment],
        baseRanges: [UUID: SubtitleBoundaryFrameRange],
        changedRanges: [UUID: SubtitleBoundaryFrameRange],
        affectedSegmentIDs: Set<UUID>? = nil,
        deletedIDs: Set<UUID> = [],
        didAdjust: Bool
    ) {
        self.rows = rows
        self.baseRanges = baseRanges
        self.changedRanges = changedRanges
        self.affectedSegmentIDs = affectedSegmentIDs ?? Set(changedRanges.keys)
        self.deletedIDs = deletedIDs
        self.didAdjust = didAdjust
    }
}

/// Sparse write overlay used by the 240-Hz interaction path. Reading falls
/// through to the immutable drag-begin snapshot; writing never triggers a COW
/// clone of that snapshot.
struct SubtitleBoundaryFrameRangeDelta {
    let baseRanges: [UUID: SubtitleBoundaryFrameRange]
    private(set) var changedRanges: [UUID: SubtitleBoundaryFrameRange] = [:]
    private(set) var deletedIDs: Set<UUID> = []

    subscript(segmentID: UUID) -> SubtitleBoundaryFrameRange? {
        get {
            guard !deletedIDs.contains(segmentID) else { return nil }
            return changedRanges[segmentID] ?? baseRanges[segmentID]
        }
        set {
            deletedIDs.remove(segmentID)
            guard let newValue else {
                changedRanges.removeValue(forKey: segmentID)
                deletedIDs.insert(segmentID)
                return
            }
            if baseRanges[segmentID] == newValue {
                changedRanges.removeValue(forKey: segmentID)
            } else {
                changedRanges[segmentID] = newValue
            }
        }
    }

    var didAdjust: Bool {
        !changedRanges.isEmpty || !deletedIDs.isEmpty
    }
}

enum SubtitleDragPreviewOverlay {
    static func changedFrameRanges(
        source: [UUID: SubtitleBoundaryFrameRange],
        preview: [UUID: SubtitleBoundaryFrameRange]
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        var overlay: [UUID: SubtitleBoundaryFrameRange] = [:]
        overlay.reserveCapacity(min(preview.count, 8))
        for (segmentID, previewRange) in preview where source[segmentID] != previewRange {
            overlay[segmentID] = previewRange
        }
        return overlay
    }
}
