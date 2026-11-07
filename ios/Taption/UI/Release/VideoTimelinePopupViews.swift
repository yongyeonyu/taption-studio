import SwiftUI
import Combine
import Foundation
import TaptionCoreEngine

/// Height budget for the 영상 정보 card's scrolling detail list.
///
/// Owner (build 37, iPhone): the popup "does not show the codec". It does own a
/// Video Codec row — it was simply unreachable. The list is laid out two cells
/// per line, so on a compact phone column nearly every value wraps to two lines
/// and the 영상 파일 + 재생 시간 sections alone fill a fixed 280pt viewport; the
/// 영상 트랙 section holding 비디오 코덱 sat below the fold with no affordance
/// saying more existed. The pad's wide columns keep those same rows single-line,
/// which is why the identical card read correctly there.
nonisolated enum VideoInfoDetailPopupLayoutPolicy {
    /// Unchanged iPad/regular-width budget.
    static let regularMaximumScrollHeight: CGFloat = 280
    static let compactMaximumScrollHeight: CGFloat = 560
    static let compactAvailableHeightFraction: CGFloat = 0.62
    /// UXD015H T14: 10 pt floor (the shared compact/micro step) for labels and
    /// the 11 pt caption step for values; nothing in the card is below 10 pt.
    static let innerMetadataFontSize = TaptionTypographyMetrics.compactPreviewFontSize
    static let innerValueFontSize = TaptionTypographyMetrics.metadataFontSize

    static func scrollMaximumHeight(
        availableHeight: CGFloat,
        isCompactWidth: Bool
    ) -> CGFloat {
        guard isCompactWidth else { return regularMaximumScrollHeight }
        guard availableHeight.isFinite, availableHeight > 0 else {
            return regularMaximumScrollHeight
        }
        return max(
            regularMaximumScrollHeight,
            min(availableHeight * compactAvailableHeightFraction, compactMaximumScrollHeight)
        )
    }
}

struct VideoInfoDetailPopupView: View {
    /// Stable `ui_popup_lifecycle` name of the 영상 정보 card.
    static let popupKind = "video_info"

    let videoState: VideoPresentationState
    let nleTimelineClips: [AISSProjectMappedClip]
    /// Sources to read metadata from, already paired with the runtime asset the
    /// editor resolved. Built by the model because only it holds the per-clip
    /// runtime assets a Photos-backed source needs, and asked for once on
    /// appear so the editor never pays for it per render.
    let resolveSourceReferences: () -> [VideoInfoUsedSourceReference]
    let keyboardHeight: CGFloat
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var cardFrame: CGRect = .zero
    /// Identity of THIS presentation. The card owns its own structural branch in
    /// the editor's popup layer, so the state is created when it comes on screen
    /// and destroyed when it leaves — which makes it the pairing key for the
    /// ledger's `presented`/`dismissed` rows.
    @State private var presentationToken = UUID().uuidString
    /// Per-source metadata, loaded while the card is on screen. A single-source
    /// timeline requests it too: a reopened project reaches the popup with no
    /// metadata at all, and this read is what fills its rows.
    @StateObject private var sourceMetadataStore = VideoInfoSourceMetadataStore()

