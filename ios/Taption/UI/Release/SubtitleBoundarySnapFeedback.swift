import SwiftUI

struct SubtitleBoundarySnapFeedback: Equatable, Sendable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let behavior: SubtitleBoundaryDragBehavior
    let snapFrame: Int
    let candidateKind: String

    static func resolve(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        requestedFrame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil,
        speechRanges: [WaveformSpeechRange] = [],
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> SubtitleBoundarySnapFeedback? {
        guard enableMagnetSnapping else { return nil }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
        let originalFrame = edge == .start ? segmentRange.lowerBound : segmentRange.upperBound
        let inferredTotalFrames = FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        let resolvedTotalFrames = max(1, totalFrames, inferredTotalFrames, requestedFrame, originalFrame)
        let snapPlayheadFrame = behavior == .singleEdgeMove ? nil : playheadFrame
        if let prioritizedPlayheadFrame = prioritizedPlayheadSnapFrame(
            requestedFrame: requestedFrame,
            originalFrame: originalFrame,
            playheadFrame: snapPlayheadFrame,
            fps: normalizedFPS,
            minimumFrame: 0,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: Set([originalFrame]),
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        ) {
            return SubtitleBoundarySnapFeedback(
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                snapFrame: prioritizedPlayheadFrame,
                candidateKind: "playhead"
            )
        }
        let candidates = SubtitleBoundarySnapping.candidates(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: resolvedTotalFrames,
            excluding: segmentID,
            playheadFrame: snapPlayheadFrame,
            speechRanges: speechRanges
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: requestedFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: 0,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: Set([originalFrame]),
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        guard let candidate = result.candidate else {
            return resolvePreviewAttachment(
                from: subtitles,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                previewFrameRanges: previewFrameRanges,
                suppressGapCandidateAttachment: false
            )
        }
        return SubtitleBoundarySnapFeedback(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            snapFrame: result.snappedFrame,
            candidateKind: candidate.kind
        )
    }

    static func resolveSegmentMove(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection = .none,
        enableMagnetSnapping: Bool = true,
        suppressGapCandidateAttachment: Bool = false
    ) -> SubtitleBoundarySnapFeedback? {
        guard enableMagnetSnapping else { return nil }
        let prioritizedEdges: [SubtitleBoundaryEdge] = switch direction {
        case .right:
            [.end, .start]
        case .left, .none:
            [.start, .end]
        }
        for edge in prioritizedEdges {
            if let feedback = resolvePreviewAttachment(
                from: subtitles,
                segmentID: segmentID,
                edge: edge,
                behavior: .pairedBoundary,
                previewFrameRanges: previewFrameRanges,
                suppressGapCandidateAttachment: suppressGapCandidateAttachment
            ) {
                return feedback
            }
        }
        return nil
    }

    static func resolveSelectionMove(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        enableMagnetSnapping: Bool = true
    ) -> SubtitleBoundarySnapFeedback? {
        guard enableMagnetSnapping else { return nil }
        let selectedIDs = Set(selection.selectedSegmentIDs)
        let selectedRanges = selection.selectedSegmentIDs.compactMap { previewFrameRanges[$0] }
        guard !selectedRanges.isEmpty else { return nil }
        let selectionSpan = frameSpan(
            of: selectedRanges.map { ($0.startFrame, $0.endFrame) },
            default: (selection.startFrame, selection.endFrame)
        )
        let selectionStartFrame = selectionSpan.min
        let selectionEndFrame = selectionSpan.max

        if let attachedKind = attachedCandidateKind(
            from: subtitles,
            excluding: selectedIDs,
            frame: selectionStartFrame,
            previewFrameRanges: previewFrameRanges
        ) {
            return SubtitleBoundarySnapFeedback(
                segmentID: selection.anchorSegmentID,
                edge: .start,
                behavior: .pairedBoundary,
                snapFrame: selectionStartFrame,
                candidateKind: attachedKind
            )
        }

        guard let attachedKind = attachedCandidateKind(
            from: subtitles,
            excluding: selectedIDs,
            frame: selectionEndFrame,
            previewFrameRanges: previewFrameRanges
        ) else {
            return nil
        }
        return SubtitleBoundarySnapFeedback(
            segmentID: selection.anchorSegmentID,
            edge: .end,
            behavior: .pairedBoundary,
            snapFrame: selectionEndFrame,
            candidateKind: attachedKind
        )
    }

    private static func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)],
        default: (min: Int, max: Int)
    ) -> (min: Int, max: Int) {
        guard !ranges.isEmpty else { return `default` }
        return frameSpan(of: ranges)
    }

    private static func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)]
    ) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.startFrame)
            maxFrame = max(maxFrame, range.endFrame)
        }

        if minFrame == Int.max {
            return (0, 0)
        }
        return (minFrame, maxFrame)
    }

    private static func resolvePreviewAttachment(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?,
        suppressGapCandidateAttachment: Bool
    ) -> SubtitleBoundarySnapFeedback? {
        guard let previewFrameRanges,
              let currentRange = previewFrameRanges[segmentID],
              let attachedKind = attachedCandidateKind(
                from: subtitles,
                segmentID: segmentID,
                frame: edge == .start ? currentRange.startFrame : currentRange.endFrame,
                previewFrameRanges: previewFrameRanges,
                suppressGapCandidateAttachment: suppressGapCandidateAttachment
              ) else {
            return nil
        }
        return SubtitleBoundarySnapFeedback(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            snapFrame: edge == .start ? currentRange.startFrame : currentRange.endFrame,
            candidateKind: attachedKind
        )
    }

    private static func prioritizedPlayheadSnapFrame(
        requestedFrame: Int,
        originalFrame: Int,
        playheadFrame: Int?,
        fps: Double,
        minimumFrame: Int,
        maximumFrame: Int,
        excludedOriginalFrames: Set<Int>,
        magnetSnappingStrengthStep: Int
    ) -> Int? {
        guard let playheadFrame else { return nil }
        let lower = min(minimumFrame, maximumFrame)
        let upper = max(minimumFrame, maximumFrame)
        let clampedPlayheadFrame = max(lower, min(upper, playheadFrame))
        guard !excludedOriginalFrames.contains(clampedPlayheadFrame) else { return nil }

        let crossedOrReachedPlayhead =
            (originalFrame <= clampedPlayheadFrame && requestedFrame >= clampedPlayheadFrame)
            || (originalFrame >= clampedPlayheadFrame && requestedFrame <= clampedPlayheadFrame)
        guard crossedOrReachedPlayhead else { return nil }

        let threshold = SubtitleBoundarySnapping.snapThresholdFrames(
            fps: fps,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        guard abs(requestedFrame - clampedPlayheadFrame) <= threshold else { return nil }
        return clampedPlayheadFrame
    }

    private static func attachedCandidateKind(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        frame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        suppressGapCandidateAttachment: Bool = false
    ) -> String? {
        return attachedCandidateKind(
            from: subtitles,
            excluding: Set([segmentID]),
            frame: frame,
            previewFrameRanges: previewFrameRanges,
            suppressGapCandidateAttachment: suppressGapCandidateAttachment
        )
    }

    private static func attachedCandidateKind(
        from subtitles: [SubtitleSegment],
        excluding excludedIDs: Set<UUID>,
        frame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        suppressGapCandidateAttachment: Bool = false
    ) -> String? {
        var bestKind: String?
        var bestPriority = Int.min
        for segment in subtitles where !excludedIDs.contains(segment.id) {
            guard let range = previewFrameRanges[segment.id] else { continue }
            let isAttached = abs(range.startFrame - frame) <= 1 || abs(range.endFrame - frame) <= 1
            guard isAttached else { continue }
            if suppressGapCandidateAttachment && segment.isGap {
                continue
            }
            let kind = segment.isGap ? "gap" : "subtitle"
            let priority = candidatePriority(kind)
            if priority > bestPriority {
                bestKind = kind
                bestPriority = priority
            }
        }
        return bestKind
    }

    private static func candidatePriority(_ kind: String) -> Int {
        switch kind {
        case "playhead":
            return 11
        case "subtitle":
            return 10
        case "gap":
            return 8
        case "timeline":
            return 5
        default:
            return 0
        }
    }
}

