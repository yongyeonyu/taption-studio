import SwiftUI

struct WaveformVADRunPopupView: View {
    let settings: EditorInterfaceSettings
    let loadState: WaveformSpeechRegionLoadState
    let hasExistingClipSplits: Bool
    let onApplyAndStart: (EditorInterfaceSettings, Bool) -> Void
    let onOpenAdvanced: (EditorInterfaceSettings) -> Void
    let onStartClipAnalysis: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var draftEnabled: Bool
    @State private var draftSelectionMode: WaveformVADSelectionMode
    @State private var draftPresetLevel: Int
    @State private var draftStartFresh: Bool

    init(
        settings: EditorInterfaceSettings,
        loadState: WaveformSpeechRegionLoadState,
        hasExistingClipSplits: Bool = false,
        onApplyAndStart: @escaping (EditorInterfaceSettings, Bool) -> Void,
        onOpenAdvanced: @escaping (EditorInterfaceSettings) -> Void,
        onStartClipAnalysis: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void
    ) {
        let normalized = settings.normalized
        self.settings = normalized
        self.loadState = loadState
        self.hasExistingClipSplits = hasExistingClipSplits
        self.onApplyAndStart = onApplyAndStart
        self.onOpenAdvanced = onOpenAdvanced
        self.onStartClipAnalysis = onStartClipAnalysis
        self.onDismiss = onDismiss
        _draftEnabled = State(initialValue: normalized.waveformVADEnabled)
        _draftSelectionMode = State(initialValue: normalized.waveformVADSelectionMode)
        _draftPresetLevel = State(initialValue: normalized.waveformVADPresetLevel)
        // Default to "start fresh" when the timeline is already split, so a re-run
        // re-detects from scratch (owner intent) rather than silently no-op.
        _draftStartFresh = State(initialValue: hasExistingClipSplits)
    }

    private var isLoading: Bool {
        if case .loading = loadState {
            return true
        }
        return false
    }

    private var canApplyAndStart: Bool {
        draftEnabled && !isLoading
    }

    private var appliedSettings: EditorInterfaceSettings {
        var copy = settings
        copy.waveformVADEnabled = draftEnabled
        copy.waveformVADSelectionMode = draftSelectionMode
        copy.waveformVADPresetLevel = draftPresetLevel
        return copy.normalized
    }