    var body: some View {
        GeometryReader { proxy in
            let detailScrollMaximumHeight = VideoInfoDetailPopupLayoutPolicy.scrollMaximumHeight(
                availableHeight: proxy.size.height,
                isCompactWidth: horizontalSizeClass == .compact
            )
            ZStack {
                editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())

                VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                    Text(uiText(AppUIStrings.videoInfoTitle))
                        .taptionPopupTextStyle(
                            .title,
                            palette: editorInterfaceSettings.palette
                        )

                    ScrollView {
                        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                            ForEach(videoInfoSections) { section in
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(uiText(section.title))
                                        .font(.system(
                                            size: VideoInfoDetailPopupLayoutPolicy.innerMetadataFontSize,
                                            weight: .semibold
                                        ))
                                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                                        .padding(.bottom, TaptionDesignMetrics.microSpacing)
                                    VStack(spacing: 0) {
                                        ForEach(Array(stride(from: 0, to: section.rows.count, by: 2)), id: \.self) { rowIndex in
                                            HStack(alignment: .top, spacing: 18) {
                                                videoInfoCell(section.rows[rowIndex])
                                                if rowIndex + 1 < section.rows.count {
                                                    videoInfoCell(section.rows[rowIndex + 1])
                                                } else {
                                                    Spacer(minLength: 0)
                                                        .frame(maxWidth: .infinity)
                                                }
                                            }
                                            .padding(.vertical, TaptionDesignMetrics.microSpacing)
                                            .overlay(alignment: .bottom) {
                                                Rectangle()
                                                    .fill(editorInterfaceSettings.palette.divider.opacity(rowIndex + 2 >= section.rows.count ? 0 : 1))
                                                    .frame(height: 1)
                                            }
                                        }
                                    }
                                }
                                .padding(.bottom, TaptionDesignMetrics.tightSpacing)
                            }
                        }
                    }
                    .frame(maxHeight: detailScrollMaximumHeight)
                    .background(
                        editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
                    )
                }
                .padding(TaptionPopupMetrics.contentPadding)
                // IPHNUX1107: a full-width bottom sheet on iPhone.
                .frame(maxWidth: UIDevice.current.userInterfaceIdiom == .phone ? .infinity : 620, alignment: .leading)
                .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("popup.video.info")
                .padding(.horizontal, UIDevice.current.userInterfaceIdiom == .phone ? 0 : TaptionPopupMetrics.contentPadding)
                .taptionPhoneSheetPlacement(
                    isActive: UIDevice.current.userInterfaceIdiom == .phone,
                    palette: editorInterfaceSettings.palette,
                    onDismiss: onDismiss
                )
                .background(
                    GeometryReader { cardGeom in
                        Color.clear
                            .onAppear {
                                cardFrame = cardGeom.frame(in: .global)
                            }
                            .onChange(of: cardGeom.frame(in: .global)) { _, newValue in
                                cardFrame = newValue
                            }
                    }
                )
            }
            .contentShape(Rectangle())
            // Tap/drag anywhere outside the info card dismisses the popup. This
            // used to be fused into the admin activation gesture (a hidden
            // quadrant tap sequence); the backdoor is gone, the dismiss stays.
            .simultaneousGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onEnded { value in
                        guard !cardFrame.contains(value.startLocation) else { return }
                        onDismiss()
                    }
            )
        }
        .ignoresSafeArea()
        .onAppear {
            UIPopupLifecycleLedger.shared.recordPresented(
                popupKind: Self.popupKind,
                presentationToken: presentationToken,
                keyboardHeight: keyboardHeight
            )
            sourceMetadataStore.load(
                resolveSourceReferences(),
                reconciliationSnapshot: { [videoState, nleTimelineClips] entries in
                    videoState.videoInfoDiagnosticSnapshot(
                        for: nleTimelineClips,
                        sourceMetadata: entries
                    )
                }
            )
        }
        .onDisappear {
            sourceMetadataStore.cancelPendingLoads()
            UIPopupLifecycleLedger.shared.recordDismissed(
                popupKind: Self.popupKind,
                presentationToken: presentationToken,
                keyboardHeight: keyboardHeight
            )
        }
    }

    private var videoInfoSections: [VideoInfoDetailSection] {
        videoState.multiclipVideoInfoDetailSections(
            for: nleTimelineClips,
            sourceMetadata: sourceMetadataStore.entries
        )
    }

    private func videoInfoCell(_ row: VideoInfoDetailRow) -> some View {
        // Owner (build 38): the 비디오 코덱 row carried a leading filled-video SF
        // Symbol no other row had. Text only now — every cell is title + value.
        HStack(alignment: .top, spacing: TaptionDesignMetrics.microSpacing) {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                Text(uiText(row.title))
                    .font(.system(
                        size: VideoInfoDetailPopupLayoutPolicy.innerMetadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .lineLimit(1)

                Text(uiText(row.value))
                    .font(.system(
                        size: VideoInfoDetailPopupLayoutPolicy.innerValueFontSize,
                        weight: .medium,
                        design: valueFontDesign(for: row)
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.92))
                    .lineLimit(allowsWrappedValue() ? 2 : 1)
                    .minimumScaleFactor(0.72)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("label.video.info.\(row.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func valueFontDesign(for row: VideoInfoDetailRow) -> Font.Design {
        ["file", "camera", "codec", "audio", "audio_format", "hdr"].contains(row.id) ? .default : .monospaced
    }

    private func allowsWrappedValue() -> Bool {
        // 삭제 금지: video info values should wrap to two lines at most so the popup stays compact.
        true
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VideoFrameJumpPopupView: View {
    /// Stable `ui_popup_lifecycle` name of the 프레임 이동 card.
    static let popupKind = "video_frame_jump"

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var draft: VideoFrameJumpDraftState
    /// Frame the current trackpad drag started from. Present only for the life
    /// of one drag, so the mapping always measures from where the finger landed.
    @State private var trackpadDragAnchorFrame: Int?

    /// Which presentation-scoped gate owns the pad right now. The popup routes
    /// its trackpad inputs only while this is `.videoFrameJump`.
    var trackpadPresentation: TouchWidgetTrackpadPresentation = .videoFrameJump
    /// Measured software-keyboard height, carried only so the ledger's
    /// `presented`/`dismissed` rows can be correlated with
    /// `keyboard_visibility_changed`.
    var keyboardHeight: CGFloat = 0
    let onPreview: (Int) -> Void
    /// Rolls the preview back and dismisses. Carries the presentation token of
    /// the popup that asked so the editor can reject a stale callback if another
    /// action resolved this presentation first.
    let onCancel: (Int, UUID) -> Void
    let onCommit: (Int) -> Void

    init(
        draft: VideoFrameJumpDraftState,
        trackpadPresentation: TouchWidgetTrackpadPresentation = .videoFrameJump,
        keyboardHeight: CGFloat = 0,
        onPreview: @escaping (Int) -> Void,
        onCancel: @escaping (Int, UUID) -> Void,
        onCommit: @escaping (Int) -> Void
    ) {
        _draft = State(initialValue: draft)
        self.trackpadPresentation = trackpadPresentation
        self.keyboardHeight = keyboardHeight
        self.onPreview = onPreview
        self.onCancel = onCancel
        self.onCommit = onCommit
    }

    var body: some View {
        ZStack {
            // Owner (build 36): the popup must be trackpad-drivable while it is
            // up. Its modal layer already owns every touch outside the popup
            // body — including the touch widget — so the gate routes them here
            // instead of adding a second live input owner behind a modal
            // presentation. The shipped `TimelineTrackpadView` contracts are
            // untouched.
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .gesture(trackpadFrameDragGesture)
                .onTapGesture(count: 1) { cancelFromTrackpadRoute() }

            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                Text(appUILocalization.text(AppUIStrings.frameJumpTitle))
                    .taptionPopupTextStyle(
                        .title,
                        palette: editorInterfaceSettings.palette
                    )

                Text(AppUIStrings.frameJumpRangeTitle(draft.frameRangeText))
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))

                HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                    RepeatingFrameStepButton(title: "<", delta: -1) { delta in
                        mutateDraft { draft in
                            draft.step(delta)
                        }
                    }
                    FrameJumpValueDisplayView(draft: draft)

                    RepeatingFrameStepButton(title: ">", delta: 1) { delta in
                        mutateDraft { draft in
                            draft.step(delta)
                        }
                    }
                }

                Text("\(draft.timeText) | F \(draft.displayFrame) / \(draft.totalFrames)")
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.92))
                    .accessibilityIdentifier("label.video.frame_jump_preview")

                FrameJumpNumericPadView(
                    onDigit: { digit in
                        mutateDraft { $0.enterDigit(digit) }
                    },
                    onClear: {
                        mutateDraft { $0.clear() }
                    },
                    onDelete: {
                        mutateDraft { $0.backspace() }
                    }
                )

                HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                    Spacer()
                    Button(appUILocalization.text(AppUIStrings.frameJumpOKTitle)) {
                        if let frame = draft.committedFrame {
                            onCommit(frame)
                        }
                    }
                    .buttonStyle(FrameJumpActionButtonStyle(accented: true))
                    .disabled(!draft.canCommit)
                    .accessibilityIdentifier("button.video.frame_jump.ok")
                }
            }
            .padding(TaptionPopupMetrics.contentPadding)
            .frame(width: TaptionPopupMetrics.compactCardWidth)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.video.frame_jump")
        }
        .onAppear {
            UIPopupLifecycleLedger.shared.recordPresented(
                popupKind: Self.popupKind,
                presentationToken: draft.presentationToken.uuidString,
                keyboardHeight: keyboardHeight
            )
        }
        .onDisappear {
            // The draft's own presentation token already identifies exactly one
            // 프레임 이동 presentation (it survives every digit/step mutation and
            // is re-minted per request), so it is the ledger's pairing key too.
            UIPopupLifecycleLedger.shared.recordDismissed(
                popupKind: Self.popupKind,
                presentationToken: draft.presentationToken.uuidString,
                keyboardHeight: keyboardHeight
            )
        }
    }

    private func mutateDraft(_ mutation: (inout VideoFrameJumpDraftState) -> Void) {
        let previousFrame = draft.committedFrame
        mutation(&draft)
        guard let previewFrame = draft.committedFrame,
              previewFrame != previousFrame else {
            return
        }
        onPreview(previewFrame)
    }

    // MARK: - Trackpad routing (owner build 36)

    /// Small travel is still a tap. Below this the tap gestures stay intact and
    /// the mapping is a no-op anyway, because one frame costs a full
    /// `pointsPerFrameStep` detent.
    private static let trackpadDragActivationDistance: CGFloat = 10

    private var trackpadFrameDragGesture: some Gesture {
        DragGesture(minimumDistance: Self.trackpadDragActivationDistance)
            .onChanged { value in
                routeTrackpadDrag(translationX: value.translation.width, finished: false)
            }
            .onEnded { value in
                routeTrackpadDrag(translationX: value.translation.width, finished: true)
            }
    }

    /// Publishes the dragged frame for one input sample through the popup's own
    /// step mutation — the same path `<` / `>` run, with the same clamp and the
    /// same live preview. Transient draft state only: nothing here commits, so
    /// the explicit 확인 action stays the single applied move.
    private func routeTrackpadDrag(translationX: CGFloat, finished: Bool) {
        guard VideoFrameJumpTrackpadRoutingPolicy.routesDragToFrameJumpValue(
            presentation: trackpadPresentation
        ) else {
            trackpadDragAnchorFrame = nil
            return
        }
        let anchorFrame = trackpadDragAnchorFrame ?? draft.displayFrame
        if trackpadDragAnchorFrame == nil {
            trackpadDragAnchorFrame = anchorFrame
        }
        // The same signed transform the pad's precise scrub and the 자막 분할
        // handle use, so the direction-inversion setting reaches this number
        // unchanged; equal widths keep it a pure sign, with no second scaling.
        let signedTranslationX = TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: translationX,
            touchWidth: 1,
            viewportWidth: 1,
            isInverted: editorInterfaceSettings.invertsTrackpadDirection
        )
        if let targetFrame = VideoFrameJumpTrackpadRoutingPolicy.targetFrame(
            anchorFrame: anchorFrame,
            translationX: signedTranslationX,
            totalFrames: draft.totalFrames
        ), targetFrame != draft.displayFrame {
            let stepDelta = targetFrame - draft.displayFrame
            mutateDraft { $0.step(stepDelta) }
        }
        if finished {
            trackpadDragAnchorFrame = nil
        }
    }

    /// One outside tap immediately rolls the preview back and dismisses. The
    /// scrim owns the touch, so the same tap never activates the editor below.
    /// Presentation identity still lets the editor reject a stale dismissal
    /// if another action resolved this popup first.
    private func cancelFromTrackpadRoute() {
        guard VideoFrameJumpTrackpadRoutingPolicy.routesTapToFrameJumpCancel(
            presentation: trackpadPresentation
        ) else {
            return
        }
        onCancel(draft.originalFrame, draft.presentationToken)
    }
}