struct SubtitleBoundarySnapFeedbackView: View {
    let xPosition: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat

    var body: some View {
        let height = max(1, bottomY - topY)
        let accent = Color(red: 1.0, green: 0.04, blue: 0.08)
        Path { path in
            path.move(to: CGPoint(x: 0.5, y: 0))
            path.addLine(to: CGPoint(x: 0.5, y: height))
        }
        .stroke(
            accent,
            style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [6, 3])
        )
        .frame(width: 4, height: height)
        .position(x: xPosition, y: topY + height / 2)
        .shadow(color: accent.opacity(0.6), radius: 2, x: 0, y: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum SubtitleBoundarySnapFeedbackPrimitiveFactory {
    static func guidePrimitives(
        xPosition: CGFloat,
        topY: CGFloat,
        bottomY: CGFloat,
        role: TimelineRenderPrimitiveRole
    ) -> [TimelineRenderRectPrimitive] {
        guard role == .snapFeedbackGuide || role == .insertionCursor else {
            return []
        }
        let height = max(1, bottomY - topY)
        let haloLineWidth: CGFloat = 5
        let coreLineWidth: CGFloat = 3
        let dashLength: CGFloat = 6
        let gapLength: CGFloat = 3
        let haloColor = TimelineRenderColor(red: 1.0, green: 0.04, blue: 0.08, alpha: 0.32)
        let coreColor = TimelineRenderColor(red: 1.0, green: 0.04, blue: 0.08, alpha: 1)
        var primitives: [TimelineRenderRectPrimitive] = []
        var y = topY
        let maxY = topY + height
        while y < maxY {
            let dashHeight = min(dashLength, maxY - y)
            primitives.append(
                TimelineRenderRectPrimitive(
                    role: role,
                    rect: CGRect(
                        x: xPosition - haloLineWidth / 2,
                        y: y,
                        width: haloLineWidth,
                        height: dashHeight
                    ),
                    fill: haloColor
                )
            )
            primitives.append(
                TimelineRenderRectPrimitive(
                    role: role,
                    rect: CGRect(
                        x: xPosition - coreLineWidth / 2,
                        y: y,
                        width: coreLineWidth,
                        height: dashHeight
                    ),
                    fill: coreColor
                )
            )
            y += dashLength + gapLength
        }
        return primitives
    }
}
