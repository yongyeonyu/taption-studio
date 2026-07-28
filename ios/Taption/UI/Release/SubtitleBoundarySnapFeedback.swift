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
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        context: SubtitleBoundaryDragContext? = nil,
        candidateCache: SubtitleBoundarySnapCandidateCache? = nil,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> SubtitleBoundarySnapFeedback? {
        guard enableMagnetSnapping else { return nil }
        let normalizedFPS = context?.normalizedFPS ?? FrameClockSync.normalizeFPS(fps)
        let rows = context?.rows ?? subtitles
        let segment = context?.rowIndexByID[segmentID].flatMap { index in
            rows.indices.contains(index) ? rows[index] : nil
        } ?? subtitles.first(where: { $0.id == segmentID })
        guard let segment else {
            return nil
        }
        let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
        let originalFrame = edge == .start ? segmentRange.lowerBound : segmentRange.upperBound
        let inferredTotalFrames = context?.totalFrames
            ?? FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        // The candidate domain belongs to the immutable drag session. Keeping
        // the volatile finger frame out of this bound lets the per-session snap
        // candidate cache hit even when the pointer briefly moves past the end.
        let resolvedTotalFrames = max(1, totalFrames, inferredTotalFrames, originalFrame)
        if let prioritizedPlayheadFrame = prioritizedPlayheadSnapFrame(
            requestedFrame: requestedFrame,
            originalFrame: originalFrame,
            playheadFrame: playheadFrame,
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
        let candidates = candidateCache?.candidates(matching: resolvedTotalFrames)
            ?? SubtitleBoundarySnapping.candidates(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: resolvedTotalFrames,
            excluding: segmentID,
            playheadFrame: playheadFrame,
            speechRanges: speechRanges,
            cutCandidates: cutCandidates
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
                from: rows,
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
        case "cut_exact":
            return 13
        case "playhead":
            return 12
        case "subtitle":
            return 11
        case "gap":
            return 8
        case "cut_detected":
            return 7
        case "vad":
            return 6
        case "timeline":
            return 5
        default:
            return 0
        }
    }
}

/// Red dashed destination guide for subtitle boundary moves — both the arrow
/// handles and the diamond handles. Owner directive 2026-07-28 restored this
/// to the destructive (red) accent at a one-point screen-space width; it had
/// drifted onto the `accentAlert` family, which most palettes render orange.
/// Style constants are shared with the clip trim ghost in `WaveformPanelView`
/// through `TimelineDestinationGuideVisual` so the two cannot desync again.
struct SubtitleBoundarySnapFeedbackView: View {
    let xPosition: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let height = max(1, bottomY - topY)
        let lineWidth = TimelineDestinationGuideVisual.lineWidth
        let accent = editorInterfaceSettings.palette.destructiveAccent
            .opacity(TimelineDestinationGuideVisual.strokeOpacity)
        Path { path in
            path.move(to: CGPoint(x: lineWidth / 2, y: 0))
            path.addLine(to: CGPoint(x: lineWidth / 2, y: height))
        }
        .stroke(
            accent,
            style: StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                dash: TimelineDestinationGuideVisual.dash
            )
        )
        // Owner 2026-07-29: subtle glow restored around the 1pt core. The
        // shadow never widens or softens the core stroke itself.
        .shadow(
            color: editorInterfaceSettings.palette.destructiveAccent
                .opacity(TimelineDestinationGuideVisual.glowOpacity),
            radius: TimelineDestinationGuideVisual.glowRadius
        )
        .frame(width: lineWidth, height: height)
        .position(
            x: TimelineDestinationGuideVisual.pixelAlignedX(
                xPosition,
                displayScale: displayScale
            ),
            y: topY + height / 2
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
