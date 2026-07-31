import SwiftUI

extension Notification.Name {
    static let betaDeviceTestVideoAnalysisTabRequested = Notification.Name(
        "BetaDeviceTestVideoAnalysisTabRequested"
    )
}

struct WaveformVADRunPopupView: View {
    enum Tab: String, CaseIterable {
        case vad
        case cut
        case speaker
    }

    let settings: EditorInterfaceSettings
    let loadState: WaveformSpeechRegionLoadState
    let hasExistingClipSplits: Bool
    let precisionStep: Int
    let autoCutEnabled: Bool
    let subtitleAutoSnapEnabled: Bool
    let clipAnalysisProgress: Double?
    let canStartSpeakerRecognition: Bool
    /// Owner Settings gate. When off the tab stays visible and explains where to
    /// turn it on, but the run button cannot start the engine.
    let isSpeakerRecognitionEnabled: Bool
    let speakerDiarizationProgress: Double?
    /// Apply settings without starting (owner: Apply / Start 분리).
    let onApply: (EditorInterfaceSettings, Bool) -> Void
    /// Apply settings and start the VAD run.
    let onStart: (EditorInterfaceSettings, Bool) -> Void
    let onChangePrecision: (Int) -> Void
    let onChangeAutoCut: (Bool) -> Void
    let onChangeSubtitleAutoSnap: (Bool) -> Void
    let onStartClipAnalysis: () -> Void
    let onStartSpeakerRecognition: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var selectedTab: Tab = .vad
    @State private var draftPresetLevel: Int
    @State private var draftNoiseSuppressionEnabled: Bool
    @State private var draftStartFresh: Bool

    init(
        settings: EditorInterfaceSettings,
        loadState: WaveformSpeechRegionLoadState,
        hasExistingClipSplits: Bool = false,
        precisionStep: Int = 0,
        autoCutEnabled: Bool = false,
        subtitleAutoSnapEnabled: Bool = true,
        clipAnalysisProgress: Double? = nil,
        canStartSpeakerRecognition: Bool = false,
        isSpeakerRecognitionEnabled: Bool = EditorInterfaceSettings.defaultSpeakerRecognitionEnabled,
        speakerDiarizationProgress: Double? = nil,
        onApply: @escaping (EditorInterfaceSettings, Bool) -> Void = { _, _ in },
        onStart: @escaping (EditorInterfaceSettings, Bool) -> Void,
        onChangePrecision: @escaping (Int) -> Void = { _ in },
        onChangeAutoCut: @escaping (Bool) -> Void = { _ in },
        onChangeSubtitleAutoSnap: @escaping (Bool) -> Void = { _ in },
        onStartClipAnalysis: @escaping () -> Void = {},
        onStartSpeakerRecognition: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void
    ) {
        let normalized = settings.normalized
        self.settings = normalized
        self.loadState = loadState
        self.hasExistingClipSplits = hasExistingClipSplits
        self.precisionStep = precisionStep
        self.autoCutEnabled = autoCutEnabled
        self.subtitleAutoSnapEnabled = subtitleAutoSnapEnabled
        self.clipAnalysisProgress = clipAnalysisProgress
        self.canStartSpeakerRecognition = canStartSpeakerRecognition
        self.isSpeakerRecognitionEnabled = isSpeakerRecognitionEnabled
        self.speakerDiarizationProgress = speakerDiarizationProgress
        self.onApply = onApply
        self.onStart = onStart
        self.onChangePrecision = onChangePrecision
        self.onChangeAutoCut = onChangeAutoCut
        self.onChangeSubtitleAutoSnap = onChangeSubtitleAutoSnap
        self.onStartClipAnalysis = onStartClipAnalysis
        self.onStartSpeakerRecognition = onStartSpeakerRecognition
        self.onDismiss = onDismiss
        _draftPresetLevel = State(initialValue: normalized.waveformVADPresetLevel)
        _draftNoiseSuppressionEnabled = State(initialValue: normalized.waveformVADNoiseSuppressionEnabled)
        _draftStartFresh = State(initialValue: hasExistingClipSplits)
    }