struct FrameJumpValueDisplayView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let draft: VideoFrameJumpDraftState

    var body: some View {
        let displayText = draft.frameText.isEmpty
            ? appUILocalization.text(AppUIStrings.frameJumpInputPlaceholder)
            : draft.frameText
        let foreground = draft.frameText.isEmpty
            ? editorInterfaceSettings.palette.chromeInk(0.42)
            : editorInterfaceSettings.palette.chromeInk(1)
        let background = draft.isPrimedForReplacement
            ? editorInterfaceSettings.palette.accentPrimary.opacity(0.18)
            : editorInterfaceSettings.palette.chromeWash(0.045)
        let strokeColor = draft.isPrimedForReplacement
            ? editorInterfaceSettings.palette.accentPrimary.opacity(0.9)
            : editorInterfaceSettings.palette.accentPrimary.opacity(0.42)

        return Text(displayText)
            .font(.system(
                size: TaptionTypographyMetrics.screenTitleFontSize,
                weight: .semibold,
                design: .monospaced
            ))
            .foregroundStyle(foreground)
            .frame(minWidth: 168, maxWidth: .infinity)
            .frame(height: 44)
            .background(background)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(strokeColor, lineWidth: 1)
            )
            .accessibilityLabel(appUILocalization.text(AppUIStrings.frameJumpTitle))
            .accessibilityValue(displayText)
            .accessibilityIdentifier("label.video.frame_jump_input")
    }
}

