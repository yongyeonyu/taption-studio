import SwiftUI
import Combine

nonisolated enum TimelineTextFocusRequestPolicy {
    static func shouldRequestTextFocus(
        isTextEditing: Bool,
        suppressesTextFocusAcquisition: Bool,
        isTextFocused: Bool,
        isRequestPending: Bool
    ) -> Bool {
        isTextEditing
            && !suppressesTextFocusAcquisition
            && !isTextFocused
            && !isRequestPending
    }
}

struct SegmentTimelineBlockView: View {
    let block: SegmentTimelineBlock
    let isActive: Bool
    let isSelected: Bool
    let isTextEditing: Bool
    let isSliceDeleteActive: Bool
    let hasUnsavedTextChange: Bool
    let isLongPressSelected: Bool
    let isOverlappingSegment: Bool
    let isBoundaryDragAdjustedSegment: Bool
    let onTouchSelectSegment: (UUID) -> Void
    let onSelectSegment: (UUID, Int?) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let activeEditingSegmentID: UUID?
    let focusedEditingSegmentID: UUID?
    let keyboardNavigationController: EditorTextInputNavigationController
    let suppressesTextFocusAcquisition: Bool
    let onDismissEditingTouch: () -> Void
    let onBeginTextEditing: (UUID) -> Void
    let onEditText: (UUID, String) -> Void
    let onTextFocusChanged: (UUID, Bool) -> Void
    let onKeyboardEscapePressed: () -> Void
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
    let allowsSurfacePan: Bool
    let usesLiveMovePreview: Bool
    let allowsLongPressMerge: Bool
    let onBeginLongPressMerge: () -> Void
    let onUpdateLongPressMerge: (CGFloat, Int?) -> Int?
    let onFinishLongPressMerge: (CGFloat, Int?) -> Void
    let onCancelLongPressMerge: () -> Void
    let onBeginSegmentMove: () -> Void
    let onUpdateSegmentMove: (Int, Int) -> Int
    let onFinishSegmentMove: (Int) -> Void
    let onBeginSurfacePan: (CGPoint) -> Void
    let onUpdateSurfacePan: (CGPoint, Bool) -> Void
    let onAssignNextSpeaker: () -> Void
    @State private var draftText: String
    @State var bodyDragMode: SegmentBodyDragMode?
    @State var lastBodyMoveFrame: Int?
    @State var bodyMoveVisualOffsetX: CGFloat = 0
    @State var bodyMoveAnchorStartFrame: Int?
    @State var isSurfacePanning = false
    @State var longPressMoveAnchorStartFrame: Int?
    @State var bodyMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State var isTextFocused: Bool
    @State private var isTextFocusRequestPending = false
    @State var pendingTextCommitTask: Task<Void, Never>?
    @State var isLongPressMergeActive = false
    @State var lastLongPressUpdateFrame: Int?
    @State var lastLongPressUpdateDirection: SubtitleSegmentSelectionActionState.Direction?
    @State var didPrimeTouchSelection = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    private let textCommitDebounceNanoseconds: UInt64 = 180_000_000

