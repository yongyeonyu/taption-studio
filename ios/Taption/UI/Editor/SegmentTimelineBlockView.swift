import SwiftUI
import Combine

struct SegmentTimelineBlock: Identifiable {
    let id: UUID
    let segment: SubtitleSegment
    let startFrame: Int
    let endFrame: Int

    var centerFrame: Int {
        startFrame + max(0, endFrame - startFrame) / 2
    }
}

struct SegmentTimelineRenderBlock: Identifiable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
}

struct SegmentTimelineBlockCollection {
    let blocks: [SegmentTimelineBlock]
    let blocksByID: [UUID: SegmentTimelineBlock]
}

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
        playheadFrame: Int? = nil
    ) -> SubtitleBoundarySnapFeedback? {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
        let originalFrame = edge == .start ? segmentRange.lowerBound : segmentRange.upperBound
        let inferredTotalFrames = FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        let resolvedTotalFrames = max(1, totalFrames, inferredTotalFrames, requestedFrame, originalFrame)
        let candidates = SubtitleBoundarySnapping.candidates(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: resolvedTotalFrames,
            excluding: segmentID,
            playheadFrame: playheadFrame
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: requestedFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: 0,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: Set([originalFrame])
        )
        guard let candidate = result.candidate else {
            return resolvePreviewAttachment(
                from: subtitles,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                previewFrameRanges: previewFrameRanges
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
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> SubtitleBoundarySnapFeedback? {
        resolvePreviewAttachment(
            from: subtitles,
            segmentID: segmentID,
            edge: .start,
            behavior: .pairedBoundary,
            previewFrameRanges: previewFrameRanges
        ) ?? resolvePreviewAttachment(
            from: subtitles,
            segmentID: segmentID,
            edge: .end,
            behavior: .pairedBoundary,
            previewFrameRanges: previewFrameRanges
        )
    }

    static func resolveSelectionMove(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> SubtitleBoundarySnapFeedback? {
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
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> SubtitleBoundarySnapFeedback? {
        guard let previewFrameRanges,
              let currentRange = previewFrameRanges[segmentID],
              let attachedKind = attachedCandidateKind(
                from: subtitles,
                segmentID: segmentID,
                frame: edge == .start ? currentRange.startFrame : currentRange.endFrame,
                previewFrameRanges: previewFrameRanges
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

    private static func attachedCandidateKind(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        frame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> String? {
        return attachedCandidateKind(
            from: subtitles,
            excluding: Set([segmentID]),
            frame: frame,
            previewFrameRanges: previewFrameRanges
        )
    }

    private static func attachedCandidateKind(
        from subtitles: [SubtitleSegment],
        excluding excludedIDs: Set<UUID>,
        frame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> String? {
        var bestKind: String?
        var bestPriority = Int.min
        for segment in subtitles where !excludedIDs.contains(segment.id) {
            guard let range = previewFrameRanges[segment.id] else { continue }
            let isAttached = abs(range.startFrame - frame) <= 1 || abs(range.endFrame - frame) <= 1
            guard isAttached else { continue }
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
        case "subtitle":
            return 10
        case "playhead":
            return 9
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
        let accent = Color.red.opacity(0.5)
        Path { path in
            path.move(to: CGPoint(x: 0.4, y: 0))
            path.addLine(to: CGPoint(x: 0.4, y: height))
        }
        .stroke(
            accent,
            style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [4, 5])
        )
        .frame(width: 1, height: height)
        .position(x: xPosition, y: topY + height / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleSegmentTrackCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            for block in orderedBlocks {
                draw(block: block, in: size, context: &context)
            }
        }
        .subtitleTrackDrawingGroupIfNeeded()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var orderedBlocks: [SegmentTimelineRenderBlock] {
        guard !mergePreviewCandidateSegmentIDs.isEmpty else { return renderBlocks }
        var regularBlocks: [SegmentTimelineRenderBlock] = []
        var mergePreviewBlocks: [SegmentTimelineRenderBlock] = []
        regularBlocks.reserveCapacity(renderBlocks.count)
        mergePreviewBlocks.reserveCapacity(min(renderBlocks.count, mergePreviewCandidateSegmentIDs.count))

        for renderBlock in renderBlocks {
            if mergePreviewCandidateSegmentIDs.contains(renderBlock.segment.id) {
                mergePreviewBlocks.append(renderBlock)
            } else {
                regularBlocks.append(renderBlock)
            }
        }
        return regularBlocks + mergePreviewBlocks
    }

    private func draw(
        block: SegmentTimelineRenderBlock,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        guard block.rect.minX <= size.width, block.rect.maxX >= 0 else { return }
        let path = Path(block.rect)
        let style = visualStyle(for: block.segment)
        context.fill(path, with: .color(style.fill))
    }

    private func visualStyle(for segment: SubtitleSegment) -> BlockVisualStyle {
        let chromeStyle = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )
        return BlockVisualStyle(fill: chromeStyle.fill)
    }

    struct BlockVisualStyle {
        let fill: Color
    }
}

struct SegmentTimelineChromeOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )

        Group {
            if style.usesDashedStroke {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        style.stroke,
                        style: StrokeStyle(lineWidth: style.lineWidth, dash: [4, 3], dashPhase: 0)
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(style.stroke, lineWidth: style.lineWidth)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SegmentTimelineChromeStyle {
    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat
    let usesDashedStroke: Bool
}

enum SegmentTimelineChromeStyleResolver {
    static func resolve(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> SegmentTimelineChromeStyle {
        let segmentID = segment.id
        let isGap = segment.isGap
        let isOverlap = overlappingSubtitleIDs.contains(segmentID)
        let isBoundaryAdjusted = boundaryDragAdjustedSegmentIDs.contains(segmentID)
        let isLongPressSelected = longPressSelectedSegmentIDs.contains(segmentID)
        let isMergePreview = mergePreviewCandidateSegmentIDs.contains(segmentID)
        let active = isActive(
            segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID
        )
        let overlapStrokeOpacity: CGFloat = (segmentID == selectedSubtitleID || isLongPressSelected) ? 1.0 : 0.5

        let fill: Color = {
            if isGap {
                return palette.panelBackgroundAlt.opacity(0.56)
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.50)
            }
            if isLongPressSelected {
                return palette.accentSecondary.opacity(0.50)
            }
            return active
                ? palette.selectedSubtitleSegmentFill
                : palette.inactiveSegmentFill
        }()

        let stroke: Color = {
            if isOverlap {
                return Color.red.opacity(overlapStrokeOpacity)
            }
            if isBoundaryAdjusted {
                return (
                    palette.isWhiteModeEnabled
                        ? palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            }
            if isGap {
                return palette.gapStroke
            }
            if isLongPressSelected {
                return palette.accentSecondary.opacity(0.95)
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.86)
            }
            return active
                ? palette.accentPrimaryStroke
                : palette.inactiveSegmentStroke
        }()

        let lineWidth: CGFloat = {
            if isOverlap || isBoundaryAdjusted {
                return 2.3
            }
            if isLongPressSelected {
                return 3
            }
            if isMergePreview {
                return 2
            }
            return active ? 2 : 1
        }()

        return SegmentTimelineChromeStyle(
            fill: fill,
            stroke: stroke,
            lineWidth: lineWidth,
            usesDashedStroke: isBoundaryAdjusted
        )
    }

    private static func isActive(
        _ segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?
    ) -> Bool {
        segment.id == activeSubtitleID ||
            segment.id == selectedSubtitleID ||
            segment.id == editingSubtitleID
    }
}

private extension View {
    @ViewBuilder
    func subtitleTrackDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}

struct SegmentTimelineBlockView: View {
    let block: SegmentTimelineBlock
    let isActive: Bool
    let isSelected: Bool
    let isTextEditing: Bool
    let hasUnsavedTextChange: Bool
    let isLongPressSelected: Bool
    let isOverlappingSegment: Bool
    let isBoundaryDragAdjustedSegment: Bool
    let onTouchSelectSegment: (UUID) -> Void
    let onSelectSegment: (UUID, Int?) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let keyboardNavigationController: EditorTextInputNavigationController
    let onBeginTextEditing: (UUID) -> Void
    let onEditText: (UUID, String) -> Void
    let onTextFocusChanged: (UUID, Bool) -> Void
    let displayWidth: CGFloat
    let contentWidth: CGFloat
    let contentStartX: CGFloat
    let contentTopY: CGFloat
    let totalFrames: Int
    let drawsCanvasChrome: Bool
    let isInteractionLocked: Bool
    let showsPlayheadTail: Bool
    let playheadContentX: CGFloat?
    let playheadVisualState: PlayheadVisualState
    let allowsBodyDrag: Bool
    let usesLiveMovePreview: Bool
    let allowsLongPressMerge: Bool
    let onBeginLongPressMerge: () -> Void
    let onUpdateLongPressMerge: (CGFloat, Int?) -> Void
    let onFinishLongPressMerge: (CGFloat, Int?) -> Void
    let onCancelLongPressMerge: () -> Void
    let onBeginSegmentMove: () -> Void
    let onUpdateSegmentMove: (Int) -> Int
    let onFinishSegmentMove: (Int) -> Void
    let onAssignNextSpeaker: () -> Void
    @State private var draftText: String
    @State private var bodyDragMode: SegmentBodyDragMode?
    @State private var lastBodyMoveFrame: Int?
    @State private var bodyDragTouchOffsetX: CGFloat?
    @State private var longPressTouchOffsetX: CGFloat?
    @State private var bodyMoveVisualOffsetX: CGFloat = 0
    @State private var bodyMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State private var isTextFocused = false
    @State private var pendingTextCommitTask: Task<Void, Never>?
    @State private var isLongPressMergeActive = false
    @State private var lastLongPressUpdateFrame: Int?
    @State private var lastLongPressUpdateDirection: SubtitleSegmentSelectionActionState.Direction?
    @State private var didPrimeTouchSelection = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    private let textCommitDebounceNanoseconds: UInt64 = 180_000_000

    init(
        block: SegmentTimelineBlock,
        isActive: Bool,
        isSelected: Bool,
        isTextEditing: Bool,
        hasUnsavedTextChange: Bool,
        isLongPressSelected: Bool,
        isOverlappingSegment: Bool,
        isBoundaryDragAdjustedSegment: Bool,
        onTouchSelectSegment: @escaping (UUID) -> Void,
        onSelectSegment: @escaping (UUID, Int?) -> Void,
        onAddSubtitleFromSilenceSegment: @escaping (SubtitleSegment) -> Void,
        keyboardNavigationController: EditorTextInputNavigationController,
        onBeginTextEditing: @escaping (UUID) -> Void,
        onEditText: @escaping (UUID, String) -> Void,
        onTextFocusChanged: @escaping (UUID, Bool) -> Void,
        displayWidth: CGFloat,
        contentWidth: CGFloat,
        contentStartX: CGFloat,
        contentTopY: CGFloat,
        totalFrames: Int,
        drawsCanvasChrome: Bool = true,
        isInteractionLocked: Bool = false,
        showsPlayheadTail: Bool = false,
        playheadContentX: CGFloat? = nil,
        playheadVisualState: PlayheadVisualState = .normal,
        allowsBodyDrag: Bool = true,
        usesLiveMovePreview: Bool = false,
        allowsLongPressMerge: Bool = false,
        onBeginLongPressMerge: @escaping () -> Void = {},
        onUpdateLongPressMerge: @escaping (CGFloat, Int?) -> Void = { _, _ in },
        onFinishLongPressMerge: @escaping (CGFloat, Int?) -> Void = { _, _ in },
        onCancelLongPressMerge: @escaping () -> Void = {},
        onBeginSegmentMove: @escaping () -> Void,
        onUpdateSegmentMove: @escaping (Int) -> Int,
        onFinishSegmentMove: @escaping (Int) -> Void,
        onAssignNextSpeaker: @escaping () -> Void
    ) {
        self.block = block
        self.isActive = isActive
        self.isSelected = isSelected
        self.isTextEditing = isTextEditing
        self.hasUnsavedTextChange = hasUnsavedTextChange
        self.isLongPressSelected = isLongPressSelected
        self.isOverlappingSegment = isOverlappingSegment
        self.isBoundaryDragAdjustedSegment = isBoundaryDragAdjustedSegment
        self.onTouchSelectSegment = onTouchSelectSegment
        self.onSelectSegment = onSelectSegment
        self.onAddSubtitleFromSilenceSegment = onAddSubtitleFromSilenceSegment
        self.keyboardNavigationController = keyboardNavigationController
        self.onBeginTextEditing = onBeginTextEditing
        self.onEditText = onEditText
        self.onTextFocusChanged = onTextFocusChanged
        self.displayWidth = displayWidth
        self.contentWidth = contentWidth
        self.contentStartX = contentStartX
        self.contentTopY = contentTopY
        self.totalFrames = totalFrames
        self.drawsCanvasChrome = drawsCanvasChrome
        self.isInteractionLocked = isInteractionLocked
        self.showsPlayheadTail = showsPlayheadTail
        self.playheadContentX = playheadContentX
        self.playheadVisualState = playheadVisualState
        self.allowsBodyDrag = allowsBodyDrag
        self.usesLiveMovePreview = usesLiveMovePreview
        self.allowsLongPressMerge = allowsLongPressMerge
        self.onBeginLongPressMerge = onBeginLongPressMerge
        self.onUpdateLongPressMerge = onUpdateLongPressMerge
        self.onFinishLongPressMerge = onFinishLongPressMerge
        self.onCancelLongPressMerge = onCancelLongPressMerge
        self.onBeginSegmentMove = onBeginSegmentMove
        self.onUpdateSegmentMove = onUpdateSegmentMove
        self.onFinishSegmentMove = onFinishSegmentMove
        self.onAssignNextSpeaker = onAssignNextSpeaker
        _draftText = State(initialValue: block.segment.text)
    }

    var body: some View {
        Group {
            if block.segment.isGap {
                ZStack {
                    Button {
                        onAddSubtitleFromSilenceSegment(block.segment)
                    } label: {
                        Text("+")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                    .background(drawsCanvasChrome ? editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.56) : Color.clear)
                    .overlay(gapChromeOverlay)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Add subtitle from silence")

                    timelinePlayheadTailOverlay
                }
            } else {
                let segment = block.segment
                ZStack {
                    if drawsCanvasChrome {
                        (isActive ? editorInterfaceSettings.palette.selectedSubtitleSegmentFill : editorInterfaceSettings.palette.inactiveSegmentFill)
                    } else {
                        Color.clear
                    }

                    timelinePlayheadTailOverlay

                    timelineTextBody(segment: segment, edgeInset: blockEdgeInset)
                }
                .simultaneousGesture(segmentBodyGesture)
                .simultaneousGesture(segmentLongPressMergeGesture)
                .overlay(segmentChromeOverlay)
                .contentShape(Rectangle())
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Subtitle segment")
                .accessibilityValue(segmentAccessibilityValue)
                .accessibilityIdentifier("tile.subtitle_segment.\(segment.index)")
                .simultaneousGesture(segmentTouchSelectionGesture)
                .overlay {
                    if !isInteractionLocked && !isTextEditing {
                        TimelineSegmentTapRecognizerOverlay(
                            onSingleTap: { xLocation in
                                // 삭제 금지: 더블클릭과 싱글클릭 간섭 방지를 위해 UIKit recognizer 사용
                                onSelectSegment(segment.id, tapFrame(locationX: xLocation, width: blockDisplayWidth))
                            },
                            onDoubleTap: {
                                // 삭제 금지: 더블클릭으로 텍스트 편집 진입
                                onBeginTextEditing(segment.id)
                            }
                        )
                        .allowsHitTesting(true)
                    }
                }
                .offset(x: bodyMoveVisualOffsetX)
                .compositingGroup()
            }
        }
        .zIndex(bodyMoveVisualOffsetX == 0 ? 0 : 10)
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
        .onChange(of: isTextEditing) { _, editing in
            if editing {
                draftText = block.segment.text
                DispatchQueue.main.async {
                    isTextFocused = true
                }
            } else {
                flushPendingTextCommit()
                isTextFocused = false
            }
        }
        .onChange(of: block.segment.text) { _, newValue in
            if !isTextFocused, draftText != newValue {
                draftText = newValue
            }
        }
        .onChange(of: isTextFocused) { _, focused in
            guard !block.segment.isGap else { return }
            if !focused {
                flushPendingTextCommit()
            }
            onTextFocusChanged(block.segment.id, focused)
        }
        .onAppear {
            guard isTextEditing, !block.segment.isGap else { return }
            draftText = block.segment.text
            DispatchQueue.main.async {
                isTextFocused = true
            }
        }
        .onDisappear {
            flushPendingTextCommit()
        }
    }

    @ViewBuilder
    private var gapChromeOverlay: some View {
        if drawsCanvasChrome {
            RoundedRectangle(cornerRadius: 0)
                .strokeBorder(editorInterfaceSettings.palette.gapStroke, lineWidth: 1)
        }
    }

    @ViewBuilder
    private var segmentChromeOverlay: some View {
        if drawsCanvasChrome {
            let overlapBorderOpacity: CGFloat = (isSelected || isLongPressSelected) ? 1.0 : 0.5
            let overlayColor: Color = if isOverlappingSegment {
                Color.red.opacity(overlapBorderOpacity)
            } else if isBoundaryDragAdjustedSegment {
                (
                    editorInterfaceSettings.whiteModeEnabled
                        ? editorInterfaceSettings.palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            } else if isLongPressSelected {
                editorInterfaceSettings.palette.accentSecondary.opacity(0.95)
            } else {
                isActive ? editorInterfaceSettings.palette.accentPrimaryStroke : editorInterfaceSettings.palette.inactiveSegmentStroke
            }
            let overlayLineWidth: CGFloat = if isOverlappingSegment || isBoundaryDragAdjustedSegment {
                2
            } else if isLongPressSelected || isActive {
                2
            } else {
                1
            }
            if isBoundaryDragAdjustedSegment {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        overlayColor,
                        style: StrokeStyle(lineWidth: overlayLineWidth, dash: [4, 3], dashPhase: 0)
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(overlayColor, lineWidth: overlayLineWidth)
            }
        }
    }

    private var blockDisplayWidth: CGFloat {
        max(1, CGFloat(blockDurationFrames) / CGFloat(max(totalFrames, 1)) * contentWidth)
    }

    private var blockDurationFrames: Int {
        max(1, block.endFrame - block.startFrame)
    }

    private var blockEdgeInset: CGFloat {
        min(58, max(46, blockDisplayWidth * 0.2))
    }

    private var usesAggressivePhoneSegmentSimplification: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && blockDisplayWidth < 88
    }

    private var shouldRenderTimelineText: Bool {
        TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
            blockDisplayWidth: Double(blockDisplayWidth),
            isTextEditing: isTextEditing,
            usesAggressivePhoneSegmentSimplification: usesAggressivePhoneSegmentSimplification
        )
    }

    private func tapFrame(locationX: CGFloat, width: CGFloat) -> Int {
        let boundedX = min(max(locationX, 0), max(width, 1))
        let frameSpan = max(1, block.endFrame - block.startFrame)
        let offsetFrame = Int((boundedX / max(width, 1) * CGFloat(frameSpan)).rounded())
        let frame = block.startFrame + offsetFrame
        let upperPlayableFrame = max(block.startFrame, block.endFrame - 1)
        return min(max(frame, block.startFrame), upperPlayableFrame)
    }

    @ViewBuilder
    private func timelineTextBody(segment: SubtitleSegment, edgeInset: CGFloat) -> some View {
        if !shouldRenderTimelineText {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                if isTextEditing {
                    SubtitleMultilineTextInputView(
                        text: $draftText,
                        isFocused: $isTextFocused,
                        font: .systemFont(
                            ofSize: EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings),
                            weight: .medium
                        ),
                        textColor: timelineTextColor,
                        textAlignment: .center,
                        accessibilityIdentifier: "field.subtitle_timeline_text.\(segment.index)",
                        keyboardNavigationController: keyboardNavigationController,
                        keyboardNavigationMode: .timeline,
                        keyboardNavigationSegmentID: segment.id,
                        onReturnWithoutShift: {
                            isTextFocused = false
                        }
                    )
                        .frame(
                            minHeight: 22,
                            maxHeight: EditorTextScaleMetrics.timelineTextInputMaxHeight(for: editorInterfaceSettings)
                        )
                        .onChange(of: draftText) { _, newValue in
                            scheduleTextCommit(for: newValue)
                        }
                        .accessibilityLabel("Subtitle segment text")
                        .accessibilityIdentifier("field.subtitle_timeline_text.\(segment.index)")
                } else {
                    TimelineSubtitleSegmentTextContentView(
                        text: segment.text,
                        hasUnsavedTextChange: hasUnsavedTextChange,
                        hasRecognizedVoiceInputText: hasRecognizedVoiceInputText,
                        edgeInset: edgeInset
                    )
                }
            }
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: isTextEditing ? .center : .leading
            )
        }
    }

    private var timelineTextColor: Color {
        hasUnsavedTextChange
            ? (hasRecognizedVoiceInputText
                ? editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
                : editorInterfaceSettings.palette.accentWarning)
            : editorInterfaceSettings.palette.primaryText
    }

    private var hasRecognizedVoiceInputText: Bool {
        VoiceInputPlaceholderPolicy.isRecognizedTranscript(block.segment)
    }

    @ViewBuilder
    private var timelinePlayheadTailOverlay: some View {
        if showsPlayheadTail,
           let playheadContentX,
           let localX = PlayheadVisualState.subtitleTrackSegmentTailLocalX(
            playheadContentX: playheadContentX,
            segmentStartX: contentStartX,
            segmentWidth: displayWidth
        ) {
            Rectangle()
                .fill(
                    Color.playheadAccent(
                        for: playheadVisualState,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .opacity(PlayheadVisualState.subtitleTrackSegmentTailOpacity)
                )
                .frame(width: 1, height: segmentBlockHeightForTimeline)
                .position(
                    x: min(max(0, localX), displayWidth),
                    y: segmentBlockHeightForTimeline / 2
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var segmentBlockHeightForTimeline: CGFloat {
        EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
    }

    private func scheduleTextCommit(for newValue: String) {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: textCommitDebounceNanoseconds)
            guard !Task.isCancelled, draftText == newValue else { return }
            pendingTextCommitTask = nil
            onEditText(block.segment.id, newValue)
        }
    }

    private func flushPendingTextCommit() {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = nil
        onEditText(block.segment.id, draftText)
    }

    private var segmentAccessibilityValue: String {
        TimelineSubtitleSegmentTouchSelectionPolicy.accessibilityValue(
            isSelected: isSelected,
            text: block.segment.text
        )
    }

    private var segmentTouchSelectionGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { _ in
                guard !isInteractionLocked, !block.segment.isGap, !isTextEditing else { return }
                primeTouchSelectionIfNeeded()
            }
            .onEnded { _ in
                didPrimeTouchSelection = false
            }
    }

    private var segmentBodyGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard !isInteractionLocked, !block.segment.isGap, !isTextEditing else { return }
                if bodyDragMode == nil {
                    guard allowsBodyDrag, !isLongPressMergeActive else { return }
                    let intent = SubtitleSegmentSliceGesture.intentForChanged(
                        translation: value.translation
                    )
                    if intent == .move {
                        bodyDragMode = .move
                        bodyDragTouchOffsetX = value.startLocation.x - contentStartX
                        lastBodyMoveFrame = nil
                        bodyMoveFrameSmoother.reset(anchorFrame: block.startFrame)
                        onBeginSegmentMove()
                    }
                }
                guard bodyDragMode == .move else { return }
                let frame = bodyMoveFrameSmoother.filteredFrame(targetStartFrame(for: value))
                guard frame != lastBodyMoveFrame else { return }
                lastBodyMoveFrame = frame
                let previewFrame = onUpdateSegmentMove(frame)
                if usesLiveMovePreview {
                    resetBodyMoveVisualOffset()
                } else {
                    updateBodyMoveVisualOffset(targetStartFrame: previewFrame)
                }
            }
            .onEnded { value in
                defer {
                    bodyDragMode = nil
                    lastBodyMoveFrame = nil
                    bodyDragTouchOffsetX = nil
                    bodyMoveFrameSmoother.reset()
                    resetBodyMoveVisualOffset()
                }
                guard !isInteractionLocked, !block.segment.isGap, !isTextEditing else { return }
                guard bodyDragMode == .move else { return }
                onFinishSegmentMove(bodyMoveFrameSmoother.filteredFrame(targetStartFrame(for: value)))
            }
    }

    private var segmentLongPressMergeGesture: some Gesture {
        LongPressGesture(
            minimumDuration: SubtitleSegmentLongPressMergeGesturePolicy.activationDuration,
            maximumDistance: SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)))
            .onChanged { value in
                guard !isInteractionLocked, allowsLongPressMerge, !block.segment.isGap, !isTextEditing else { return }
                switch value {
                case .first(true):
                    beginLongPressMergeIfNeeded()
                case .second(true, let dragValue):
                    beginLongPressMergeIfNeeded(
                        touchLocationX: dragValue?.startLocation.x
                    )
                    guard let dragValue else { return }
                    let targetFrame = longPressTargetStartFrame(for: dragValue)
                    guard shouldDispatchLongPressMergeUpdate(
                        translationX: dragValue.translation.width,
                        targetFrame: targetFrame
                    ) else {
                        return
                    }
                    recordLongPressMergeUpdate(
                        translationX: dragValue.translation.width,
                        targetFrame: targetFrame
                    )
                    onUpdateLongPressMerge(dragValue.translation.width, targetFrame)
                default:
                    break
                }
            }
            .onEnded { value in
                defer {
                    isLongPressMergeActive = false
                    resetLongPressMergeUpdateTracking()
                }
                guard !isInteractionLocked, allowsLongPressMerge, !block.segment.isGap, !isTextEditing else {
                    onCancelLongPressMerge()
                    return
                }
                switch value {
                case .second(true, let dragValue):
                    if let dragValue {
                        onFinishLongPressMerge(dragValue.translation.width, longPressTargetStartFrame(for: dragValue))
                    } else {
                        onCancelLongPressMerge()
                    }
                default:
                    onCancelLongPressMerge()
                }
            }
    }

    private func beginLongPressMergeIfNeeded(touchLocationX: CGFloat? = nil) {
        guard !isLongPressMergeActive else { return }
        isLongPressMergeActive = true
        if let touchLocationX {
            longPressTouchOffsetX = touchLocationX - contentStartX
        }
        resetLongPressMergeUpdateTracking()
        onBeginLongPressMerge()
    }

    private func primeTouchSelectionIfNeeded() {
        guard TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
            isGap: block.segment.isGap,
            isTextEditing: isTextEditing,
            isSelected: isSelected,
            didPrimeCurrentTouch: didPrimeTouchSelection
        ) else { return }
        didPrimeTouchSelection = true
        onTouchSelectSegment(block.segment.id)
    }

    private func longPressTargetStartFrame(for value: DragGesture.Value) -> Int {
        let touchOffset = longPressTouchOffsetX ?? (value.startLocation.x - contentStartX)
        return SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: value.location.x,
            touchOffsetX: touchOffset,
            durationFrames: blockDurationFrames,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    private func shouldDispatchLongPressMergeUpdate(
        translationX: CGFloat,
        targetFrame: Int?
    ) -> Bool {
        let direction = SubtitleSegmentLongPressMergeGesturePolicy.direction(for: translationX)
        return targetFrame != lastLongPressUpdateFrame || direction != lastLongPressUpdateDirection
    }

    private func recordLongPressMergeUpdate(
        translationX: CGFloat,
        targetFrame: Int?
    ) {
        lastLongPressUpdateFrame = targetFrame
        lastLongPressUpdateDirection = SubtitleSegmentLongPressMergeGesturePolicy.direction(for: translationX)
    }

    private func resetLongPressMergeUpdateTracking() {
        lastLongPressUpdateFrame = nil
        lastLongPressUpdateDirection = nil
        longPressTouchOffsetX = nil
    }

    private func targetStartFrame(for value: DragGesture.Value) -> Int {
        SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: value.location.x,
            touchOffsetX: bodyDragTouchOffsetX ?? (value.startLocation.x - contentStartX),
            durationFrames: blockDurationFrames,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    private func updateBodyMoveVisualOffset(targetStartFrame: Int) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            bodyMoveVisualOffsetX = SubtitleSegmentDragPreviewPolicy.visualOffsetX(
                originalStartFrame: block.startFrame,
                targetStartFrame: targetStartFrame,
                totalFrames: totalFrames,
                contentWidth: contentWidth
            )
        }
    }

    private func resetBodyMoveVisualOffset() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            bodyMoveVisualOffsetX = 0
        }
    }

}

