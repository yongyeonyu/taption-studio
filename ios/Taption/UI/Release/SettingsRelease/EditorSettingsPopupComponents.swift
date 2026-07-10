import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    var waveformVADAdvancedOverlay: some View {
        let modeBinding = Binding<Int>(
            get: { waveformVADDraftSettings.mode },
            set: { waveformVADDraftSettings.mode = $0 }
        )
        let frameDurationBinding = Binding<Int>(
            get: { waveformVADDraftSettings.frameDurationMilliseconds },
            set: { waveformVADDraftSettings.frameDurationMilliseconds = $0 }
        )

        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture {
                    isWaveformVADAdvancedPresented = false
                    dismissSettingsIfAdvancedOnly()
                }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(uiText(AppUIStrings.settingsWaveformVADAdvancedPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        isWaveformVADAdvancedPresented = false
                        dismissSettingsIfAdvancedOnly()
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.waveform_vad.advanced.close")
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        waveformVADSegmentedRow(
                            title: uiText(AppUIStrings.settingsWaveformVADModeTitle),
                            selection: modeBinding,
                            options: [0, 1, 2, 3],
                            accessibilityID: "picker.settings.waveform_vad.mode"
                        )

                        waveformVADSegmentedRow(
                            title: uiText(AppUIStrings.settingsWaveformVADFrameDurationTitle),
                            selection: frameDurationBinding,
                            options: [10, 20, 30],
                            accessibilityID: "picker.settings.waveform_vad.frame_duration"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADMinimumSpeechTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.minimumSpeechDuration },
                                set: { waveformVADDraftSettings.minimumSpeechDuration = $0 }
                            ),
                            range: 0.05...0.60,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.minimum_speech"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADSilenceHoldTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.silenceHoldDuration },
                                set: { waveformVADDraftSettings.silenceHoldDuration = $0 }
                            ),
                            range: 0.0...0.40,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.silence_hold"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADLeadingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.leadingPadding },
                                set: { waveformVADDraftSettings.leadingPadding = $0 }
                            ),
                            range: 0.0...0.10,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.leading_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADTrailingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.trailingPadding },
                                set: { waveformVADDraftSettings.trailingPadding = $0 }
                            ),
                            range: 0.0...0.10,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.trailing_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADMergeGapTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.mergeGapTolerance },
                                set: { waveformVADDraftSettings.mergeGapTolerance = $0 }
                            ),
                            range: 0.0...0.05,
                            step: 0.001,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.merge_gap"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyThresholdTitle),
                            value: Binding(
                                get: { Double(waveformVADDraftSettings.energyThreshold) },
                                set: { waveformVADDraftSettings.energyThreshold = Float($0) }
                            ),
                            range: 0.01...0.20,
                            step: 0.005,
                            format: { String(format: "%.3f", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_threshold"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyMinimumSpeechTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energyMinimumSpeechDuration },
                                set: { waveformVADDraftSettings.energyMinimumSpeechDuration = $0 }
                            ),
                            range: 0.02...0.40,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_minimum_speech"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergySilenceHoldTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energySilenceHoldDuration },
                                set: { waveformVADDraftSettings.energySilenceHoldDuration = $0 }
                            ),
                            range: 0.0...0.20,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_silence_hold"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyLeadingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energyLeadingPadding },
                                set: { waveformVADDraftSettings.energyLeadingPadding = $0 }
                            ),
                            range: 0.0...0.05,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_leading_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyTrailingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energyTrailingPadding },
                                set: { waveformVADDraftSettings.energyTrailingPadding = $0 }
                            ),
                            range: 0.0...0.05,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_trailing_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADMinimumIntersectionTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.minimumIntersectionDuration },
                                set: { waveformVADDraftSettings.minimumIntersectionDuration = $0 }
                            ),
                            range: 0.0...0.20,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.minimum_intersection"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADNoiseMultiplierTitle),
                            value: Binding(
                                get: { Double(waveformVADDraftSettings.dynamicNoiseMultiplier) },
                                set: { waveformVADDraftSettings.dynamicNoiseMultiplier = Float($0) }
                            ),
                            range: 1.0...4.0,
                            step: 0.1,
                            format: { String(format: "%.2f", $0) },
                            accessibilityID: "slider.settings.waveform_vad.noise_multiplier"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADPeakFactorTitle),
                            value: Binding(
                                get: { Double(waveformVADDraftSettings.dynamicPeakFactor) },
                                set: { waveformVADDraftSettings.dynamicPeakFactor = Float($0) }
                            ),
                            range: 0.05...0.50,
                            step: 0.01,
                            format: { String(format: "%.2f", $0) },
                            accessibilityID: "slider.settings.waveform_vad.peak_factor"
                        )
                    }
                }
                .frame(maxHeight: min(horizontalSizeClass == .compact ? 420 : 500, 500))

                HStack(spacing: 8) {
                    settingsFooterButton(
                        title: uiText(AppUIStrings.settingsDefaultTitle),
                        accessibilityID: "button.settings.waveform_vad.advanced.default",
                        isProminent: false
                    ) {
                        waveformVADDraftSettings = .default
                    }

                    settingsFooterButton(
                        title: uiText(AppUIStrings.settingsSaveTitle),
                        accessibilityID: "button.settings.waveform_vad.advanced.save",
                        isProminent: true
                    ) {
                        waveformVADDraftSettings = waveformVADDraftSettings.normalized
                        waveformVADDraftSelectionMode = .custom
                        isWaveformVADAdvancedPresented = false
                        // Advanced-only mode: persist the draft to real settings
                        // before returning to the VAD menu (the normal footer save
                        // is unreachable while the base card is hidden).
                        if opensWaveformVADAdvancedOnAppear {
                            onChange(effectiveSettingsForSave.normalized)
                        }
                        dismissSettingsIfAdvancedOnly()
                    }

                    Spacer(minLength: 0)
                }
            }
            .padding(Metrics.panelPadding)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 340 : 520, 520), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(11)
        .accessibilityIdentifier("popup.settings.waveform_vad.advanced")
    }

    func waveformVADSegmentedRow(
        title: String,
        selection: Binding<Int>,
        options: [Int],
        accessibilityID: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            settingsSegmentedControl(
                selection: selection,
                options: options.map {
                    SettingsSegmentedOption(value: $0, title: "\($0)")
                },
                accessibilityID: accessibilityID
            )
        }
    }

    func waveformVADAdvancedSliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        format: @escaping (Double) -> String,
        accessibilityID: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                Spacer(minLength: 8)

                Text(format(value.wrappedValue))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }

            Slider(value: value, in: range, step: step)
                .tint(editorInterfaceSettings.palette.accentPrimaryStroke)
                .accessibilityIdentifier(accessibilityID)
        }
    }

    @ViewBuilder
    func infoPopupOverlay(_ info: SettingsInfoPopupContent) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture { activeInfoPopup = nil }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(info.title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        activeInfoPopup = nil
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.info.close")
                }

                Text(info.detail)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 320 : 420, 420), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.info")
    }

    @ViewBuilder
    func internalSettingsOverlay(_ configuration: InternalBuildConfiguration) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture { isInternalSettingsPresented = false }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(uiText(AppUIStrings.internalSettingsPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        isInternalSettingsPresented = false
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.internal.close")
                }

                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.internalSettingsProductSurfaceTitle),
                        detail: uiText(AppUIStrings.internalSettingsProductSurfaceDetail)
                    )

                    settingsSegmentedControl(
                        selection: Binding(
                            get: { configuration.productSurfaceMode },
                            set: { onUpdateInternalProductSurfaceMode($0) }
                        ),
                        options: [
                            SettingsSegmentedOption(
                                value: .release,
                                title: uiText(AppUIStrings.internalSettingsReleaseModeTitle)
                            ),
                            SettingsSegmentedOption(
                                value: .beta,
                                title: uiText(AppUIStrings.internalSettingsBetaModeTitle)
                            )
                        ],
                        accessibilityID: "picker.settings.internal.product_surface"
                    )
                }

                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.internalSettingsAccessModeTitle),
                        detail: uiText(AppUIStrings.internalSettingsAccessModeDetail)
                    )

                    settingsSegmentedControl(
                        selection: Binding(
                            get: { configuration.accessMode },
                            set: { onUpdateInternalAccessMode($0) }
                        ),
                        options: [
                            SettingsSegmentedOption(
                                value: .free,
                                title: uiText(AppUIStrings.internalSettingsFreeModeTitle)
                            ),
                            SettingsSegmentedOption(
                                value: .paid,
                                title: uiText(AppUIStrings.internalSettingsPaidModeTitle)
                            )
                        ],
                        accessibilityID: "picker.settings.internal.access_mode"
                    )
                }

                HStack {
                    settingsFooterButton(
                        title: uiText(AppUIStrings.internalSettingsResetTitle),
                        accessibilityID: "button.settings.internal.reset",
                        isProminent: false
                    ) {
                        onResetInternalBuildConfiguration()
                    }

                    Spacer()
                }
            }
            .padding(10)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 320 : 420, 420), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.internal")
    }
}