    init(
        block: SegmentTimelineBlock,
        isActive: Bool,
        isSelected: Bool,
        isTextEditing: Bool,
        isSliceDeleteActive: Bool = false,
        hasUnsavedTextChange: Bool,
        isLongPressSelected: Bool,
        isOverlappingSegment: Bool,
        isBoundaryDragAdjustedSegment: Bool,
        onTouchSelectSegment: @escaping (UUID) -> Void,
        onSelectSegment: @escaping (UUID, Int?) -> Void,
        onAddSubtitleFromSilenceSegment: @escaping (SubtitleSegment) -> Void,
        activeEditingSegmentID: UUID?,
        focusedEditingSegmentID: UUID? = nil,
        keyboardNavigationController: EditorTextInputNavigationController,
        suppressesTextFocusAcquisition: Bool = false,
        onDismissEditingTouch: @escaping () -> Void,
        onBeginTextEditing: @escaping (UUID) -> Void,
        onEditText: @escaping (UUID, String) -> Void,
        onTextFocusChanged: @escaping (UUID, Bool) -> Void,
        onKeyboardEscapePressed: @escaping () -> Void = {},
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
        allowsBodyDrag: Bool = false,
        allowsSurfacePan: Bool = false,
        usesLiveMovePreview: Bool = false,
        allowsLongPressMerge: Bool = false,
        onBeginLongPressMerge: @escaping () -> Void = {},
        onUpdateLongPressMerge: @escaping (CGFloat, Int?) -> Int? = { _, _ in nil },
        onFinishLongPressMerge: @escaping (CGFloat, Int?) -> Void = { _, _ in },
        onCancelLongPressMerge: @escaping () -> Void = {},
        onBeginSegmentMove: @escaping () -> Void = {},
        onUpdateSegmentMove: @escaping (Int, Int) -> Int = { targetFrame, _ in targetFrame },
        onFinishSegmentMove: @escaping (Int) -> Void = { _ in },
        onBeginSurfacePan: @escaping (CGPoint) -> Void = { _ in },
        onUpdateSurfacePan: @escaping (CGPoint, Bool) -> Void = { _, _ in },
        onAssignNextSpeaker: @escaping () -> Void
    ) {
        self.block = block
        self.isActive = isActive
        self.isSelected = isSelected
        self.isTextEditing = isTextEditing
        self.isSliceDeleteActive = isSliceDeleteActive
        self.hasUnsavedTextChange = hasUnsavedTextChange
        self.isLongPressSelected = isLongPressSelected
        self.isOverlappingSegment = isOverlappingSegment
        self.isBoundaryDragAdjustedSegment = isBoundaryDragAdjustedSegment
        self.onTouchSelectSegment = onTouchSelectSegment
        self.onSelectSegment = onSelectSegment
        self.onAddSubtitleFromSilenceSegment = onAddSubtitleFromSilenceSegment
        self.activeEditingSegmentID = activeEditingSegmentID
        self.focusedEditingSegmentID = focusedEditingSegmentID
        self.keyboardNavigationController = keyboardNavigationController
        self.suppressesTextFocusAcquisition = suppressesTextFocusAcquisition
        self.onDismissEditingTouch = onDismissEditingTouch
        self.onBeginTextEditing = onBeginTextEditing
        self.onEditText = onEditText
        self.onTextFocusChanged = onTextFocusChanged
        self.onKeyboardEscapePressed = onKeyboardEscapePressed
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
        self.allowsSurfacePan = allowsSurfacePan
        self.usesLiveMovePreview = usesLiveMovePreview
        self.allowsLongPressMerge = allowsLongPressMerge
        self.onBeginLongPressMerge = onBeginLongPressMerge
        self.onUpdateLongPressMerge = onUpdateLongPressMerge
        self.onFinishLongPressMerge = onFinishLongPressMerge
        self.onCancelLongPressMerge = onCancelLongPressMerge
        self.onBeginSegmentMove = onBeginSegmentMove
        self.onUpdateSegmentMove = onUpdateSegmentMove
        self.onFinishSegmentMove = onFinishSegmentMove
        self.onBeginSurfacePan = onBeginSurfacePan
        self.onUpdateSurfacePan = onUpdateSurfacePan
        self.onAssignNextSpeaker = onAssignNextSpeaker
        _draftText = State(initialValue: block.segment.text)
        _isTextFocused = State(initialValue: isTextEditing)
    }

