import SwiftUI

/// Noise Filter's presentation owner. VAD starts the enabled filter pipeline;
/// the comparison picker only changes the active listening route.
struct AudioEnhancementView: View {
    @ObservedObject var coordinator: AudioEnhancementFeatureCoordinator
    let hasLoadedMedia: Bool
    /// On/Off intent for the next VAD or combined run.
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
        coordinator.state.pipeline.isRunnable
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
                source: "WebRTC has 5 noise reduction steps (0 is off); Clear Voice has 4. Speech enhancement stays at 1 to 10. When both engines are on, WebRTC APM runs before FINALiER Clear Voice. Apply voice filter runs only when Start VAD or Start All begins and keeps the original."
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
        let engineEnabled = engine == .webRTCAudioProcessing
            ? coordinator.state.pipeline.isWebRTCNoiseReductionEnabled
            : controls.enabled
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
                        isOn: engineEnabled,
                        isEnabled: !isRunning,
                        accessibilityID: "toggle.audio_enhancement.\(engine.rawValue)"
                    ) {
                        var pipeline = coordinator.state.pipeline
                        if engine == .webRTCAudioProcessing {
                            pipeline.webRTC.noiseReductionLevel = engineEnabled
                                ? 0
                                : AudioEnhancementStageControls.defaultLevel
                        } else {
                            pipeline[keyPath: keyPath].enabled.toggle()
                        }
                        setPipeline(pipeline)
                    }
                }
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                    levelSlider(
                        title: uiText(key: "audioEnhancementNoiseReductionTitle", source: "Noise reduction"),
                        value: levelBinding(
                            keyPath,
                            level: \.noiseReductionLevel,
                            noiseEngine: engine.runtimeID
                        ),
                        range: (engine == .webRTCAudioProcessing ? 0.0 : 1.0)...Double(engine.runtimeID.noiseReductionSteps.count),
                        identifier: "\(engine.rawValue).noise_reduction",
                        isEnabled: engine == .webRTCAudioProcessing || engineEnabled
                    )
                    levelSlider(
                        title: uiText(key: "audioEnhancementSpeechEnhancementTitle", source: "Speech enhancement"),
                        value: levelBinding(
                            keyPath,
                            level: \.speechEnhancementLevel
                        ),
                        range: 1...10,
                        identifier: "\(engine.rawValue).speech_enhancement",
                        isEnabled: engineEnabled
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(engineLabel(engine))
    }

    private func levelBinding(
        _ engine: WritableKeyPath<AudioEnhancementPipelineSettings, AudioEnhancementStageControls>,
        level: WritableKeyPath<AudioEnhancementStageControls, Int32>,
        noiseEngine: AudioEnhancementEngineID? = nil
    ) -> Binding<Double> {
        Binding(
            get: {
                let stored = coordinator.state.pipeline[keyPath: engine][keyPath: level]
                return Double(noiseEngine?.noiseReductionStep(for: stored) ?? Int(stored))
            },
            set: { value in
                var pipeline = coordinator.state.pipeline
                pipeline[keyPath: engine][keyPath: level] = noiseEngine.map {
                    $0.noiseReductionLevel(forStep: Int(value.rounded()))
                } ?? Int32(value.rounded())
                if noiseEngine == .webRTCAudioProcessing {
                    pipeline.webRTC.enabled = pipeline.webRTC.noiseReductionLevel > 0
                }
                setPipeline(pipeline)
            }
        )
    }

    private func setPipeline(_ pipeline: AudioEnhancementPipelineSettings) {
        coordinator.setPipeline(pipeline)
        if !coordinator.state.pipeline.isRunnable,
           coordinator.state.isApplyRequested || coordinator.state.isEnabled {
            onSetApplyFilter(false)
        }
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
            return uiText(key: "audioEnhancementClearVoiceLabel", source: "FINALiER Clear Voice")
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
        range: ClosedRange<Double>,
        identifier: String,
        isEnabled: Bool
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
            Slider(value: value, in: range, step: 1)
                .tint(editorInterfaceSettings.palette.accentPrimary)
                .disabled(isRunning || !isEnabled)
                .taptionDisabledAppearance(!(!isRunning && isEnabled))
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

    /// Explicit intent for applying the filtered voice on the next VAD or
    /// combined run. The original media file is never mutated.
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
                        source: "On applies the filtered voice when Start VAD or Start All runs, then uses it for recognition and export while keeping the original."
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
                    onSetApplyFilter(!coordinator.state.isApplyRequested)
                } label: {
                    TaptionStandardToggleSwitch(isOn: coordinator.state.isApplyRequested)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(uiText(key: "audioEnhancementApplyFilterTitle", source: "Apply voice filter"))
                .accessibilityValue(coordinator.state.isApplyRequested ? "on" : "off")
                .accessibilityIdentifier("toggle.audio_enhancement.apply_filter")
            }
            .disabled(!hasLoadedMedia || !hasEnabledEngine || isRunning)
            .taptionDisabledAppearance(!(hasLoadedMedia && hasEnabledEngine && !isRunning))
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
