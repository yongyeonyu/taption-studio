import Foundation

enum TimelineSubtitleSegmentTouchSelectionPolicy {
    struct SelectionResolutionPreparation: Sendable {
        let signature: ResolutionInvalidationSignature
        let context: SubtitleSegmentSelectionActionState.ResolutionContext
    }

    struct ResolutionInvalidationSignature: Equatable, Sendable {
        struct Entry: Equatable, Sendable {
            let id: UUID
            let index: Int
            let start: TimeInterval
            let end: TimeInterval
        }

        let normalizedFPSMilliframe: Int
        let entries: [Entry]
    }

    struct ResolutionRefreshToken: Equatable, Sendable {
        let normalizedFPSMilliframe: Int
        let subtitleCount: Int
        let structuralHash: Int
    }

    struct FrameBlock: Equatable, Sendable {
        let id: UUID
        let startFrame: Int
        let endFrame: Int

        init(id: UUID, startFrame: Int, endFrame: Int) {
            self.id = id
            self.startFrame = startFrame
            self.endFrame = max(startFrame + 1, endFrame)
        }

        var centerFrame: Int {
            startFrame + max(0, endFrame - startFrame) / 2
        }
    }

    static func shouldPrimeSelection(
        isGap: Bool,
        isTextEditing: Bool,
        isSelected: Bool,
        didPrimeCurrentTouch: Bool
    ) -> Bool {
        !isGap && !isTextEditing && !isSelected && !didPrimeCurrentTouch
    }

    static func accessibilityValue(isSelected: Bool, text: String) -> String {
        let selectionValue = isSelected ? "selected yes" : "selected no"
        let textValue = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textValue.isEmpty else { return selectionValue }
        return "\(selectionValue) | \(textValue)"
    }

