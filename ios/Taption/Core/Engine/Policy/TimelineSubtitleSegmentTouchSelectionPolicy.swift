import Foundation
import CoreGraphics

nonisolated enum TimelineSubtitleSegmentTouchSelectionPolicy {
    nonisolated static let gapAddTapMinimumWidth: CGFloat = 88
    nonisolated static let gapAddTapRelativeWidth: CGFloat = 0.32

    nonisolated struct SelectionResolutionPreparation: Sendable {
        let signature: ResolutionInvalidationSignature
        let context: SubtitleSegmentSelectionActionState.ResolutionContext
    }

    nonisolated struct ResolutionInvalidationSignature: Equatable, Sendable {
        nonisolated struct Entry: Equatable, Sendable {
            let id: UUID
            let index: Int
            let start: TimeInterval
            let end: TimeInterval
        }

        let normalizedFPSMilliframe: Int
        let entries: [Entry]
    }

    nonisolated struct ResolutionRefreshToken: Equatable, Sendable {
        let normalizedFPSMilliframe: Int
        let subtitleCount: Int
        let structuralHash: Int
    }

    nonisolated struct FrameBlock: Equatable, Sendable {
        let id: UUID
        let startFrame: Int
        let endFrame: Int

        nonisolated init(id: UUID, startFrame: Int, endFrame: Int) {
            self.id = id
            self.startFrame = startFrame
            self.endFrame = max(startFrame + 1, endFrame)
        }

        nonisolated var centerFrame: Int {
            startFrame + max(0, endFrame - startFrame) / 2
        }
    }

    nonisolated static func shouldPrimeSelection(
        isGap: Bool,
        isTextEditing: Bool,
        isSelected: Bool,
        didPrimeCurrentTouch: Bool
    ) -> Bool {
        !isTextEditing && !isSelected && !didPrimeCurrentTouch
    }

    nonisolated static func accessibilityValue(isSelected: Bool, text: String) -> String {
        let selectionValue = isSelected ? "selected yes" : "selected no"
        let textValue = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textValue.isEmpty else { return selectionValue }
        return "\(selectionValue) | \(textValue)"
    }

    nonisolated static func shouldTreatGapTapAsAddSubtitle(
        locationX: CGFloat,
        blockWidth: CGFloat
    ) -> Bool {
        let resolvedWidth = max(0, blockWidth)
        guard resolvedWidth > 0 else { return false }
        let activationWidth = min(
            resolvedWidth,
            max(gapAddTapMinimumWidth, resolvedWidth * gapAddTapRelativeWidth)
        )
        let centerX = resolvedWidth / 2
        return abs(locationX - centerX) <= activationWidth / 2
    }

    /// Width of the timeline lane's dedicated silence "+" hit target.
    ///
    /// Owner 2026-08-04 ("무음 + — 자막에디터 ok, 자막세그먼트에서는 NG"): the lane's
    /// add affordance lived in the gap tile at body z, while both neighbouring
    /// subtitles mount a 52 pt invisible boundary-diamond target
    /// (`BoundaryHandleInteractionTuning.touchTargetSize`) at handle z directly
    /// over the gap's two edges. A gap narrower than ~2x that size therefore
    /// had NO reachable pixel left, which is why the identical model action
    /// worked from the subtitle editor and not from the segment lane.
    ///
    /// The lane now mounts this centred target above the handles — the same
    /// "the surface that paints the glyph owns the touch" rule the editor's
    /// retained transcript already follows. It stays centred and never wider
    /// than the gap, so gap-edge selection, split and pan are unchanged.
    nonisolated static let gapAddHitTargetPreferredWidth: CGFloat = 44

    nonisolated static func gapAddHitTargetWidth(blockWidth: CGFloat) -> CGFloat {
        let resolvedWidth = max(0, blockWidth)
        guard resolvedWidth > 0 else { return 0 }
        return min(resolvedWidth, gapAddHitTargetPreferredWidth)
    }

    /// SILSHR1130: the strips of a silence tile where its own edge arrows are
    /// drawn. The lane's gap overlay does not claim them, so the arrow handle
    /// underneath gets the press. A tile too narrow to keep a middle third for
    /// the "+" and the pan gets no strip.
    nonisolated static func gapArrowPassThroughRects(
        gapRect: CGRect,
        arrowTouchWidth: CGFloat,
        showsStartArrow: Bool,
        showsEndArrow: Bool
    ) -> [CGRect] {
        let width = min(max(0, arrowTouchWidth), gapRect.width / 3)
        guard width >= 12 else { return [] }
        var rects: [CGRect] = []
        if showsStartArrow {
            rects.append(CGRect(x: gapRect.minX, y: gapRect.minY, width: width, height: gapRect.height))
        }
        if showsEndArrow {
            rects.append(CGRect(x: gapRect.maxX - width, y: gapRect.minY, width: width, height: gapRect.height))
        }
        return rects
    }

    nonisolated static func segmentIDForFrame(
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

    nonisolated static func segmentIndexForFrame(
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

    nonisolated static func resolutionInvalidationSignature(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> ResolutionInvalidationSignature {
        prepareSelectionResolution(for: subtitles, fps: fps).signature
    }

    nonisolated static func resolutionRefreshToken(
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

    nonisolated static func prepareSelectionResolution(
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

    nonisolated static func segmentIDForFrame(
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

    nonisolated static func segmentIndexForFrame(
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

    private nonisolated static func canonicalNonGapRows(from subtitles: [SubtitleSegment]) -> [SubtitleSegment] {
        let rows = SubtitleTimelineRows.renumber(subtitles)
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

enum TimelineSubtitleSegmentContentVisibilityPolicy {
    /// Match AISS's legibility contract: zoom duration/percentage does not hide
    /// text, but a segment needs enough on-screen width to render a meaningful
    /// clipped label. Narrower segments keep their block and boundary visible.
    static let minimumTextDisplayWidth: Double = 44

    static func shouldRenderText(
        blockDisplayWidth: Double,
        isTextEditing: Bool,
        usesAggressivePhoneSegmentSimplification _: Bool
    ) -> Bool {
        guard !isTextEditing else { return true }
        guard blockDisplayWidth.isFinite else { return false }
        return blockDisplayWidth >= minimumTextDisplayWidth
    }

    static func shouldShowCurrentSubtitlePopup(
        text: String,
        blockDisplayWidth: Double,
        textEdgeInset: Double,
        timelineFontSize: Double,
        isTextEditing: Bool,
        usesAggressivePhoneSegmentSimplification: Bool
    ) -> Bool {
        guard !isTextEditing else { return false }
        let normalizedText = SubtitleLineDisplayPolicy.normalizedText(for: text)
        guard !normalizedText.isEmpty else { return false }
        guard shouldRenderText(
            blockDisplayWidth: blockDisplayWidth,
            isTextEditing: false,
            usesAggressivePhoneSegmentSimplification: usesAggressivePhoneSegmentSimplification
        ) else {
            return true
        }
        let visibleTextWidth = max(1, blockDisplayWidth - max(0, textEdgeInset) * 2)
        return estimatedLongestLineWidth(
            text: normalizedText,
            timelineFontSize: timelineFontSize
        ) > visibleTextWidth
    }

    private static func estimatedLongestLineWidth(
        text: String,
        timelineFontSize: Double
    ) -> Double {
        return text
            .components(separatedBy: "\n")
            .map { estimatedLineWidth($0, timelineFontSize: timelineFontSize) }
            .max() ?? 0
    }

    private static func estimatedLineWidth(
        _ line: String,
        timelineFontSize: Double
    ) -> Double {
        let units = line.reduce(0.0) { partial, character in
            let scalar = character.unicodeScalars.first?.value ?? 0
            if character.isWhitespace {
                return partial + 0.34
            }
            if scalar >= 0x1100 {
                return partial + 0.96
            }
            return partial + 0.56
        }
        return units * max(1, timelineFontSize)
    }
}
