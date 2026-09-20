import SwiftUI

/// Noise Filter's presentation owner. VAD starts the enabled filter pipeline;
/// the comparison picker only changes the active listening route.
struct AudioEnhancementView: View {
    @ObservedObject var coordinator: AudioEnhancementFeatureCoordinator
    let hasLoadedMedia: Bool
    /// On/Off for applying the filtered voice. `true` runs+applies the enabled
    /// pipeline (select enhanced); `false` bypasses back to the original.
    let onSetApplyFilter: (Bool) -> Void
    let onCancel: () -> Void
    let progress: Double?

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var isRunning: Bool {
        if progress != nil { return true }
        if case .running = coordinator.state.phase { return true }
        return false
    }

    private var hasEnabledEngine: Bool {
        coordinator.state.pipeline.webRTC.enabled || coordinator.state.pipeline.clearVoice.enabled
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            SettingsPopupCard {
                description
            }
            engineCard(.webRTCAudioProcessing, controls: \.webRTC)
            engineCard(.taptionClearVoice, controls: \.clearVoice)
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    engineDetails
                    filterApplyControl
                    progressView
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.audio_enhancement")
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
                source: "Enable either engine or both. WebRTC APM runs before Taption Clear Voice. Each level ranges from 1 to 10 and defaults to 5. Choose Original or Filtered to compare the sound; VAD starts the enabled filters without changing the original."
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

    private func engineCard(
        _ engine: AudioEnhancementRequestedEngineID,
        controls keyPath: WritableKeyPath<AudioEnhancementPipelineSettings, AudioEnhancementStageControls>
    ) -> some View {
        let controls = coordinator.state.pipeline[keyPath: keyPath]
        return SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                HStack {
                    Text(engineLabel(engine))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                    SettingsPopupToggleControl(
                        title: engineLabel(engine),
                        detail: nil,
                        isOn: controls.enabled,
                        isEnabled: !isRunning,
                        accessibilityID: "toggle.audio_enhancement.\(engine.rawValue)"
                    ) {
                        var pipeline = coordinator.state.pipeline
                        pipeline[keyPath: keyPath].enabled.toggle()
                        coordinator.setPipeline(pipeline)
                    }
                }
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                    levelSlider(
                        title: uiText(key: "audioEnhancementNoiseReductionTitle", source: "Noise reduction"),
                        value: levelBinding(keyPath, level: \.noiseReductionLevel),
                        identifier: "\(engine.rawValue).noise_reduction"
                    )
                    levelSlider(
                        title: uiText(key: "audioEnhancementSpeechEnhancementTitle", source: "Speech enhancement"),
                        value: levelBinding(keyPath, level: \.speechEnhancementLevel),
                        identifier: "\(engine.rawValue).speech_enhancement"
                    )
                }
                .disabled(!controls.enabled || isRunning)
                .opacity(controls.enabled && !isRunning ? 1 : 0.42)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(engineLabel(engine))
    }

    private func levelBinding(
        _ engine: WritableKeyPath<AudioEnhancementPipelineSettings, AudioEnhancementStageControls>,
        level: WritableKeyPath<AudioEnhancementStageControls, Int32>
    ) -> Binding<Double> {
        Binding(
            get: { Double(coordinator.state.pipeline[keyPath: engine][keyPath: level]) },
            set: { value in
                var pipeline = coordinator.state.pipeline
                pipeline[keyPath: engine][keyPath: level] = Int32(value.rounded())
                coordinator.setPipeline(pipeline)
            }
        )
    }

    private var engineDetails: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            if hasEnabledEngine { Text(uiText(
                key: "audioEnhancementRequestedEngineTitle",
                source: "Requested engine"
            ) + ": " + pipelineLabel(coordinator.state.pipeline)) }
            if let metadata = coordinator.state.resultMetadata {
                Text(uiText(
                    key: "audioEnhancementEffectiveEngineTitle",
                    source: "Effective engine"
                ) + ": " + (metadata.settings.pipeline.map(pipelineLabel) ?? engineLabel(metadata.engineID)))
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

    private func pipelineLabel(_ pipeline: AudioEnhancementPipelineSettings) -> String {
        pipeline.enabledStages.map { engineLabel($0.engine) }.joined(separator: " → ")
    }

    private func metricLabel(_ metrics: AudioEnhancementSignalMetrics) -> String {
        "\(Int((metrics.rms * 100).rounded()))% / \(metrics.sampleCount)"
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
            Slider(value: value, in: 1...10, step: 1)
                .tint(editorInterfaceSettings.palette.accentPrimary)
                .disabled(isRunning)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int(value.wrappedValue.rounded()))")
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

    /// Explicit On/Off for applying the filtered voice. On renders the enabled
    /// pipeline into a project-owned ALAC derivative and selects it as the
    /// active audio, so both subtitle recognition and burn-in export consume
    /// the filtered voice; the original media file is never mutated. Off
    /// selects the original again. This replaces the former preview-only
    /// Original/Filtered comparison segment.
    private var filterApplyControl: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            HStack {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(uiText(key: "audioEnhancementApplyFilterTitle", source: "Apply voice filter"))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(uiText(
                        key: "audioEnhancementApplyFilterDetail",
                        source: "On encodes the filtered voice for recognition and export and keeps the original in the project."
                    ))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                Button {
                    onSetApplyFilter(!coordinator.state.isEnabled)
                } label: {
                    TaptionStandardToggleSwitch(isOn: coordinator.state.isEnabled)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(uiText(key: "audioEnhancementApplyFilterTitle", source: "Apply voice filter"))
                .accessibilityValue(coordinator.state.isEnabled ? "on" : "off")
                .accessibilityIdentifier("toggle.audio_enhancement.apply_filter")
            }
            .disabled(!hasLoadedMedia || !hasEnabledEngine || isRunning)
            .opacity(hasLoadedMedia && hasEnabledEngine && !isRunning ? 1 : 0.42)
            if isRunning {
                SettingsPopupFooterActionButton(
                    title: uiText(key: "audioEnhancementCancelTitle", source: "Cancel"),
                    accessibilityID: "button.audio_enhancement.cancel",
                    isProminent: false,
                    action: onCancel
                )
            }
        }
    }

    private func uiText(key: String, source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }
}