    private var isLoading: Bool {
        if case .loading = loadState { return true }
        return false
    }

    private var isAnalyzing: Bool { clipAnalysisProgress != nil }

    private var canStartVAD: Bool { !isLoading }

    /// Single source of truth for the speaker run button so the enabled state
    /// and the tap guard can never disagree.
    private var canRunSpeakerRecognition: Bool {
        isSpeakerRecognitionEnabled
            && canStartSpeakerRecognition
            && speakerDiarizationProgress == nil
    }

    private var appliedSettings: EditorInterfaceSettings {
        var copy = settings
        // The On/Off toggle was removed (owner): pressing "VAD 시작" IS the intent,
        // so starting always enables detection.
        copy.waveformVADEnabled = true
        copy.waveformVADNoiseSuppressionEnabled = draftNoiseSuppressionEnabled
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
                tabBar
                switch selectedTab {
                case .vad:
                    vadTab
                case .cut:
                    cutTab
                case .speaker:
                    speakerTab
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            // Fixed size for BOTH tabs (owner: 팝업창 화면 큰걸로 통일) so switching
            // tabs never resizes the popup; content top-aligns and the spacer
            // absorbs the remainder.
            .frame(width: 390, height: 540, alignment: .top)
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
                .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(
                color: editorInterfaceSettings.palette.badgeShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.waveform_vad_run")
        .accessibilityValue(loadState.accessibilityValue)
        .onReceive(NotificationCenter.default.publisher(for: .betaDeviceTestVideoAnalysisTabRequested)) { notification in
            guard ProcessInfo.processInfo.environment["TAPTION_BETA_DEVICE_TEST_PLAN"] == "video_analysis",
                  let rawTab = notification.userInfo?["tab"] as? String,
                  let tab = Tab(rawValue: rawTab) else {
                return
            }
            selectedTab = tab
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(uiText(AppUIStrings.videoAnalysisMenuTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Text(uiText(AppUIStrings.videoAnalysisPopupSubtitle))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 8) {
            tabButton(title: "VAD", tab: .vad, accessibilityID: "button.video_analysis.tab.vad")
            tabButton(title: uiText(AppUIStrings.videoAnalysisCutTabTitle), tab: .cut, accessibilityID: "button.video_analysis.tab.cut")
            tabButton(title: uiText(AppUIStrings.videoAnalysisSpeakerTabTitle), tab: .speaker, accessibilityID: "button.video_analysis.tab.speaker")
        }
    }

    private func tabButton(title: String, tab: Tab, accessibilityID: String) -> some View {
        Button {
            selectedTab = tab
        } label: {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(selectedTab == tab
                    ? editorInterfaceSettings.palette.accentOnPrimary
                    : editorInterfaceSettings.palette.primaryText)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(selectedTab == tab
                    ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                    : editorInterfaceSettings.palette.panelBackgroundAlt)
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
                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }

    // MARK: - VAD tab

    private var vadTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            if hasExistingClipSplits {
                freshRow
            }
            presetRow
            noiseSuppressionRow
            autoCutRow
            vadFooter
        }
    }

    private var freshRow: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.vadStartFreshTitle),
            detail: draftStartFresh
                ? uiText(AppUIStrings.vadStartFreshResetDetail)
                : uiText(AppUIStrings.vadStartFreshKeepDetail),
            isOn: draftStartFresh,
            accessibilityID: "toggle.waveform_vad_run.start_fresh"
        ) {
            draftStartFresh.toggle()
        }
    }