    var body: some View {
        Group {
            if block.segment.isGap {
                let segment = block.segment
                let silenceAccessibilityIdentifier = "tile.silence_segment.\(segment.index)"
                ZStack {
                    if drawsCanvasChrome {
                        (isActive ? editorInterfaceSettings.palette.selectedGapFill : editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.56))
                    } else {
                        Color.clear
                    }

                    if isTextEditing {
                        timelineTextBody(segment: segment, edgeInset: blockEdgeInset)
                    } else {
                        if allowsBodyDrag {
                            Text("+")
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .allowsHitTesting(false)
                        } else {
                            Button {
                                onAddSubtitleFromSilenceSegment(block.segment)
                            } label: {
                                Text("+")
                                    .font(.system(size: 28, weight: .light))
                                    .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    timelinePlayheadTailOverlay
                }
                .highPriorityGesture(segmentSurfacePanGesture, including: allowsSurfacePan && !isTextEditing ? .all : .none)
                .simultaneousGesture(segmentBodyGesture, including: isTextEditing ? .none : .all)
                .simultaneousGesture(
                    segmentLongPressMergeGesture,
                    including: SubtitleSegmentLongPressMergeGesturePolicy.isEnabled && allowsLongPressMerge && !isTextEditing ? .all : .none
                )
                .overlay(segmentChromeOverlay)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Silence segment")
                .accessibilityValue(segmentAccessibilityValue)
                .accessibilityIdentifier(silenceAccessibilityIdentifier)
                .highPriorityGesture(gapSingleTapGesture, including: isTextEditing ? .none : .all)
                .offset(x: bodyMoveVisualOffsetX)
                .compositingGroup()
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
                .highPriorityGesture(segmentSurfacePanGesture, including: allowsSurfacePan && !isTextEditing ? .all : .none)
                .simultaneousGesture(segmentBodyGesture, including: isTextEditing ? .none : .all)
                .simultaneousGesture(
                    segmentLongPressMergeGesture,
                    including: SubtitleSegmentLongPressMergeGesturePolicy.isEnabled && allowsLongPressMerge && !isTextEditing ? .all : .none
                )
                .overlay(segmentChromeOverlay)
                .contentShape(Rectangle())
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Subtitle segment")
                .accessibilityValue(segmentAccessibilityValue)
                .accessibilityIdentifier("tile.subtitle_segment.\(segment.index)")
                .accessibilityAction {
                    guard !isInteractionLocked, !isTextEditing else { return }
                    onBeginTextEditing(segment.id)
                }
                .simultaneousGesture(segmentTouchSelectionGesture, including: isTextEditing ? .none : .all)
                .simultaneousGesture(segmentDoubleTapEditingGesture, including: isTextEditing ? .none : .all)
                .overlay {
                    if !isInteractionLocked && !isTextEditing {
                        TimelineSegmentTapRecognizerOverlay(
                            onSingleTap: { xLocation in
                                // 삭제 금지: 더블클릭과 싱글클릭 간섭 방지를 위해 UIKit recognizer 사용
                                if shouldTransferEditingSessionOnSingleTap {
                                    onBeginTextEditing(segment.id)
                                } else {
                                    dismissActiveEditingIfNeeded()
                                    onSelectSegment(segment.id, tapFrame(locationX: xLocation, width: blockDisplayWidth))
                                }
                            },
                            onDoubleTap: {
                                // 삭제 금지: 더블클릭으로 텍스트 편집 진입
                                onBeginTextEditing(segment.id)
                            },
                            onLongPressBegan: { startX in
                                guard allowsLongPressMerge else { return }
                                beginLongPressMergeIfNeeded()
                            },
                            onLongPressChanged: { startX, currentX in
                                guard allowsLongPressMerge, isLongPressMergeActive else { return }
                                updateOverlayLongPressMove(startX: startX, currentX: currentX)
                            },
                            onLongPressEnded: { startX, currentX in
                                guard allowsLongPressMerge, isLongPressMergeActive else {
                                    onCancelLongPressMerge()
                                    return
                                }
                                finishOverlayLongPressMove(startX: startX, currentX: currentX)
                                isLongPressMergeActive = false
                                resetLongPressMergeUpdateTracking()
                                resetBodyMoveVisualOffset()
                            },
                            onLongPressCancelled: {
                                guard allowsLongPressMerge else { return }
                                isLongPressMergeActive = false
                                resetLongPressMergeUpdateTracking()
                                resetBodyMoveVisualOffset()
                                onCancelLongPressMerge()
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
                requestTextFocusIfNeeded()
            } else {
                flushPendingTextCommit()
                isTextFocusRequestPending = false
                isTextFocused = false
            }
        }
        .onChange(of: block.segment.text) { _, newValue in
            if !isTextFocused, draftText != newValue {
                draftText = newValue
            }
        }
        .onChange(of: isTextFocused) { _, focused in
            if !focused {
                flushPendingTextCommit()
            }
            onTextFocusChanged(block.segment.id, focused)
        }
        .onAppear {
            guard isTextEditing else { return }
            draftText = block.segment.text
            requestTextFocusIfNeeded()
        }
        .onChange(of: suppressesTextFocusAcquisition) { _, suppresses in
            guard !suppresses,
                  isTextEditing else {
                return
            }
            requestTextFocusIfNeeded()
        }
        .onChange(of: focusedEditingSegmentID) { _, focusedID in
            guard focusedID == block.segment.id,
                  isTextEditing,
                  !suppressesTextFocusAcquisition else {
                return
            }
            requestTextFocusIfNeeded()
        }
        .onDisappear {
            flushPendingTextCommit()
        }
    }

    private func requestTextFocusIfNeeded() {
        guard TimelineTextFocusRequestPolicy.shouldRequestTextFocus(
            isTextEditing: isTextEditing,
            suppressesTextFocusAcquisition: suppressesTextFocusAcquisition,
            isTextFocused: isTextFocused,
            isRequestPending: isTextFocusRequestPending
        ) else {
            return
        }
        isTextFocusRequestPending = true
        DispatchQueue.main.async {
            isTextFocusRequestPending = false
            guard TimelineTextFocusRequestPolicy.shouldRequestTextFocus(
                isTextEditing: isTextEditing,
                suppressesTextFocusAcquisition: suppressesTextFocusAcquisition,
                isTextFocused: isTextFocused,
                isRequestPending: false
            ) else {
                return
            }
            isTextFocused = true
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
            if isSliceDeleteActive {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(Color(red: 1.0, green: 0.1, blue: 0.78), lineWidth: 2)
            } else {
                let overlapBorderOpacity: CGFloat = isSelected ? 1.0 : 0.5
                let overlayColor: Color = if isOverlappingSegment {
                Color.red.opacity(overlapBorderOpacity)
            } else if isBoundaryDragAdjustedSegment {
                (
                    editorInterfaceSettings.whiteModeEnabled
                        ? editorInterfaceSettings.palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            } else if block.segment.isGap {
                isActive
                    ? editorInterfaceSettings.palette.selectedGapStroke
                    : editorInterfaceSettings.palette.gapStroke
            } else {
                isActive ? editorInterfaceSettings.palette.accentPrimaryStroke : editorInterfaceSettings.palette.inactiveSegmentStroke
            }
            let overlayLineWidth: CGFloat = if isOverlappingSegment || isBoundaryDragAdjustedSegment {
                2
            } else if isActive {
                2
            } else {
                1
            }
            if isBoundaryDragAdjustedSegment {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        overlayColor,
                        style: StrokeStyle(
                            lineWidth: overlayLineWidth,
                            dash: SegmentTimelineChromeStyle.boundaryAdjustedDashPattern,
                            dashPhase: 0
                        )
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(overlayColor, lineWidth: overlayLineWidth)
            }
            }
        }
    }

    @ViewBuilder
    var gapTapRecognizerOverlay: some View {
        if !isInteractionLocked && !isTextEditing && !allowsBodyDrag {
            TimelineSegmentTapRecognizerOverlay(
                onSingleTap: handleGapSingleTap,
                onDoubleTap: {}
            )
            .allowsHitTesting(true)
        }
    }

    var blockDisplayWidth: CGFloat {
        max(1, CGFloat(blockDurationFrames) / CGFloat(max(totalFrames, 1)) * contentWidth)
    }

    var blockDurationFrames: Int {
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

    func tapFrame(locationX: CGFloat, width: CGFloat) -> Int {
        let boundedX = min(max(locationX, 0), max(width, 1))
        let frameSpan = max(1, block.endFrame - block.startFrame)
        let offsetFrame = Int((boundedX / max(width, 1) * CGFloat(frameSpan)).rounded())
        let frame = block.startFrame + offsetFrame
        let upperPlayableFrame = max(block.startFrame, block.endFrame - 1)
        return min(max(frame, block.startFrame), upperPlayableFrame)
    }

    func handleGapSingleTap(_ xLocation: CGFloat) {
        if shouldTransferEditingSessionOnSingleTap {
            onBeginTextEditing(block.segment.id)
            return
        }
        if TimelineSubtitleSegmentTouchSelectionPolicy.shouldTreatGapTapAsAddSubtitle(
            locationX: xLocation,
            blockWidth: blockDisplayWidth
        ) {
            onAddSubtitleFromSilenceSegment(block.segment)
        } else {
            dismissActiveEditingIfNeeded()
            onSelectSegment(
                block.segment.id,
                tapFrame(locationX: xLocation, width: blockDisplayWidth)
            )
        }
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
                        },
                        onMoveUp: {
                            keyboardNavigationController.onMoveUp?()
                        },
                        onMoveDown: {
                            keyboardNavigationController.onMoveDown?()
                        },
                        onEscapePressed: onKeyboardEscapePressed,
                        allowsFocusAcquisition: !suppressesTextFocusAcquisition,
                        keepsKeyboardLocked: false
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
                )
                .frame(width: subtitleTrackTailPixelWidth, height: segmentBlockHeightForTimeline)
                .position(
                    x: pixelAlignedSubtitleTrackTailX(localX),
                    y: segmentBlockHeightForTimeline / 2
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var segmentBlockHeightForTimeline: CGFloat {
        EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
    }

    private var subtitleTrackTailPixelWidth: CGFloat {
        1 / max(1, displayScale)
    }

    private func pixelAlignedSubtitleTrackTailX(_ localX: CGFloat) -> CGFloat {
        let scale = max(1, displayScale)
        let clampedX = min(max(0, localX), displayWidth)
        return round(clampedX * scale) / scale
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

    func dismissActiveEditingIfNeeded() {
        guard let activeEditingSegmentID,
              activeEditingSegmentID != block.segment.id else {
            return
        }
        onDismissEditingTouch()
    }

    var shouldTransferEditingSessionOnSingleTap: Bool {
        guard let activeEditingSegmentID else { return false }
        return activeEditingSegmentID != block.segment.id
    }

}