    static func segmentIDForFrame(
        _ targetFrame: Int,
        blocks: [FrameBlock]
    ) -> UUID? {
        segmentIDForFrame(
            targetFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame },
            idAt: { blocks[$0].id }
        )
    }

    static func segmentIndexForFrame(
        _ targetFrame: Int,
        blocks: [FrameBlock]
    ) -> (index: Int, isInside: Bool)? {
        guard blocks.count > 0 else { return nil }

        return segmentIndexForFrame(
            targetFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame }
        )
    }

    static func resolutionInvalidationSignature(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> ResolutionInvalidationSignature {
        prepareSelectionResolution(for: subtitles, fps: fps).signature
    }

    static func resolutionRefreshToken(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> ResolutionRefreshToken {
        let normalizedFPSMilliframe = Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        var hasher = Hasher()
        hasher.combine(normalizedFPSMilliframe)
        hasher.combine(subtitles.count)
        for subtitle in subtitles {
            hasher.combine(subtitle.id)
            hasher.combine(subtitle.index)
            hasher.combine(subtitle.start.bitPattern)
            hasher.combine(subtitle.end.bitPattern)
            hasher.combine(subtitle.isGap)
        }
        return ResolutionRefreshToken(
            normalizedFPSMilliframe: normalizedFPSMilliframe,
            subtitleCount: subtitles.count,
            structuralHash: hasher.finalize()
        )
    }

    static func prepareSelectionResolution(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> SelectionResolutionPreparation {
        let rows = canonicalNonGapRows(from: subtitles)
        let frameRanges = SubtitleBoundaryAdjustment.frameRanges(from: rows, fps: fps)
        let entries = rows.map { row in
            ResolutionInvalidationSignature.Entry(
                id: row.id,
                index: row.index,
                start: row.start,
                end: row.end
            )
        }
        let fpsKey = Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        let signature = ResolutionInvalidationSignature(
            normalizedFPSMilliframe: fpsKey,
            entries: entries
        )
        return SelectionResolutionPreparation(
            signature: signature,
            context: SubtitleSegmentSelectionActionState.ResolutionContext(
                rows: rows,
                frameRanges: frameRanges
            )
        )
    }

    static func segmentIDForFrame(
        _ targetFrame: Int,
        blockCount: Int,
        startFrameAt: (Int) -> Int,
        endFrameAt: (Int) -> Int,
        centerFrameAt: (Int) -> Int,
        idAt: (Int) -> UUID
    ) -> UUID? {
        guard blockCount > 0 else { return nil }

        if blockCount == 1 {
            return idAt(0)
        }

        if targetFrame < startFrameAt(0) {
            return idAt(0)
        }
        if targetFrame >= endFrameAt(blockCount - 1) {
            return idAt(blockCount - 1)
        }

        var low = 0
        var high = blockCount - 1
        var insertionIndex = blockCount

        while low <= high {
            let mid = (low + high) / 2
            let startFrame = startFrameAt(mid)
            let endFrame = endFrameAt(mid)
            if targetFrame < startFrame {
                insertionIndex = mid
                high = mid - 1
            } else if targetFrame >= endFrame {
                low = mid + 1
            } else {
                return idAt(mid)
            }
        }

        if insertionIndex <= 0 {
            return idAt(0)
        }
        if insertionIndex >= blockCount {
            return idAt(blockCount - 1)
        }

        let leftIndex = insertionIndex - 1
        let rightIndex = insertionIndex
        let leftDistance = abs(centerFrameAt(leftIndex) - targetFrame)
        let rightDistance = abs(centerFrameAt(rightIndex) - targetFrame)
        if leftDistance != rightDistance {
            return leftDistance < rightDistance ? idAt(leftIndex) : idAt(rightIndex)
        }
        return startFrameAt(leftIndex) <= startFrameAt(rightIndex)
            ? idAt(leftIndex)
            : idAt(rightIndex)
    }

    static func segmentIndexForFrame(
        _ targetFrame: Int,
        blockCount: Int,
        startFrameAt: (Int) -> Int,
        endFrameAt: (Int) -> Int,
        centerFrameAt: (Int) -> Int
    ) -> (index: Int, isInside: Bool)? {
        guard blockCount > 0 else { return nil }

        if blockCount == 1 {
            let startFrame = startFrameAt(0)
            let endFrame = endFrameAt(0)
            return (0, targetFrame >= startFrame && targetFrame < endFrame)
        }

        if targetFrame < startFrameAt(0) {
            return (0, false)
        }
        if targetFrame >= endFrameAt(blockCount - 1) {
            return (blockCount - 1, false)
        }

        var low = 0
        var high = blockCount - 1
        var insertionIndex = blockCount

        while low <= high {
            let mid = (low + high) / 2
            let startFrame = startFrameAt(mid)
            let endFrame = endFrameAt(mid)
            if targetFrame < startFrame {
                insertionIndex = mid
                high = mid - 1
            } else if targetFrame >= endFrame {
                low = mid + 1
            } else {
                return (mid, true)
            }
        }

        if insertionIndex <= 0 {
            return (0, false)
        }
        if insertionIndex >= blockCount {
            return (blockCount - 1, false)
        }

        let leftIndex = insertionIndex - 1
        let rightIndex = insertionIndex
        let leftDistance = abs(centerFrameAt(leftIndex) - targetFrame)
        let rightDistance = abs(centerFrameAt(rightIndex) - targetFrame)
        if leftDistance != rightDistance {
            return (leftDistance < rightDistance ? leftIndex : rightIndex, false)
        }
        return (startFrameAt(leftIndex) <= startFrameAt(rightIndex) ? leftIndex : rightIndex, false)
    }

    private static func canonicalNonGapRows(from subtitles: [SubtitleSegment]) -> [SubtitleSegment] {
        let rows = SubtitleTimelineRows.renumber(subtitles).filter { !$0.isGap }
        guard rows.count > 1 else { return rows }
        let isSorted = rows.indices.dropFirst().allSatisfy { index in
            let previous = rows[index - 1]
            let current = rows[index]
            if previous.start == current.start {
                return previous.index <= current.index
            }
            return previous.start <= current.start
        }
        guard !isSorted else { return rows }
        return rows.sorted { lhs, rhs in
            if lhs.start == rhs.start {
                return lhs.index < rhs.index
            }
            return lhs.start < rhs.start
        }
    }
}
