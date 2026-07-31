import SwiftUI
import Combine

struct VideoInfoDetailPopupView: View {
    let videoState: VideoPresentationState
    let nleTimelineClips: [AISSProjectMappedClip]
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    @State private var cardFrame: CGRect = .zero

    var body: some View {
        GeometryReader { _ in
            ZStack {
                editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())

                VStack(alignment: .leading, spacing: 10) {
                    Text(uiText(AppUIStrings.videoInfoTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(videoInfoSections) { section in
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(uiText(section.title))
                                        .font(.system(
                                            size: TaptionTypographyMetrics.metadataFontSize,
                                            weight: .semibold
                                        ))
                                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                                        .padding(.bottom, 4)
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
                                            .padding(.vertical, 4)
                                            .overlay(alignment: .bottom) {
                                                Rectangle()
                                                    .fill(editorInterfaceSettings.palette.divider.opacity(rowIndex + 2 >= section.rows.count ? 0 : 1))
                                                    .frame(height: 1)
                                            }
                                        }
                                    }
                                }
                                .padding(.bottom, 6)
                            }
                        }
                    }
                    .frame(maxHeight: 280)
                    .background(
                        editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
                    )
                }
                .padding(12)
                .frame(maxWidth: 620, alignment: .leading)
                .background(editorInterfaceSettings.palette.popupBackground)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                        style: .continuous
                    )
                    .stroke(
                        editorInterfaceSettings.palette.popupBorder.opacity(0.6),
                        lineWidth: 1
                    )
                )
                .shadow(
                    color: editorInterfaceSettings.palette.badgeShadow,
                    radius: TaptionDesignMetrics.popupShadowRadius,
                    x: 0,
                    y: TaptionDesignMetrics.popupShadowOffsetY
                )
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("popup.video.info")
                .padding(.horizontal, 16)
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
    }

    private var videoInfoSections: [VideoInfoDetailSection] {
        videoState.multiclipVideoInfoDetailSections(for: nleTimelineClips)
    }

    private func videoInfoCell(_ row: VideoInfoDetailRow) -> some View {
        HStack(alignment: .top, spacing: 6) {
            if let iconName = leadingIconName(for: row) {
                Image(systemName: iconName)
                    .font(.system(
                        size: TaptionTypographyMetrics.standardIconSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                    .frame(width: 14, height: 14, alignment: .center)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(row.title))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .lineLimit(1)

                Text(uiText(row.value))
                    .font(.system(
                        size: TaptionTypographyMetrics.bodyFontSize,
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

    private func leadingIconName(for row: VideoInfoDetailRow) -> String? {
        row.id == "codec" ? "video.fill" : nil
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
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var draft: VideoFrameJumpDraftState

    let onPreview: (Int) -> Void
    let onCancel: (Int) -> Void
    let onCommit: (Int) -> Void

    init(
        draft: VideoFrameJumpDraftState,
        onPreview: @escaping (Int) -> Void,
        onCancel: @escaping (Int) -> Void,
        onCommit: @escaping (Int) -> Void
    ) {
        _draft = State(initialValue: draft)
        self.onPreview = onPreview
        self.onCancel = onCancel
        self.onCommit = onCommit
    }

    var body: some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    onCancel(draft.originalFrame)
                }

            VStack(alignment: .leading, spacing: 14) {
                Text(appUILocalization.text(AppUIStrings.frameJumpTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))

                Text(AppUIStrings.frameJumpRangeTitle(draft.frameRangeText))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))

                HStack(spacing: 10) {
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

                HStack(spacing: 10) {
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
            .padding(18)
            .frame(width: 360)
            .background(editorInterfaceSettings.palette.floatingPopupSurface(replacingDark: Color.black.opacity(0.96)))
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
                .stroke(
                    editorInterfaceSettings.palette.accentPrimary.opacity(0.34),
                    lineWidth: 1
                )
            )
            .shadow(
                color: editorInterfaceSettings.palette.badgeShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.video.frame_jump")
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
            .frame(width: 168, height: 44)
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
        VStack(spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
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

            HStack(spacing: 8) {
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
                size: TaptionTypographyMetrics.standardIconSize,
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
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(accented ? EditorChromePalette.runtimeMirror.accentOnPrimary : EditorChromePalette.runtimeMirror.chromeInk(0.92))
            .frame(width: 82, height: TaptionControlMetrics.textButtonVisibleHeight)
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
    }
}
