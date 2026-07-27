import Foundation

struct SubtitleBoundaryDragSession: Equatable, Sendable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let behavior: SubtitleBoundaryDragBehavior
    let originalSubtitles: [SubtitleSegment]
    let dragContext: SubtitleBoundaryDragContext
}

struct SubtitleSegmentMoveSession: Equatable, Sendable {
    let segmentID: UUID
    let originalSubtitles: [SubtitleSegment]
    let moveContext: SubtitleBoundaryDragContext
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

struct SubtitleBoundaryDragContext: Equatable, Sendable {
    let rows: [SubtitleSegment]
    let ranges: [UUID: SubtitleBoundaryFrameRange]
    let rowIndexByID: [UUID: Int]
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

    /// O(1) render-path form. Eligibility depends only on the row itself:
    /// every real subtitle may move and generated silence rows may not.
    static func canEnterWholeSegmentMove(segment: SubtitleSegment) -> Bool {
        // Product contract: long-pressing any real subtitle body or arrow
        // enters fixed-duration whole-segment move. Gap rows stay excluded.
        !segment.isGap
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
        allowAttachedGapPairing: Bool = false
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
            return adjustment.rows
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = adjustment.rows.compactMap { segment -> SubtitleSegment? in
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
}

struct ResolvedFrameAdjustment {
    let rows: [SubtitleSegment]
    let ranges: [UUID: SubtitleBoundaryFrameRange]
    var deletedIDs: Set<UUID> = []
    let didAdjust: Bool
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
