import SwiftUI
import Combine

private struct SegmentTimelineStaticTextBody: View, Equatable {
    let text: String
    let displayLines: [String]?
    let hasUnsavedTextChange: Bool
    let hasRecognizedVoiceInputText: Bool
    let edgeInset: CGFloat
    let editorInterfaceSettings: EditorInterfaceSettings

    var body: some View {
        TimelineSubtitleSegmentTextContentView(
            text: text,
            displayLines: displayLines,
            hasUnsavedTextChange: hasUnsavedTextChange,
            hasRecognizedVoiceInputText: hasRecognizedVoiceInputText,
            edgeInset: edgeInset,
            // Fixed, never selection-dependent. This surface is painted over
            // the retained raster, which is always top-aligned at
            // `SegmentTimelineStaticTextGeometry.topInset`; deriving either
            // value from the edit session made the text pop on selection.
            isTopAligned: true,
            topInset: SegmentTimelineStaticTextGeometry.topInset
        )
        .environment(\.editorInterfaceSettings, editorInterfaceSettings)
    }
}

struct SegmentTimelineBlockView: View, Equatable {
    let block: SegmentTimelineBlock
    let accentTheme: EditorAccentTheme
    let paletteIdentity: String
    let isActive: Bool
    let isSelected: Bool
    let isTextEditing: Bool
    let isSliceDeleteActive: Bool
    let hasUnsavedTextChange: Bool
    let isLongPressSelected: Bool
    let isOverlappingSegment: Bool
    let isBoundaryDragAdjustedSegment: Bool
    let staticDisplayLines: [String]?
    let usesRetainedStaticTextLayer: Bool
    let suppressesTextForFocusLOD: Bool
    let suppressesCanonicalPixels: Bool
    let isSelectionMoveParticipant: Bool
    let isLongPressSelectionMoveParticipant: Bool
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
    let onKeyboardReturnCommit: () -> Void
    let displayWidth: CGFloat
    let textEdgeInset: CGFloat
    let contentWidth: CGFloat
    let contentStartX: CGFloat
    let contentTopY: CGFloat
    let interactionViewportOffsetX: CGFloat
    let totalFrames: Int
    let drawsCanvasChrome: Bool
    let isInteractionLocked: Bool
    let allowsBodyDrag: Bool
    let allowsSurfacePan: Bool
    let usesLiveMovePreview: Bool
    let allowsLongPressMerge: Bool
    /// The lane's `TimelineSilenceAddTouchOverlay` answers every touch inside
    /// this gap, borders included (owner 2026-08-05). While that is true this
    /// tile keeps its pixels and stands down from tap/pan/body arbitration, so
    /// one finger can never drive two owners.
    let suppressesGapTouchForLaneOverlay: Bool
    /// SOLGAP1127: this gap is the only row, so its "+" sits just after its
    /// start instead of at its centre (`SoleSilenceRowAddPolicy`).
    let isSoleSilenceRow: Bool
    let onBeginLongPressMerge: (CGFloat?) -> Void
    let onUpdateLongPressMerge: (CGFloat, Int?) -> Int?
    let onFinishLongPressMerge: (CGFloat, Int?) -> Void
    let onCancelLongPressMerge: () -> Void
    let onBeginSegmentMove: () -> Void
    let onUpdateSegmentMove: (Int, Int) -> Int
    let onFinishSegmentMove: (Int) -> Void
    let onBeginSurfacePan: (CGPoint) -> Void
    let onUpdateSurfacePan: (CGPoint, Bool) -> Void
    @State private var draftText: String
    @State var bodyDragMode: SegmentBodyDragMode?
    @State var lastBodyMoveFrame: Int?
    @State var bodyMoveVisualOffsetX: CGFloat = 0
    @State var bodyMoveAnchorStartFrame: Int?
    @State var isSurfacePanning = false
    @State var longPressMoveAnchorStartFrame: Int?
    @State var bodyMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State var isTextFocused: Bool
    @State private var hasDeferredEmptyDraft = false
    @State var pendingTextCommitTask: Task<Void, Never>?
    @State var isLongPressMergeActive = false
    @State var lastLongPressUpdateFrame: Int?
    @State var lastLongPressUpdateDirection: SubtitleSegmentSelectionActionState.Direction?
    @State var didPrimeTouchSelection = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.subtitleTypingEffect) private var subtitleTypingEffect
    private let textCommitDebounceNanoseconds: UInt64 = 180_000_000

    init(
        block: SegmentTimelineBlock,
        accentTheme: EditorAccentTheme,
        paletteIdentity: String,
        isActive: Bool,
        isSelected: Bool,
        isTextEditing: Bool,
        isSliceDeleteActive: Bool = false,
        hasUnsavedTextChange: Bool,
        isLongPressSelected: Bool,
        isOverlappingSegment: Bool,
        isBoundaryDragAdjustedSegment: Bool,
        staticDisplayLines: [String]? = nil,
        usesRetainedStaticTextLayer: Bool = false,
        suppressesTextForFocusLOD: Bool = false,
        suppressesCanonicalPixels: Bool = false,
        isSelectionMoveParticipant: Bool = false,
        isLongPressSelectionMoveParticipant: Bool = false,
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
        onKeyboardReturnCommit: @escaping () -> Void = {},
        displayWidth: CGFloat,
        textEdgeInset: CGFloat,
        contentWidth: CGFloat,
        contentStartX: CGFloat,
        contentTopY: CGFloat,
        interactionViewportOffsetX: CGFloat = 0,
        totalFrames: Int,
        drawsCanvasChrome: Bool = true,
        isInteractionLocked: Bool = false,
        allowsBodyDrag: Bool = false,
        allowsSurfacePan: Bool = false,
        usesLiveMovePreview: Bool = false,
        allowsLongPressMerge: Bool = false,
        suppressesGapTouchForLaneOverlay: Bool = false,
        isSoleSilenceRow: Bool = false,
        onBeginLongPressMerge: @escaping (CGFloat?) -> Void = { _ in },
        onUpdateLongPressMerge: @escaping (CGFloat, Int?) -> Int? = { _, _ in nil },
        onFinishLongPressMerge: @escaping (CGFloat, Int?) -> Void = { _, _ in },
        onCancelLongPressMerge: @escaping () -> Void = {},
        onBeginSegmentMove: @escaping () -> Void = {},
        onUpdateSegmentMove: @escaping (Int, Int) -> Int = { targetFrame, _ in targetFrame },
        onFinishSegmentMove: @escaping (Int) -> Void = { _ in },
        onBeginSurfacePan: @escaping (CGPoint) -> Void = { _ in },
        onUpdateSurfacePan: @escaping (CGPoint, Bool) -> Void = { _, _ in }
    ) {
        self.block = block
        self.accentTheme = accentTheme
        self.paletteIdentity = paletteIdentity
        self.isActive = isActive
        self.isSelected = isSelected
        self.isTextEditing = isTextEditing
        self.isSliceDeleteActive = isSliceDeleteActive
        self.hasUnsavedTextChange = hasUnsavedTextChange
        self.isLongPressSelected = isLongPressSelected
        self.isOverlappingSegment = isOverlappingSegment
        self.isBoundaryDragAdjustedSegment = isBoundaryDragAdjustedSegment
        self.staticDisplayLines = staticDisplayLines
        self.usesRetainedStaticTextLayer = usesRetainedStaticTextLayer
        self.suppressesTextForFocusLOD = suppressesTextForFocusLOD
        self.suppressesCanonicalPixels = suppressesCanonicalPixels
        self.isSelectionMoveParticipant = isSelectionMoveParticipant
        self.isLongPressSelectionMoveParticipant = isLongPressSelectionMoveParticipant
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
        self.onKeyboardReturnCommit = onKeyboardReturnCommit
        self.displayWidth = displayWidth
        self.textEdgeInset = textEdgeInset
        self.contentWidth = contentWidth
        self.contentStartX = contentStartX
        self.contentTopY = contentTopY
        self.interactionViewportOffsetX = interactionViewportOffsetX
        self.totalFrames = totalFrames
        self.drawsCanvasChrome = drawsCanvasChrome
        self.isInteractionLocked = isInteractionLocked
        self.allowsBodyDrag = allowsBodyDrag
        self.allowsSurfacePan = allowsSurfacePan
        self.usesLiveMovePreview = usesLiveMovePreview
        self.allowsLongPressMerge = allowsLongPressMerge
        self.suppressesGapTouchForLaneOverlay = suppressesGapTouchForLaneOverlay
        self.isSoleSilenceRow = isSoleSilenceRow
        self.onBeginLongPressMerge = onBeginLongPressMerge
        self.onUpdateLongPressMerge = onUpdateLongPressMerge
        self.onFinishLongPressMerge = onFinishLongPressMerge
        self.onCancelLongPressMerge = onCancelLongPressMerge
        self.onBeginSegmentMove = onBeginSegmentMove
        self.onUpdateSegmentMove = onUpdateSegmentMove
        self.onFinishSegmentMove = onFinishSegmentMove
        self.onBeginSurfacePan = onBeginSurfacePan
        self.onUpdateSurfacePan = onUpdateSurfacePan
        _draftText = State(initialValue: block.segment.text)
        _isTextFocused = State(
            initialValue: isTextEditing && !suppressesTextFocusAcquisition
        )
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.block == rhs.block &&
            lhs.accentTheme == rhs.accentTheme &&
            lhs.paletteIdentity == rhs.paletteIdentity &&
            lhs.isActive == rhs.isActive &&
            lhs.isSelected == rhs.isSelected &&
            lhs.isTextEditing == rhs.isTextEditing &&
            lhs.isSliceDeleteActive == rhs.isSliceDeleteActive &&
            lhs.hasUnsavedTextChange == rhs.hasUnsavedTextChange &&
            lhs.isLongPressSelected == rhs.isLongPressSelected &&
            lhs.isOverlappingSegment == rhs.isOverlappingSegment &&
            lhs.isBoundaryDragAdjustedSegment == rhs.isBoundaryDragAdjustedSegment &&
            lhs.staticDisplayLines == rhs.staticDisplayLines &&
            lhs.usesRetainedStaticTextLayer == rhs.usesRetainedStaticTextLayer &&
            lhs.suppressesTextForFocusLOD == rhs.suppressesTextForFocusLOD &&
            lhs.suppressesCanonicalPixels == rhs.suppressesCanonicalPixels &&
            lhs.isSelectionMoveParticipant == rhs.isSelectionMoveParticipant &&
            lhs.isLongPressSelectionMoveParticipant == rhs.isLongPressSelectionMoveParticipant &&
            lhs.activeEditingSegmentID == rhs.activeEditingSegmentID &&
            lhs.focusedEditingSegmentID == rhs.focusedEditingSegmentID &&
            ObjectIdentifier(lhs.keyboardNavigationController) == ObjectIdentifier(rhs.keyboardNavigationController) &&
            lhs.suppressesTextFocusAcquisition == rhs.suppressesTextFocusAcquisition &&
            lhs.displayWidth == rhs.displayWidth &&
            lhs.textEdgeInset == rhs.textEdgeInset &&
            lhs.contentWidth == rhs.contentWidth &&
            lhs.contentStartX == rhs.contentStartX &&
            lhs.contentTopY == rhs.contentTopY &&
            lhs.interactionViewportOffsetX == rhs.interactionViewportOffsetX &&
            lhs.totalFrames == rhs.totalFrames &&
            lhs.drawsCanvasChrome == rhs.drawsCanvasChrome &&
            lhs.isInteractionLocked == rhs.isInteractionLocked &&
            lhs.allowsBodyDrag == rhs.allowsBodyDrag &&
            lhs.allowsSurfacePan == rhs.allowsSurfacePan &&
            lhs.usesLiveMovePreview == rhs.usesLiveMovePreview &&
            lhs.allowsLongPressMerge == rhs.allowsLongPressMerge &&
            lhs.suppressesGapTouchForLaneOverlay == rhs.suppressesGapTouchForLaneOverlay &&
            lhs.isSoleSilenceRow == rhs.isSoleSilenceRow
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        Group {
            if block.segment.isGap {
                let segment = block.segment
                let silenceAccessibilityIdentifier = "tile.silence_segment.\(segment.index)"
                ZStack {
                    if drawsCanvasChrome {
                        (isActive ? editorInterfaceSettings.palette.selectedGapFill : editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.56))
                    } else if coversRetainedTextForEditingSession {
                        editorInterfaceSettings.palette.panelBackground
                        editorInterfaceSettings.palette.selectedGapFill
                    } else {
                        Color.clear
                    }

                    if isTextEditing {
                        timelineTextBody(segment: segment, edgeInset: blockEdgeInset)
                    } else {
                        if allowsBodyDrag {
                            Group {
                                if usesRetainedStaticTextLayer {
                                    Color.clear
                                } else {
                                    Text("+")
                                        .font(
                                            .system(
                                                size: TimelineSilenceAddGlyphCuePolicy.glyphPointSize,
                                                weight: TimelineSilenceAddGlyphCuePolicy
                                                    .weight(isActive: isActive).fontWeight
                                            )
                                        )
                                        .foregroundStyle(
                                            (isActive
                                                ? editorInterfaceSettings.palette
                                                    .timelineSilenceAddAccent
                                                : editorInterfaceSettings.palette
                                                    .timelineSilenceAddInactiveAccent)
                                                .opacity(0.92)
                                        )
                                }
                            }
                                .soleSilenceRowGlyphPlacement(isSoleSilenceRow)
                                .allowsHitTesting(false)
                        } else {
                            Button {
                                onAddSubtitleFromSilenceSegment(block.segment)
                            } label: {
                                Group {
                                    if usesRetainedStaticTextLayer {
                                        Color.clear
                                    } else {
                                        Text("+")
                                            .font(
                                                .system(
                                                    size: TimelineSilenceAddGlyphCuePolicy.glyphPointSize,
                                                    weight: TimelineSilenceAddGlyphCuePolicy
                                                        .weight(isActive: isActive).fontWeight
                                                )
                                            )
                                            .foregroundStyle(
                                                (isActive
                                                    ? editorInterfaceSettings.palette
                                                        .timelineSilenceAddAccent
                                                    : editorInterfaceSettings.palette
                                                        .timelineSilenceAddInactiveAccent)
                                                    .opacity(0.92)
                                            )
                                    }
                                }
                                    .soleSilenceRowGlyphPlacement(isSoleSilenceRow)
                            }
                            .buttonStyle(.plain)
                            // This full-tile button adds from ANY gap pixel. It
                            // is the fallback for the states the lane overlay
                            // does not answer; while the overlay is answering,
                            // only the centred "+" may add.
                            .allowsHitTesting(!suppressesGapTouchForLaneOverlay)
                        }
                    }
                }
                // Owner 2026-08-05: a gap has exactly one interaction — a tap
                // on its "+" — and the lane overlay owns it. Every gesture here
                // is therefore withheld while that overlay is answering, which
                // is also what keeps a border press from starting anything.
                .highPriorityGesture(
                    segmentSurfacePanGesture,
                    including: allowsSurfacePan
                        && !isTextEditing
                        && !suppressesGapTouchForLaneOverlay ? .all : .none
                )
                .simultaneousGesture(
                    segmentBodyGesture,
                    including: isTextEditing
                        || suppressesGapTouchForLaneOverlay ? .none : .all
                )
                .simultaneousGesture(
                    segmentLongPressMergeGesture,
                    including: SubtitleSegmentLongPressMergeGesturePolicy.isEnabled && allowsLongPressMerge && !isTextEditing && !suppressesGapTouchForLaneOverlay ? .all : .none
                )
                .overlay(segmentChromeOverlay)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    appUILocalization.text("Silence segment")
                )
                .accessibilityValue(segmentAccessibilityValue)
                .accessibilityIdentifier(silenceAccessibilityIdentifier)
                .highPriorityGesture(
                    gapSingleTapGesture,
                    including: isTextEditing
                        || suppressesGapTouchForLaneOverlay ? .none : .all
                )
                .offset(x: bodyMoveVisualOffsetX)
                .compositingGroup()
            } else {
                let segment = block.segment
                ZStack {
                    if drawsCanvasChrome {
                        (isActive ? editorInterfaceSettings.palette.selectedSubtitleSegmentFill : editorInterfaceSettings.palette.inactiveSegmentFill)
                    } else if coversRetainedTextForEditingSession {
                        // IMPORTANT!! The retained GPU page can still contain
                        // this segment's pre-edit raster while the active input
                        // lives in either the subtitle editor or timeline.
                        // Cover the complete tile first, then draw exactly one
                        // top-aligned editing-session text surface.
                        editorInterfaceSettings.palette.panelBackground
                        editorInterfaceSettings.palette.selectedSubtitleSegmentFill
                    } else {
                        Color.clear
                    }
                    timelineTextBody(segment: segment, edgeInset: blockEdgeInset)
                }
                // The retained reorder packet is the only visible owner for
                // every affected segment. Keep this transparent SwiftUI body
                // mounted so hit-testing and any active text-input identity do
                // not churn while A/B/C are rearranged.
                .simultaneousGesture(segmentBodyGesture, including: isTextEditing ? .none : .all)
                .overlay(segmentChromeOverlay)
                // `segmentChromeOverlay` carries the canonical boundary
                // strokes and arrows. It must be hidden with the body while a
                // retained reorder packet owns this segment's replacement
                // pixels; applying opacity before the overlay left the source
                // border visible underneath the moving replacement.
                .opacity(suppressesCanonicalPixels ? 0 : 1)
                .contentShape(Rectangle())
                .accessibilityElement(children: .contain)
                .accessibilityLabel(
                    appUILocalization.text("Subtitle segment")
                )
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
                        // IMPORTANT: this recognizer is the sole real-subtitle
                        // long-press/move and pan-arbitration owner. Do not also
                        // mount the legacy SwiftUI long-press or surface-pan
                        // gestures: they bypass UIKit's failure requirements
                        // and can finish/cancel one physical release twice.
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
                                // Owner (07-18, KEYBOARD_INPUT_SCENES.md):
                                // entry is pencil/F2-only. A double tap
                                // retargets an ACTIVE session; without one it
                                // selects, exactly like a single tap.
                                if shouldTransferEditingSessionOnSingleTap {
                                    onBeginTextEditing(segment.id)
                                } else {
                                    onSelectSegment(segment.id, nil)
                                }
                            },
                            onLongPressBegan: { startX in
                                guard allowsLongPressMerge else { return }
                                beginLongPressMergeIfNeeded(
                                    dragScreenX:
                                        contentStartX
                                        + startX
                                )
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
                            },
                            onPanBegan: allowsSurfacePan ? { localX in
                                isSurfacePanning = true
                                onBeginSurfacePan(surfacePanLocation(localX: localX))
                            } : nil,
                            onPanChanged: allowsSurfacePan ? { localX in
                                guard isSurfacePanning else { return }
                                onUpdateSurfacePan(surfacePanLocation(localX: localX), false)
                            } : nil,
                            onPanEnded: allowsSurfacePan ? { localX in
                                guard isSurfacePanning else { return }
                                onUpdateSurfacePan(surfacePanLocation(localX: localX), true)
                                isSurfacePanning = false
                            } : nil
                        )
                        .allowsHitTesting(true)
                    }
                }
                // JAM1125A01: typewriter icon on a segment with the typing
                // effect; above the tap recognizer so its tap opens the
                // settings instead of selecting the segment.
                .overlay(alignment: .topLeading) {
                    if !suppressesCanonicalPixels,
                       SubtitleTypingEffectTimelineBadgeMetrics.showsBadge(
                           hasTypingEffect: subtitleTypingEffect.contains(segment.id),
                           blockWidth: blockDisplayWidth
                       ) {
                        SubtitleTypingEffectTimelineBadge(
                            segmentID: segment.id,
                            isInteractive: !isInteractionLocked && !isTextEditing
                        )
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
                guard !suppressesTextFocusAcquisition else {
                    return
                }
                DispatchQueue.main.async {
                    isTextFocused = true
                }
            } else {
                flushPendingTextCommit()
                isTextFocused = false
            }
        }
        .onChange(of: block.segment.text) { oldValue, newValue in
            // Split/merge may replace the model text while this tile still
            // carries the previous focus flag for the popup teardown frame.
            // Preserve only a genuinely uncommitted local draft; otherwise
            // adopt the committed text immediately instead of waiting for the
            // next selection/gesture invalidation.
            let hasUncommittedLocalDraft = isTextFocused && draftText != oldValue
            if !hasUncommittedLocalDraft, draftText != newValue {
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
            guard !suppressesTextFocusAcquisition else { return }
            DispatchQueue.main.async {
                isTextFocused = true
            }
        }
        .onChange(of: suppressesTextFocusAcquisition) { _, suppresses in
            if suppresses {
                if isTextFocused {
                    isTextFocused = false
                }
                return
            }
            guard isTextEditing else {
                return
            }
            DispatchQueue.main.async {
                isTextFocused = true
            }
        }
        .onChange(of: focusedEditingSegmentID) { _, focusedID in
            guard focusedID == block.segment.id,
                  isTextEditing,
                  !suppressesTextFocusAcquisition else {
                return
            }
            DispatchQueue.main.async {
                isTextFocused = true
            }
        }
        .onDisappear {
            flushPendingTextCommit()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionCommitPendingSubtitleTextEdits
            )
        ) { _ in
            flushPendingTextCommit()
        }
    }

    @ViewBuilder
    private var segmentChromeOverlay: some View {
        // The retained vector node normally owns this outline. During an
        // editing session, however, this tile deliberately paints an opaque
        // cover over that node so stale text cannot show through. The cover
        // must therefore own the matching outline as well; its SwiftUI
        // diamonds are mounted above this tile and stay in front during drag.
        if drawsCanvasChrome || coversRetainedTextForEditingSession {
            if isSliceDeleteActive {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        editorInterfaceSettings.palette.timingEditAccent,
                        lineWidth: SubtitleSegmentVisualContract
                            .emphasizedSegmentOutlineWidth
                    )
            } else {
                let overlapBorderOpacity: CGFloat = isSelected ? 1.0 : 0.5
                let overlayColor: Color = if isOverlappingSegment {
                editorInterfaceSettings.palette.destructiveAccent.opacity(overlapBorderOpacity)
            } else if isBoundaryDragAdjustedSegment {
                editorInterfaceSettings.palette.accentAlert.opacity(0.95)
            } else if block.segment.isGap {
                isActive
                    ? editorInterfaceSettings.palette.selectedSubtitleSegmentStroke
                    : editorInterfaceSettings.palette.gapStroke
            } else {
                isActive ? editorInterfaceSettings.palette.selectedSubtitleSegmentStroke : editorInterfaceSettings.palette.inactiveSegmentStroke
            }
            let overlayLineWidth = SubtitleSegmentVisualContract
                .segmentOutlineWidth(
                    isEmphasized: isOverlappingSegment
                        || isBoundaryDragAdjustedSegment
                        || isActive
                )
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
    }

    var blockDisplayWidth: CGFloat {
        max(
            1,
            TimelineFrameXTransform(
                contentWidth: contentWidth,
                totalFrames: totalFrames
            ).contentDelta(forFrameDelta: blockDurationFrames)
        )
    }

    var blockDurationFrames: Int {
        max(1, block.endFrame - block.startFrame)
    }

    private var blockEdgeInset: CGFloat { textEdgeInset }

    private var isEditingSessionTarget: Bool {
        TimelineSubtitleSegmentTextPresentationPolicy.isEditingSessionTarget(
            activeEditingSegmentID: activeEditingSegmentID,
            segmentID: block.segment.id
        )
    }

    private var coversRetainedTextForEditingSession: Bool {
        isTextEditing || isEditingSessionTarget
    }

    private var usesAggressivePhoneSegmentSimplification: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && blockDisplayWidth < 88
    }

    private var shouldRenderTimelineText: Bool {
        // Text focus-LOD (#6, dark-flagged): fill-only outside the focus
        // window; editing always keeps its text input alive.
        if suppressesTextForFocusLOD && !isTextEditing {
            return false
        }
        return TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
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
                        textAlignment: .left,
                        accessibilityIdentifier: "field.subtitle_timeline_text.\(segment.index)",
                        keyboardNavigationController: keyboardNavigationController,
                        keyboardNavigationMode: .timeline,
                        keyboardNavigationSegmentID: segment.id,
                        textInputSurface: .timelineBlock,
                        editEntryCorrelationID: PencilEditEntryDiagnostics
                            .correlationID(for: segment.id),
                        onTextChanged: { newValue in
                            scheduleTextCommit(for: newValue)
                        },
                        onReturnWithoutShift: {
                            // Flush before hardware Enter ends the edit session.
                            flushPendingTextCommit()
                            onKeyboardReturnCommit()
                        },
                        onMoveUp: {
                            keyboardNavigationController.onMoveUp?()
                        },
                        onMoveDown: {
                            keyboardNavigationController.onMoveDown?()
                        },
                        onEscapePressed: onKeyboardEscapePressed,
                        onFocusRequested: {
                            onBeginTextEditing(segment.id)
                        },
                        allowsFocusAcquisition: !suppressesTextFocusAcquisition,
                        keepsKeyboardLocked: false
                    )
                        .onAppear {
                            PencilEditEntryDiagnostics.recordEditingRowMounted(
                                segmentID: segment.id,
                                surface: "timeline",
                                accessibilityID:
                                    "field.subtitle_timeline_text.\(segment.index)"
                            )
                        }
                        .frame(
                            minHeight: 22,
                            maxHeight: EditorTextScaleMetrics.timelineTextInputMaxHeight(for: editorInterfaceSettings)
                        )
                        .padding(.horizontal, edgeInset)
                        .padding(.top, 3)
                        .accessibilityLabel(
                            appUILocalization.text("Subtitle segment text")
                        )
                        .accessibilityIdentifier("field.subtitle_timeline_text.\(segment.index)")
                } else if TimelineSubtitleSegmentTextPresentationPolicy
                    .usesRetainedStaticTextLayer(
                        requested: usesRetainedStaticTextLayer,
                        isEditingSessionTarget: isEditingSessionTarget
                    ) {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityHidden(true)
                } else {
                    SegmentTimelineStaticTextBody(
                        text: segment.text,
                        displayLines: staticDisplayLines,
                        hasUnsavedTextChange: hasUnsavedTextChange,
                        hasRecognizedVoiceInputText: hasRecognizedVoiceInputText,
                        edgeInset: edgeInset,
                        editorInterfaceSettings: editorInterfaceSettings
                    )
                    .equatable()
                }
            }
            // Fixed alignment. The static text surface already expands to the
            // full block, so this only positions the text input, which is
            // top-anchored in every state. Flipping it with the edit session
            // moved the text when a segment was merely selected.
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: .topLeading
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

    private func scheduleTextCommit(for newValue: String) {
        pendingTextCommitTask?.cancel()
        // Select-all + replacement may leave the draft empty for longer
        // than the debounce. Only a flush should close an empty draft.
        hasDeferredEmptyDraft = SubtitleSegment.isVacant(newValue)
        guard !hasDeferredEmptyDraft else {
            pendingTextCommitTask = nil
            return
        }
        pendingTextCommitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: textCommitDebounceNanoseconds)
            guard !Task.isCancelled, draftText == newValue else { return }
            pendingTextCommitTask = nil
            onEditText(block.segment.id, newValue)
        }
    }

    private func flushPendingTextCommit() {
        // A row owns a writable draft only while it is the logical editor, has
        // focus, or has scheduled a commit from an actual text change. Zoom or
        // retained-surface remounts also call onDisappear for ordinary rows;
        // those rows must never publish their stale local @State back into the
        // subtitle model (the pencil-entry blank-text regression).
        let ownsWritableDraft = isTextEditing
            || isTextFocused
            || pendingTextCommitTask != nil
            || hasDeferredEmptyDraft
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = nil
        hasDeferredEmptyDraft = false
        defer {
            if ownsWritableDraft {
                NotificationCenter.default.post(name: .taptionWordCorrectionEditCommitted, object: block.segment.id)
            }
        }
        guard ownsWritableDraft,
              draftText != block.segment.text else { return }
        onEditText(block.segment.id, draftText)
    }

    private var segmentAccessibilityValue: String {
        TimelineSubtitleSegmentTouchSelectionPolicy.accessibilityValue(
            isSelected: isSelected,
            text: block.segment.text
        )
    }

    private func surfacePanLocation(localX: CGFloat) -> CGPoint {
        CGPoint(
            x: contentStartX + localX,
            y: contentTopY + EditorTextScaleMetrics.timelineSegmentBlockHeight(
                for: editorInterfaceSettings
            ) / 2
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
        // While an edit session exists, every real subtitle block is an edit
        // target. This includes the logically active block when its UITextView
        // is temporarily unfocused after playback or a scrub; treating that
        // tap as selection-only leaves the caret on the stale responder.
        activeEditingSegmentID != nil && !block.segment.isGap
    }

}

private extension View {
    /// SOLGAP1127: centred "+" for every gap except the sole whole-timeline
    /// gap, whose "+" sits `SoleSilenceRowAddPolicy.leadingGlyphCenterOffset`
    /// after its start, matching the lane's hit target and the retained layer.
    @ViewBuilder
    func soleSilenceRowGlyphPlacement(_ isSoleSilenceRow: Bool) -> some View {
        if isSoleSilenceRow {
            let glyphWidth = TimelineSubtitleSegmentTouchSelectionPolicy
                .gapAddHitTargetPreferredWidth
            self
                .frame(width: glyphWidth)
                .padding(
                    .leading,
                    max(0, SoleSilenceRowAddPolicy.leadingGlyphCenterOffset - glyphWidth / 2)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            self.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
