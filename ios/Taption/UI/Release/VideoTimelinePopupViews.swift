import SwiftUI
import Combine

struct VideoInfoDetailPopupView: View {
    let videoState: VideoPresentationState
    let onDismiss: () -> Void
    let onToggleAdminMode: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    @State private var inputSequence: [Int] = []
    @State private var isActivationAlertPresented = false
    @State private var cardFrame: CGRect = .zero

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())

                VStack(alignment: .leading, spacing: 10) {
                Text(uiText(AppUIStrings.videoInfoTitle))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(videoState.videoInfoDetailSections) { section in
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(uiText(section.title))
                                        .font(.system(size: 11, weight: .semibold))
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
                }
                .padding(12)
                .frame(maxWidth: 620, alignment: .leading)
                .background(editorInterfaceSettings.palette.popupBackground)
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.popupBorder.opacity(0.6), lineWidth: 1))
                .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 10)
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
            .simultaneousGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onEnded { value in
                        let translation = value.translation
                        let distance = sqrt(translation.width * translation.width + translation.height * translation.height)
                        let isInsideCard = cardFrame.contains(value.startLocation)

                        guard distance < 10 else {
                            if !isInsideCard {
                                onDismiss()
                            }
                            return
                        }

                        let x = value.location.x
                        let y = value.location.y
                        let w = geometry.size.width
                        let h = geometry.size.height

                        let quadrant: Int
                        if x < w / 2 {
                            if y < h / 2 {
                                quadrant = 1
                            } else {
                                quadrant = 3
                            }
                        } else {
                            if y < h / 2 {
                                quadrant = 2
                            } else {
                                quadrant = 4
                            }
                        }

                        handleQuadrantTap(quadrant, isInsideCard: isInsideCard)
                    }
            )
            .alert(isAdminModeActive ? "Release Mode Activation" : "Admin Mode Activation", isPresented: $isActivationAlertPresented) {
                Button("OK") {
                    onToggleAdminMode()
                    onDismiss()
                }
            } message: {
                Text(isAdminModeActive ? "Release Mode has been activated." : "Admin Mode has been activated.")
            }
        }
        .ignoresSafeArea()
    }

    private var isAdminModeActive: Bool {
        AppEnvironment.adminModeOverride ?? false
    }

    private func handleQuadrantTap(_ quadrant: Int, isInsideCard: Bool) {
        guard AppEnvironment.current.supportsInternalBuildControls else {
            if !isInsideCard { onDismiss() }
            return
        }
        let target = [1, 4, 4, 3, 2, 4, 1, 2, 2]
        let nextIndex = inputSequence.count
        if nextIndex < target.count && target[nextIndex] == quadrant {
            inputSequence.append(quadrant)
            if inputSequence.count == target.count {
                isActivationAlertPresented = true
                inputSequence.removeAll()
            }
        } else {
            if quadrant == target[0] {
                inputSequence = [quadrant]
            } else {
                inputSequence.removeAll()
                if !isInsideCard {
                    onDismiss()
                }
            }
        }
    }


    private func videoInfoCell(_ row: VideoInfoDetailRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(uiText(row.title))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .lineLimit(1)

            Text(uiText(row.value))
                .font(.system(size: 12, weight: .bold, design: valueFontDesign(for: row)))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.92))
                .lineLimit(allowsWrappedValue(for: row) ? 2 : 1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("label.video.info.\(row.id)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func valueFontDesign(for row: VideoInfoDetailRow) -> Font.Design {
        ["file", "camera", "codec", "audio", "audio_format", "hdr"].contains(row.id) ? .default : .monospaced
    }

    private func allowsWrappedValue(for row: VideoInfoDetailRow) -> Bool {
        // 삭제 금지: video info values should wrap to two lines at most so the popup stays compact.
        true
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VideoFrameJumpPopupView: View {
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
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture {
                    onCancel(draft.originalFrame)
                }

            VStack(alignment: .leading, spacing: 14) {
                Text(AppUIStrings.frameJumpTitle)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.white)

                Text(AppUIStrings.frameJumpRangeTitle(draft.frameRangeText))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.62))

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
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.92))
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
                    Button(AppUIStrings.frameJumpOKTitle) {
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
            .background(Color.black.opacity(0.96))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.cyan.opacity(0.34), lineWidth: 1))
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
    let draft: VideoFrameJumpDraftState

    var body: some View {
        let displayText = draft.frameText.isEmpty
            ? AppUIStrings.frameJumpInputPlaceholder
            : draft.frameText
        let foreground = draft.frameText.isEmpty
            ? Color.white.opacity(0.42)
            : Color.white
        let background = draft.isPrimedForReplacement
            ? Color.cyan.opacity(0.18)
            : Color.white.opacity(0.045)
        let strokeColor = draft.isPrimedForReplacement
            ? Color.cyan.opacity(0.9)
            : Color.cyan.opacity(0.42)

        return Text(displayText)
            .font(.system(size: 24, weight: .bold, design: .monospaced))
            .foregroundStyle(foreground)
            .frame(width: 168, height: 44)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(strokeColor, lineWidth: 1)
            )
            .accessibilityLabel(AppUIStrings.frameJumpTitle)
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
    let title: String
    let accessibilityID: String
    var compactLabel = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: compactLabel ? 13 : 20, weight: .bold, design: compactLabel ? .default : .monospaced))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Color.white.opacity(0.05))
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }
}

struct RepeatingFrameStepButton: View {
    let title: String
    let delta: Int
    let onStep: (Int) -> Void

    @State private var repeatTimer: Timer?
    @State private var isPressed = false

    var body: some View {
        Text(title)
            .font(.system(size: 18, weight: .heavy, design: .monospaced))
            .foregroundStyle(Color.white)
            .frame(width: 46, height: 44)
            .background(Color.white.opacity(isPressed ? 0.12 : 0.045))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.22), lineWidth: 1))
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
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(accented ? Color.black : Color.white.opacity(0.92))
            .frame(width: 82, height: 36)
            .background(accented ? Color.cyan.opacity(configuration.isPressed ? 0.72 : 0.92) : Color.white.opacity(configuration.isPressed ? 0.12 : 0.04))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(accented ? 0.08 : 0.22), lineWidth: 1))
    }
}