    var body: some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 12) {
                header
                toggleRow
                if hasExistingClipSplits {
                    freshRow
                }
                presetRow
                modeRow
                clipAnalysisRow
                footer
            }
            .padding(14)
            .frame(width: 390)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1))
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 22, x: 0, y: 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.waveform_vad_run")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(uiText(AppUIStrings.settingsWaveformVADTitle))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Text(uiText(AppUIStrings.settingsWaveformVADDetail))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var toggleRow: some View {
        HStack(spacing: 10) {
            Text(uiText(AppUIStrings.settingsWaveformVADTitle))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer(minLength: 8)
            Button {
                draftEnabled.toggle()
            } label: {
                ZStack {
                    Capsule()
                        .fill(
                            draftEnabled
                                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                : editorInterfaceSettings.palette.subtleControlFill
                        )
                        .frame(width: 44, height: 24)
                    Circle()
                        .fill(
                            draftEnabled
                                ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                                : editorInterfaceSettings.palette.primaryText
                        )
                        .frame(width: 18, height: 18)
                        .offset(x: draftEnabled ? 9 : -9)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(uiText(AppUIStrings.settingsWaveformVADTitle))
            .accessibilityValue(draftEnabled ? "on" : "off")
            .accessibilityIdentifier("toggle.waveform_vad_run.enabled")
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var freshRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("새로 시작 (전체 초기화)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(draftStartFresh
                    ? "기존 컷 분할을 초기화하고 처음부터 다시 검출합니다."
                    : "기존 컷 분할을 유지하고 새 경계만 추가합니다.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                draftStartFresh.toggle()
            } label: {
                ZStack {
                    Capsule()
                        .fill(
                            draftStartFresh
                                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                : editorInterfaceSettings.palette.subtleControlFill
                        )
                        .frame(width: 44, height: 24)
                    Circle()
                        .fill(
                            draftStartFresh
                                ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                                : editorInterfaceSettings.palette.primaryText
                        )
                        .frame(width: 18, height: 18)
                        .offset(x: draftStartFresh ? 9 : -9)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("새로 시작")
            .accessibilityValue(draftStartFresh ? "on" : "off")
            .accessibilityIdentifier("toggle.waveform_vad_run.start_fresh")
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.settingsWaveformVADPresetTitle))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.settingsWaveformVADPresetDetail))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
            Spacer(minLength: 8)
            stepButton(
                title: "-",
                accessibilityID: "button.waveform_vad_run.preset.decrease",
                isEnabled: draftPresetLevel > WaveformVADSensitivitySettings.minimumPresetLevel
            ) {
                draftSelectionMode = .preset
                draftPresetLevel -= 1
            }
            Text("\(draftPresetLevel)")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(minWidth: 40, minHeight: 30)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            stepButton(
                title: "+",
                accessibilityID: "button.waveform_vad_run.preset.increase",
                isEnabled: draftPresetLevel < WaveformVADSensitivitySettings.maximumPresetLevel
            ) {
                draftSelectionMode = .preset
                draftPresetLevel += 1
            }
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var modeRow: some View {
        HStack(spacing: 8) {
            modeButton(
                title: uiText(AppUIStrings.settingsWaveformVADPresetTitle),
                isSelected: draftSelectionMode == .preset,
                accessibilityID: "button.waveform_vad_run.mode.preset"
            ) {
                draftSelectionMode = .preset
            }
            modeButton(
                title: uiText(AppUIStrings.settingsWaveformVADCustomTitle),
                isSelected: draftSelectionMode == .custom,
                accessibilityID: "button.waveform_vad_run.mode.custom"
            ) {
                draftSelectionMode = .custom
            }
        }
    }

    /// Standalone video clip-cut analysis, separated from speech VAD (owner V1).
    /// Runs frame-precise scene-cut detection and splits the timeline at each cut,
    /// independent of the VAD toggle above.
    private var clipAnalysisRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("영상 컷 분석 (클립 분리)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text("음성 VAD와 별개로, 영상 장면 전환을 1프레임 정밀도로 찾아 클립을 나눕니다.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            footerButton(
                title: "분석 시작",
                accessibilityID: "button.waveform_vad_run.clip_analysis",
                isProminent: false,
                isEnabled: !isLoading
            ) {
                guard !isLoading else { return }
                onStartClipAnalysis()
                onDismiss()
            }
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            footerButton(
                title: uiText(AppUIStrings.settingsWaveformVADAdvancedTitle),
                accessibilityID: "button.waveform_vad_run.advanced",
                isProminent: false,
                isEnabled: true
            ) {
                onOpenAdvanced(appliedSettings)
            }
            footerButton(
                title: uiText(AppUIStrings.settingsWaveformVADApplyAndStartTitle),
                accessibilityID: "button.waveform_vad_run.apply_start",
                isProminent: true,
                isEnabled: canApplyAndStart
            ) {
                guard canApplyAndStart else { return }
                onApplyAndStart(appliedSettings, hasExistingClipSplits && draftStartFresh)
            }
        }
    }

    private func modeButton(
        title: String,
        isSelected: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(isSelected ? editorInterfaceSettings.palette.accentPrimaryStroke : editorInterfaceSettings.palette.mutedText)
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            }
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .padding(.horizontal, 10)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }

    private func stepButton(
        title: String,
        accessibilityID: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(width: 32, height: 30)
                .background(
                    isEnabled
                        ? editorInterfaceSettings.palette.subtleControlFill
                        : editorInterfaceSettings.palette.subtleControlFill.opacity(0.65)
                )
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border.opacity(isEnabled ? 1 : 0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    private func footerButton(
        title: String,
        accessibilityID: String,
        isProminent: Bool,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(height: 34)
                .padding(.horizontal, 12)
                .background(
                    isProminent
                        ? editorInterfaceSettings.palette.badgeBackground
                        : editorInterfaceSettings.palette.subtleControlFill
                )
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