struct FrameJumpNumericPadView: View {
    let onDigit: (Int) -> Void
    let onClear: () -> Void
    let onDelete: () -> Void

    private let rows = [
        [7, 8, 9],
        [4, 5, 6],
        [1, 2, 3]
    ]

    var body: some View {
        VStack(spacing: TaptionPopupMetrics.rowSpacing) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                    ForEach(row, id: \.self) { digit in
                        FrameJumpNumericPadButton(
                            title: "\(digit)",
                            accessibilityID: "button.video.frame_jump.digit.\(digit)",
                            action: {
                                onDigit(digit)
                            }
                        )
                    }
                }
            }

            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                FrameJumpNumericPadButton(
                    title: AppUIStrings.frameJumpClearTitle,
                    accessibilityID: "button.video.frame_jump.clear",
                    compactLabel: true,
                    action: onClear
                )
                FrameJumpNumericPadButton(
                    title: "0",
                    accessibilityID: "button.video.frame_jump.digit.0",
                    action: {
                        onDigit(0)
                    }
                )
                FrameJumpNumericPadButton(
                    title: "⌫",
                    accessibilityID: "button.video.frame_jump.delete",
                    action: onDelete
                )
            }
        }
    }
}

struct FrameJumpNumericPadButton: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    let title: String
    let accessibilityID: String
    var compactLabel = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: compactLabel ? 13 : 20, weight: .bold, design: compactLabel ? .default : .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(editorInterfaceSettings.palette.chromeWash(0.05))
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                    .stroke(
                        editorInterfaceSettings.palette.chromeOutline(0.18),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }
}

