import SwiftUI

/// Noise Filter's presentation owner. Run creates a validated project
/// derivative; Apply is the only action that switches the project selection.
/// The comparison picker only changes the active preview route.
struct AudioEnhancementView: View {
    @ObservedObject var coordinator: AudioEnhancementFeatureCoordinator
    let hasLoadedMedia: Bool
    let onSelectEngine: (AudioEnhancementRequestedEngineID) -> Void
    let onRun: (AudioEnhancementRequestedEngineID, Int32, Int32) -> Void
    let onApply: () -> Void
    let onBypass: () -> Void
    let onSelectComparison: (AudioEnhancementComparison) -> Void
    let onCancel: () -> Void
    let progress: Double?

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var noiseReductionLevel: Double = 1
    @State private var speechEnhancementLevel: Double = 1
    @State private var preset: AudioEnhancementPreset = .weak
    @State private var comparison: AudioEnhancementComparison = .original

    private var isRunning: Bool {
        if progress != nil { return true }
        if case .running = coordinator.state.phase { return true }
        return false
    }

    private var isReady: Bool {
        if case .ready = coordinator.state.phase { return true }
        return false
    }

    private var isApplied: Bool {
        coordinator.state.isEnabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            SettingsPopupCard {
                description
            }
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    enginePicker
                    engineDetails
                }
            }
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    presetControl
                    levelControls
                }
            }
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    comparisonControl
                    progressView
                }
            }
            actionBar
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.audio_enhancement")
        .onAppear {
            let defaultLevel = Double(
                max(0, min(3, WebRTCAPMNoiseSuppressor.defaultLevel.rawValue))
            )
            noiseReductionLevel = defaultLevel
            speechEnhancementLevel = defaultLevel
            preset = AudioEnhancementPreset(rawValue: Int(defaultLevel)) ?? .weak
        }
    }

    private var description: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            Text(uiText(key: "audioEnhancementTabTitle", source: "Noise Filter"))
                .font(.system(
                    size: TaptionTypographyMetrics.panelTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Text(uiText(
                key: "audioEnhancementSectionDetail",
                source: "Run a separate audio derivative. The original media stays unchanged."
            ))
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .regular
            ))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("text.audio_enhancement.description")
    }

    private var enginePicker: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Text(uiText(key: "audioEnhancementEngineTitle", source: "Engine"))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            SettingsPopupSegmentedControl(
                selection: Binding(
                    get: { coordinator.state.requestedEngine },
                    set: onSelectEngine
                ),
                options: [
                    SettingsSegmentedOption(value: .webRTCAudioProcessing, title: uiText(key: "audioEnhancementWebRTCLabel", source: "WebRTC APM")),
                    SettingsSegmentedOption(value: .taptionClearVoice, title: uiText(key: "audioEnhancementClearVoiceLabel", source: "Taption Clear Voice"))
                ],
                accessibilityID: "picker.audio_enhancement.engine"
            )
        }
    }

    private var presetControl: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Text(uiText(key: "audioEnhancementPresetTitle", source: "Preset"))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            SettingsPopupSegmentedControl(
                selection: Binding(
                    get: { preset },
                    set: {
                        preset = $0
                        noiseReductionLevel = Double($0.rawValue)
                        speechEnhancementLevel = Double($0.rawValue)
                    }
                ),
                options: [
                    SettingsSegmentedOption(value: .weak, title: uiText(key: "audioEnhancementWeakTitle", source: "Weak")),
                    SettingsSegmentedOption(value: .balanced, title: uiText(key: "audioEnhancementBalancedTitle", source: "Balanced")),
                    SettingsSegmentedOption(value: .strong, title: uiText(key: "audioEnhancementStrongTitle", source: "Strong"))
                ],
                accessibilityID: "picker.audio_enhancement.preset"
            )
            .disabled(isRunning)
            .opacity(isRunning ? 0.42 : 1)
        }
    }

    private var engineDetails: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            Text(uiText(
                key: "audioEnhancementRequestedEngineTitle",
                source: "Requested engine"
            ) + ": " + engineLabel(coordinator.state.requestedEngine))
            if let metadata = coordinator.state.resultMetadata {
                Text(uiText(
                    key: "audioEnhancementEffectiveEngineTitle",
                    source: "Effective engine"
                ) + ": " + engineLabel(metadata.engineID) + " · " + metadata.engineVersion)
                Text(uiText(
                    key: "audioEnhancementSignalMetricsTitle",
                    source: "Input/output level"
                ) + ": " + metricLabel(metadata.input) + " → " + metricLabel(metadata.output))
            }
        }
        .font(.system(
            size: TaptionTypographyMetrics.metadataFontSize,
            weight: .regular
        ))
        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
        .accessibilityIdentifier("text.audio_enhancement.engine_details")
    }

    private func engineLabel(_ engine: AudioEnhancementRequestedEngineID) -> String {
        switch engine {
        case .webRTCAudioProcessing:
            return uiText(key: "audioEnhancementWebRTCLabel", source: "WebRTC APM")
        case .taptionClearVoice:
            return uiText(key: "audioEnhancementClearVoiceLabel", source: "Taption Clear Voice")
        }
    }

    private func engineLabel(_ engine: AudioEnhancementEngineID) -> String {
        engineLabel(AudioEnhancementRequestedEngineID(runtimeID: engine))
    }

    private func metricLabel(_ metrics: AudioEnhancementSignalMetrics) -> String {
        "\(Int((metrics.rms * 100).rounded()))% / \(metrics.sampleCount)"
    }

    private var levelControls: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            levelSlider(
                title: uiText(
                    key: "audioEnhancementNoiseReductionTitle",
                    source: "Noise reduction"
                ),
                value: $noiseReductionLevel,
                identifier: "noise_reduction"
            )
            levelSlider(
                title: uiText(
                    key: "audioEnhancementSpeechEnhancementTitle",
                    source: "Speech enhancement"
                ),
                value: $speechEnhancementLevel,
                identifier: "speech_enhancement"
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.audio_enhancement.levels")
    }

    private func levelSlider(
        title: String,
        value: Binding<Double>,
        identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            HStack {
                Text(title)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                Text("\(Int(value.wrappedValue.rounded()))")
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            }
            Slider(value: value, in: 0...3, step: 1)
                .tint(editorInterfaceSettings.palette.accentPrimary)
                .disabled(isRunning)
                .accessibilityIdentifier("slider.audio_enhancement.\(identifier)")
        }
    }

    private var progressView: some View {
        Group {
            if let progress {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                    ProgressView(value: progress)
                        .tint(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    HStack {
                        Text(uiText(
                            key: "audioEnhancementProcessingTitle",
                            source: "Processing"
                        ))
                        Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                        Text("\(Int((progress * 100).rounded()))%")
                            .monospacedDigit()
                    }
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                }
                .accessibilityIdentifier("progress.audio_enhancement")
            }
        }
    }

    private var comparisonControl: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Text(uiText(key: "audioEnhancementComparisonTitle", source: "A/B Preview"))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            SettingsPopupSegmentedControl(
                selection: Binding(
                    get: { comparison },
                    set: {
                        comparison = $0
                        onSelectComparison($0)
                    }
                ),
                options: [
                    SettingsSegmentedOption(value: .original, title: uiText(key: "audioEnhancementOriginalTitle", source: "Original")),
                    SettingsSegmentedOption(value: .enhanced, title: uiText(key: "audioEnhancementFilteredTitle", source: "Filtered"))
                ],
                accessibilityID: "picker.audio_enhancement.comparison"
            )
            .disabled(!hasLoadedMedia || (!isApplied && !isReady))
            .opacity(hasLoadedMedia && (isApplied || isReady) ? 1 : 0.42)
        }
    }

    private var actionBar: some View {
        HStack(spacing: TaptionDesignMetrics.compactSpacing) {
            SettingsPopupFooterActionButton(
                title: uiText(key: "audioEnhancementRunTitle", source: "Run"),
                accessibilityID: "button.audio_enhancement.run",
                isProminent: true,
                action: {
                    onRun(
                        coordinator.state.requestedEngine,
                        Int32(noiseReductionLevel.rounded()),
                        Int32(speechEnhancementLevel.rounded())
                    )
                }
            )
            .disabled(!hasLoadedMedia || isRunning || isReady || isApplied)
            .opacity(hasLoadedMedia && !isRunning && !isReady && !isApplied ? 1 : 0.42)

            SettingsPopupFooterActionButton(
                title: uiText(key: "audioEnhancementApplyTitle", source: "Apply"),
                accessibilityID: "button.audio_enhancement.apply",
                isProminent: true,
                action: onApply
            )
            .disabled(!isReady)
            .opacity(isReady ? 1 : 0.42)

            SettingsPopupFooterActionButton(
                title: uiText(key: "audioEnhancementBypassTitle", source: "Bypass"),
                accessibilityID: "button.audio_enhancement.bypass",
                isProminent: false,
                action: onBypass
            )
            .disabled(!isApplied)
            .opacity(isApplied ? 1 : 0.42)

            if isRunning {
                SettingsPopupFooterActionButton(
                    title: uiText(key: "audioEnhancementCancelTitle", source: "Cancel"),
                    accessibilityID: "button.audio_enhancement.cancel",
                    isProminent: false,
                    action: onCancel
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.audio_enhancement.actions")
    }

    private func uiText(key: String, source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }
}