    private var autoCutRow: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.vadAutoCutTitle),
            detail: autoCutEnabled
                ? uiText(AppUIStrings.vadAutoCutOnDetail)
                : uiText(AppUIStrings.vadAutoCutOffDetail),
            isOn: autoCutEnabled,
            accessibilityID: "toggle.waveform_vad_run.auto_cut"
        ) {
            onChangeAutoCut(!autoCutEnabled)
        }
    }

    private var noiseSuppressionRow: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.vadNoiseSuppressionTitle),
            detail: draftNoiseSuppressionEnabled
                ? uiText(AppUIStrings.vadNoiseSuppressionOnDetail)
                : uiText(AppUIStrings.vadNoiseSuppressionOffDetail),
            isOn: draftNoiseSuppressionEnabled,
            accessibilityID: "toggle.waveform_vad_run.noise_suppression"
        ) {
            draftNoiseSuppressionEnabled.toggle()
        }
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.settingsWaveformVADPresetTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.settingsWaveformVADPresetDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
            Spacer(minLength: 8)
            stepButton(
                title: "-",
                accessibilityID: "button.waveform_vad_run.preset.decrease",
                isEnabled: draftPresetLevel > WaveformVADSensitivitySettings.minimumPresetLevel
            ) {
                draftPresetLevel -= 1
            }
            Text("\(draftPresetLevel)")
                .font(.system(
                    size: TaptionTypographyMetrics.timecodeFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(minWidth: 40, minHeight: 30)
                .background(editorInterfaceSettings.palette.badgeBackground)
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
                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                )
            stepButton(
                title: "+",
                accessibilityID: "button.waveform_vad_run.preset.increase",
                isEnabled: draftPresetLevel < WaveformVADSensitivitySettings.maximumPresetLevel
            ) {
                draftPresetLevel += 1
            }
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
    }

    private var vadFooter: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            footerButton(
                title: uiText(AppUIStrings.commonApplyTitle),
                accessibilityID: "button.waveform_vad_run.apply",
                isProminent: false,
                isEnabled: !isLoading
            ) {
                onApply(appliedSettings, hasExistingClipSplits && draftStartFresh)
            }
            footerButton(
                title: uiText(AppUIStrings.vadStartButtonTitle),
                accessibilityID: "button.waveform_vad_run.start",
                isProminent: true,
                isEnabled: canStartVAD
            ) {
                guard canStartVAD else { return }
                onStart(appliedSettings, hasExistingClipSplits && draftStartFresh)
            }
        }
    }

    // MARK: - Cut analysis tab

    private var cutTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(uiText(AppUIStrings.cutAnalysisSectionTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.cutAnalysisSectionDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            precisionRow
            subtitleAutoSnapRow
            if let progress = clipAnalysisProgress {
                progressRow(progress: progress)
            }
            cutFooter
        }
    }

    private var precisionRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.cutAnalysisPrecisionTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.cutAnalysisPrecisionDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            stepButton(
                title: "-",
                accessibilityID: "button.clip_analysis.precision.decrease",
                isEnabled: precisionStep > ClipAnalysisSettingsStore.minimumPrecisionStep && !isAnalyzing
            ) {
                onChangePrecision(ClipAnalysisSettingsStore.clampedPrecisionStep(precisionStep - 1))
            }
            Text("\(precisionStep > 0 ? "+" : "")\(precisionStep)")
                .font(.system(
                    size: TaptionTypographyMetrics.timecodeFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(minWidth: 44, minHeight: 30)
                .background(editorInterfaceSettings.palette.badgeBackground)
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
                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                )
            stepButton(
                title: "+",
                accessibilityID: "button.clip_analysis.precision.increase",
                isEnabled: precisionStep < ClipAnalysisSettingsStore.maximumPrecisionStep && !isAnalyzing
            ) {
                onChangePrecision(ClipAnalysisSettingsStore.clampedPrecisionStep(precisionStep + 1))
            }
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
    }

    private var subtitleAutoSnapRow: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.cutAnalysisSubtitleAutoSnapTitle),
            detail: subtitleAutoSnapEnabled
                ? uiText(AppUIStrings.cutAnalysisSubtitleAutoSnapOnDetail)
                : uiText(AppUIStrings.cutAnalysisSubtitleAutoSnapOffDetail),
            isOn: subtitleAutoSnapEnabled,
            accessibilityID: "toggle.clip_analysis.subtitle_auto_snap"
        ) {
            onChangeSubtitleAutoSnap(!subtitleAutoSnapEnabled)
        }
    }

    private func progressRow(progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(uiText(AppUIStrings.cutAnalysisAnalyzingTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Spacer()
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.subtleControlFill)
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                        .frame(width: max(0, min(1, progress)) * geometry.size.width)
                }
            }
            .frame(height: 8)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
        .accessibilityIdentifier("progress.clip_analysis")
    }

    private var cutFooter: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            footerButton(
                title: isAnalyzing ? uiText(AppUIStrings.cutAnalysisAnalyzingTitle) : uiText(AppUIStrings.cutAnalysisStartButtonTitle),
                accessibilityID: "button.waveform_vad_run.clip_analysis",
                isProminent: true,
                isEnabled: !isLoading && !isAnalyzing
            ) {
                guard !isLoading, !isAnalyzing else { return }
                onStartClipAnalysis()
            }
        }
    }

    // MARK: - Speaker recognition tab

    private var speakerTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(uiText(AppUIStrings.speakerRecognitionSectionTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.speakerRecognitionSectionDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(uiText(AppUIStrings.speakerRecognitionPrivacyDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if !isSpeakerRecognitionEnabled {
                    Text(uiText(AppUIStrings.speakerRecognitionDisabledDetail))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("text.video_analysis.speaker_recognition.disabled")
                } else if !canStartSpeakerRecognition {
                    Text(uiText(AppUIStrings.speakerRecognitionNeedsSubtitlesDetail))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                }
            }
            .padding(10)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )

            if let progress = speakerDiarizationProgress {
                speakerProgressRow(progress: progress)
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                footerButton(
                    title: speakerDiarizationProgress == nil
                        ? uiText(AppUIStrings.speakerRecognitionStartButtonTitle)
                        : uiText(AppUIStrings.speakerRecognitionAnalyzingTitle),
                    accessibilityID: "button.video_analysis.speaker_recognition",
                    isProminent: true,
                    isEnabled: canRunSpeakerRecognition
                ) {
                    guard canRunSpeakerRecognition else { return }
                    onStartSpeakerRecognition()
                }
            }
        }
    }

    private func speakerProgressRow(progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(uiText(AppUIStrings.speakerRecognitionAnalyzingTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Spacer()
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Rectangle().fill(editorInterfaceSettings.palette.subtleControlFill)
                    Rectangle()
                        .fill(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                        .frame(width: max(0, min(1, progress)) * geometry.size.width)
                }
            }
            .frame(height: 8)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
        .accessibilityIdentifier("progress.speaker_recognition")
    }

    // MARK: - Shared controls

    private func settingToggleRow(
        title: String,
        detail: String?,
        isOn: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                if let detail {
                    Text(detail)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Button(action: action) {
                ZStack {
                    Capsule()
                        .fill(isOn
                            ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                            : editorInterfaceSettings.palette.subtleControlFill)
                        .frame(width: 44, height: 24)
                    Circle()
                        .fill(isOn
                            ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                            : editorInterfaceSettings.palette.primaryText)
                        .frame(width: 18, height: 18)
                        .offset(x: isOn ? 9 : -9)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(isOn ? "on" : "off")
            .accessibilityIdentifier(accessibilityID)
        }
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
    }

    private func stepButton(
        title: String,
        accessibilityID: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(width: 32, height: 30)
                .background(
                    isEnabled
                        ? editorInterfaceSettings.palette.subtleControlFill
                        : editorInterfaceSettings.palette.subtleControlFill.opacity(0.65)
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
                        editorInterfaceSettings.palette.border.opacity(
                            isEnabled ? 1 : 0.6
                        ),
                        lineWidth: 1
                    )
                )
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
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(height: 34)
                .padding(.horizontal, 12)
                .background(
                    isProminent
                        ? editorInterfaceSettings.palette.badgeBackground
                        : editorInterfaceSettings.palette.subtleControlFill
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
                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