private enum SegmentBodyDragMode {
    case move
}

struct SilencePlayheadInlineArrowView: View {
    let draft: SilencePlayheadAddDraftState
    let xPosition: CGFloat
    let restingY: CGFloat
    let contentWidth: CGFloat
    let onCancel: () -> Void
    let onAdd: (SilencePlayheadAddDirection) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)

            inlineArrow(direction: .previous)
                .position(
                    x: SilencePlayheadInlineArrowPresentation.centerX(
                        playheadX: xPosition,
                        direction: .previous,
                        contentWidth: contentWidth
                    ),
                    y: restingY
                )

            inlineArrow(direction: .next)
                .position(
                    x: SilencePlayheadInlineArrowPresentation.centerX(
                        playheadX: xPosition,
                        direction: .next,
                        contentWidth: contentWidth
                    ),
                    y: restingY
                )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppUIStrings.silencePlayheadAddTitle)
        .accessibilityIdentifier("popup.silence_playhead_add")
    }

    private func inlineArrow(direction: SilencePlayheadAddDirection) -> some View {
        let isEnabled = draft.subtitleSegment(direction: direction) != nil
        let edge: SubtitleBoundaryEdge = direction == .previous ? .start : .end
        let label = direction == .previous
            ? AppUIStrings.silencePlayheadPreviousTitle
            : AppUIStrings.silencePlayheadNextTitle
        let identifier = direction == .previous
            ? "button.silence_playhead_add.previous"
            : "button.silence_playhead_add.next"

        return Button {
            onAdd(direction)
        } label: {
            SubtitleBoundaryArrowShape(edge: edge)
                .fill(Color(red: 1.0, green: 0.04, blue: 0.66).opacity(isEnabled ? 0.98 : 0.24))
                .overlay(
                    SubtitleBoundaryArrowShape(edge: edge)
                        .stroke(Color.black.opacity(0.94), lineWidth: 1.2)
                )
                .frame(
                    width: SilencePlayheadInlineArrowPresentation.arrowWidth,
                    height: SilencePlayheadInlineArrowPresentation.arrowHeight
                )
                .frame(
                    width: SilencePlayheadInlineArrowPresentation.touchTargetSize,
                    height: SilencePlayheadInlineArrowPresentation.touchTargetSize
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}







struct SubtitleBoundaryArrowLayout: Equatable, Sendable {
    let inset: CGFloat
    let stackOffset: CGFloat
    let stackShift: CGFloat
}

struct SubtitleBoundaryArrowTouchLayout: Equatable, Sendable {
    let touchTargetCenterY: CGFloat
    let touchTargetHeight: CGFloat
    let visualOffsetY: CGFloat
}

struct SegmentTimelineBlockChromeLayout: Equatable {
    let width: CGFloat
    let visualX: CGFloat
    let visualWidth: CGFloat
    let arrowInset: CGFloat
    let arrowStackOffset: CGFloat
    let arrowStackShift: CGFloat
}

enum SegmentTimelineBlockChromeLayoutPolicy {
    static func resolve(
        startX: CGFloat,
        endX: CGFloat,
        arrowWidth: CGFloat,
        diamondSize: CGFloat
    ) -> SegmentTimelineBlockChromeLayout {
        let width = max(2, endX - startX)
        let horizontalInset = segmentVisualInset(width: width, diamondSize: diamondSize)
        let arrowLayout = SubtitleBoundaryArrowLayoutPolicy.resolve(
            width: width,
            arrowWidth: arrowWidth
        )
        return SegmentTimelineBlockChromeLayout(
            width: width,
            visualX: startX + horizontalInset,
            visualWidth: max(2, width - horizontalInset * 2),
            arrowInset: arrowLayout.inset,
            arrowStackOffset: arrowLayout.stackOffset,
            arrowStackShift: arrowLayout.stackShift
        )
    }

    private static func segmentVisualInset(width: CGFloat, diamondSize: CGFloat) -> CGFloat {
        0
    }
}

enum SubtitleBoundaryArrowLayoutPolicy {
    static func resolve(width: CGFloat, arrowWidth: CGFloat) -> SubtitleBoundaryArrowLayout {
        let inset = min(
            BoundaryHandleInteractionTuning.arrowInteriorInset,
            max(0, width / 2 - arrowWidth / 2)
        )
        let stacks = width < (arrowWidth * 1.9) + BoundaryHandleInteractionTuning.arrowStackShiftX * 2
        return SubtitleBoundaryArrowLayout(
            inset: inset,
            stackOffset: stacks ? BoundaryHandleInteractionTuning.arrowStackOffset : 0,
            stackShift: stacks ? BoundaryHandleInteractionTuning.arrowStackShiftX : 0
        )
    }
}

enum SubtitleBoundaryArrowTouchLayoutPolicy {
    static func resolve(
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        visualCenterY: CGFloat,
        isStacked: Bool
    ) -> SubtitleBoundaryArrowTouchLayout {
        guard isStacked else {
            return SubtitleBoundaryArrowTouchLayout(
                touchTargetCenterY: visualCenterY,
                touchTargetHeight: BoundaryHandleInteractionTuning.touchTargetSize,
                visualOffsetY: 0
            )
        }

        let halfHeight = max(
            SubtitleBoundaryArrowMetrics.visibleHeight,
            segmentBlockHeight / 2
        )
        let touchTargetCenterY = visualCenterY < segmentCenterY
            ? segmentCenterY - segmentBlockHeight / 4
            : segmentCenterY + segmentBlockHeight / 4
        return SubtitleBoundaryArrowTouchLayout(
            touchTargetCenterY: touchTargetCenterY,
            touchTargetHeight: halfHeight,
            visualOffsetY: visualCenterY - touchTargetCenterY
        )
    }
}