struct RepeatingFrameStepButton: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    let title: String
    let delta: Int
    let onStep: (Int) -> Void

    @State private var repeatTimer: Timer?
    @State private var isPressed = false

    var body: some View {
        Text(title)
            .font(.system(
                size: TaptionPopupMetrics.iconSlotWidth,
                weight: .semibold,
                design: .monospaced
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
            .frame(width: 46, height: 44)
            .background(editorInterfaceSettings.palette.chromeWash(isPressed ? 0.12 : 0.045))
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                .stroke(
                    editorInterfaceSettings.palette.chromeOutline(0.22),
                    lineWidth: 1
                )
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        beginRepeatIfNeeded()
                    }
                    .onEnded { _ in
                        endRepeat()
                    }
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(title)
            .accessibilityIdentifier(delta < 0 ? "button.video.frame_jump.decrement" : "button.video.frame_jump.increment")
            .onDisappear(perform: endRepeat)
    }

    private func beginRepeatIfNeeded() {
        guard !isPressed else { return }
        isPressed = true
        onStep(delta)
        repeatTimer?.invalidate()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.075, repeats: true) { _ in
            onStep(delta)
        }
    }

    private func endRepeat() {
        isPressed = false
        repeatTimer?.invalidate()
        repeatTimer = nil
    }
}

struct FrameJumpActionButtonStyle: ButtonStyle {
    var accented = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TaptionButtonFamily.touchWidgetAction.metrics.font())
            .foregroundStyle(accented ? EditorChromePalette.runtimeMirror.accentOnPrimary : EditorChromePalette.runtimeMirror.chromeInk(0.92))
            .frame(
                width: 82,
                height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight
            )
            // A ButtonStyle is not a View, so @Environment is never populated here;
            // the accent has to come from the process-wide theme mirror.
            .background(
                accented
                    ? EditorAccentThemeRuntime.currentTheme.darkAccent
                        .opacity(configuration.isPressed ? 0.72 : 0.92)
                    : EditorChromePalette.runtimeMirror.chromeWash(configuration.isPressed ? 0.12 : 0.04)
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                .stroke(
                    EditorChromePalette.runtimeMirror.chromeOutline(
                        accented ? 0.08 : 0.22
                    ),
                    lineWidth: 1
                )
            )
            // Owner (build 38) button audit: same family, same finger target as
            // the split/merge grid actions.
            .taptionButtonFamilyHitTarget(.touchWidgetAction)
    }
}
