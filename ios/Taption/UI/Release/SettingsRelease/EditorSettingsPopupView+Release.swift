import SwiftUI

extension EditorSettingsPopupView {
    var trackpadDirectionToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsInvertTrackpadDirectionTitle),
            detail: uiText(AppUIStrings.settingsInvertTrackpadDirectionDetail),
            isOn: settings.invertsTrackpadDirection,
            accessibilityID: "toggle.settings.invert_trackpad_direction"
        ) {
            onChange(settings.toggledTrackpadDirection())
        }
    }

    var trackpadHorizontalSensitivityRow: some View {
        steppedValueRow(
            title: uiText(AppUIStrings.settingsTrackpadHorizontalSensitivityTitle),
            detail: uiText(AppUIStrings.settingsTrackpadHorizontalSensitivityDetail),
            valueText: trackpadHorizontalSensitivityDisplayValue,
            valueMinWidth: 120,
            decreaseAccessibilityID: "button.settings.trackpad_horizontal_sensitivity.decrease",
            increaseAccessibilityID: "button.settings.trackpad_horizontal_sensitivity.increase",
            isDecreaseEnabled: settings.trackpadHorizontalSensitivityStep > EditorInterfaceSettings.minimumTrackpadHorizontalSensitivityStep,
            isIncreaseEnabled: settings.trackpadHorizontalSensitivityStep < EditorInterfaceSettings.maximumTrackpadHorizontalSensitivityStep
        ) {
            onChange(
                settings.steppingTrackpadHorizontalSensitivity(
                    -EditorInterfaceSettings.trackpadHorizontalSensitivityStepInterval
                )
            )
        } onIncrease: {
            onChange(
                settings.steppingTrackpadHorizontalSensitivity(
                    EditorInterfaceSettings.trackpadHorizontalSensitivityStepInterval
                )
            )
        }
    }

    var trackpadToolColumnSideRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsTrackpadToolColumnSideTitle),
                detail: uiText(AppUIStrings.settingsTrackpadToolColumnSideDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsTrackpadToolColumnSideTitle),
                selection: Binding(
                    get: { settings.trackpadToolColumnSide },
                    set: { onChange(settings.updatingTrackpadToolColumnSide($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsTrackpadToolColumnSideLeftTitle))
                    .tag(EditorInterfaceSettings.TrackpadToolColumnSide.left)
                Text(uiText(AppUIStrings.settingsTrackpadToolColumnSideRightTitle))
                    .tag(EditorInterfaceSettings.TrackpadToolColumnSide.right)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.trackpad_tool_column_side")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    var playbackWidgetPositionRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsPlaybackWidgetPositionTitle),
                detail: uiText(AppUIStrings.settingsPlaybackWidgetPositionDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsPlaybackWidgetPositionTitle),
                selection: Binding(
                    get: { settings.playbackWidgetPosition },
                    set: { onChange(settings.updatingPlaybackWidgetPosition($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsPlaybackWidgetPositionBottomTitle))
                    .tag(EditorInterfaceSettings.PlaybackWidgetPosition.bottomOfTouchpad)
                Text(uiText(AppUIStrings.settingsPlaybackWidgetPositionTopTitle))
                    .tag(EditorInterfaceSettings.PlaybackWidgetPosition.topOfTouchpad)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.playback_widget_position")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    var timeFrameWidgetToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsTimeFrameWidgetTitle),
            detail: uiText(AppUIStrings.settingsTimeFrameWidgetDetail),
            isOn: settings.showsTimeFrameWidget,
            accessibilityID: "toggle.settings.shows_time_frame_widget"
        ) {
            onChange(settings.updatingShowsTimeFrameWidget(!settings.showsTimeFrameWidget))
        }
    }

    var subtitlePreviewWidgetToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsSubtitlePreviewWidgetTitle),
            detail: uiText(AppUIStrings.settingsSubtitlePreviewWidgetDetail),
            isOn: settings.showsSubtitlePreviewWidget,
            accessibilityID: "toggle.settings.shows_subtitle_preview_widget"
        ) {
            onChange(settings.updatingShowsSubtitlePreviewWidget(!settings.showsSubtitlePreviewWidget))
        }
    }

    var textSizeRow: some View {
        let textSizeBinding = Binding<Double>(
            get: { Double(settings.displayedTextSizeStep) },
            set: { newValue in
                let step = Int(newValue.rounded())
                onChange(settings.updatingDisplayedTextSizeStep(step))
            }
        )
        return sliderValueRow(
            title: uiText(AppUIStrings.settingsTextSizeTitle),
            detail: combinedInfoDetail(
                uiText(AppUIStrings.settingsTextSizeDetail),
                extraDetail: uiText(AppUIStrings.settingsFooterNote)
            ),
            value: textSizeBinding,
            range: Double(EditorInterfaceSettings.minimumDisplayedTextSizeStep)...Double(EditorInterfaceSettings.maximumDisplayedTextSizeStep),
            step: 1,
            valueText: textSizeDisplayValue,
            minLabel: "-5",
            maxLabel: "+5",
            accessibilityID: "slider.settings.text_size"
        )
    }

    var diamondHandlePositionRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsDiamondHandlePositionTitle),
                detail: uiText(AppUIStrings.settingsDiamondHandlePositionDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsDiamondHandlePositionTitle),
                selection: Binding(
                    get: { settings.diamondHandlePosition },
                    set: { onChange(settings.updatingDiamondHandlePosition($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsDiamondHandlePositionAboveTitle))
                    .tag(EditorInterfaceSettings.DiamondHandlePosition.above)
                Text(uiText(AppUIStrings.settingsDiamondHandlePositionBelowTitle))
                    .tag(EditorInterfaceSettings.DiamondHandlePosition.below)
                Text(uiText(AppUIStrings.settingsDiamondHandlePositionBothTitle))
                    .tag(EditorInterfaceSettings.DiamondHandlePosition.both)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.diamond_handle_position")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    var temporaryStorageRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsTemporaryStorageTitle),
                detail: uiText(AppUIStrings.settingsTemporaryStorageDetail)
            )

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(temporaryStorageUsageDisplayText)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(temporaryStorageFileCountText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)

                    Button(action: onRefreshTemporaryWorkspaceUsage) {
                        Text(uiText(AppUIStrings.settingsTemporaryStorageRefreshTitle))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 8)
                            .frame(height: Metrics.footerButtonHeight)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.temporary_storage.refresh")

                    Button(action: onClearTemporaryWorkspace) {
                        Text(uiText(AppUIStrings.clearCacheMenuTitle))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 8)
                            .frame(height: Metrics.footerButtonHeight)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.temporary_storage.clear")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Metrics.panelPadding)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    var adPrivacyOptionsRow: some View {
        Group {
            if showsAdPrivacyOptions {
                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.settingsAdPrivacyOptionsTitle),
                        detail: uiText(AppUIStrings.settingsAdPrivacyOptionsDetail)
                    )

                    Button(action: onOpenAdPrivacyOptions) {
                        HStack(spacing: 10) {
                            Image(systemName: "hand.raised.square")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                            Text(uiText(AppUIStrings.settingsAdPrivacyOptionsActionTitle))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                            Spacer(minLength: 8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .frame(height: 40)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.ad_privacy_options")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(10)
                .background(editorInterfaceSettings.palette.panelBackgroundAlt)
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            }
        }
    }

    var waveformControlsRow: some View {
        let floorBinding = Binding<Double>(
            get: { settings.waveformFloor },
            set: { newValue in
                var copy = settings
                copy.waveformFloor = newValue
                onChange(copy.normalized)
            }
        )
        let heightBinding = Binding<Double>(
            get: { settings.waveformHeightScale },
            set: { newValue in
                var copy = settings
                copy.waveformHeightScale = newValue
                onChange(copy.normalized)
            }
        )

        return VStack(alignment: .leading, spacing: 12) {
            waveformCompactSlider(
                title: uiText(AppUIStrings.settingsWaveformFloorTitle),
                detail: uiText(AppUIStrings.settingsWaveformFloorDetail),
                value: floorBinding,
                range: EditorInterfaceSettings.minimumWaveformFloor...EditorInterfaceSettings.maximumWaveformFloor,
                step: 0.05,
                valueText: "\(settings.waveformFloorPercent)%",
                minLabel: "0%",
                maxLabel: "90%",
                accessibilityID: "slider.settings.waveform_floor"
            )

            waveformCompactSlider(
                title: uiText(AppUIStrings.settingsWaveformHeightTitle),
                detail: uiText(AppUIStrings.settingsWaveformHeightDetail),
                value: heightBinding,
                range: EditorInterfaceSettings.minimumWaveformHeightScale...EditorInterfaceSettings.maximumWaveformHeightScale,
                step: 0.1,
                valueText: "\(settings.waveformHeightPercent)%",
                minLabel: "50%",
                maxLabel: "200%",
                accessibilityID: "slider.settings.waveform_height"
            )

            VStack(alignment: .leading, spacing: 9) {
                settingHeader(
                    title: uiText(AppUIStrings.settingsWaveformResolutionTitle),
                    detail: uiText(AppUIStrings.settingsWaveformResolutionDetail)
                )

                Picker(
                    uiText(AppUIStrings.settingsWaveformResolutionTitle),
                    selection: Binding(
                        get: { settings.waveformResolution },
                        set: { onChange(settings.updatingWaveformResolution($0)) }
                    )
                ) {
                    Text(uiText(AppUIStrings.settingsWaveformResolutionLowTitle))
                        .tag(EditorInterfaceSettings.WaveformResolution.low)
                    Text(uiText(AppUIStrings.settingsWaveformResolutionStandardTitle))
                        .tag(EditorInterfaceSettings.WaveformResolution.standard)
                    Text(uiText(AppUIStrings.settingsWaveformResolutionHighTitle))
                        .tag(EditorInterfaceSettings.WaveformResolution.high)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("picker.settings.waveform_resolution")
            }

            // VAD settings slots (OCP)
            vadSettingsSection
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
        .accessibilityIdentifier("row.settings.waveform_floor_height")
    }

    func waveformCompactSlider(
        title: String,
        detail: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String,
        minLabel: String,
        maxLabel: String,
        accessibilityID: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 12) {
                Text(minLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)

                Slider(value: value, in: range, step: step)
                    .tint(editorInterfaceSettings.palette.accentPrimary)
                    .accessibilityIdentifier(accessibilityID)

                Text(maxLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)

                Text(valueText)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 50, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            }
        }
    }

    var voiceInputLocaleRow: some View {
        steppedValueRow(
            title: uiText(AppUIStrings.settingsVoiceInputLanguageTitle),
            detail: uiText(AppUIStrings.settingsVoiceInputLanguageDetail),
            valueText: selectedVoiceInputLocaleOption.label,
            valueMinWidth: 144,
            decreaseAccessibilityID: "button.settings.voice_input_locale.previous",
            increaseAccessibilityID: "button.settings.voice_input_locale.next",
            isDecreaseEnabled: selectedVoiceInputLocaleOptionIndex > 0,
            isIncreaseEnabled: selectedVoiceInputLocaleOptionIndex < voiceInputLocaleOptions.count - 1
        ) {
            stepVoiceInputLocaleSelection(-1)
        } onIncrease: {
            stepVoiceInputLocaleSelection(1)
        }
    }

    var voiceInputLocaleOptions: [VoiceInputLocaleOption] {
        [
            VoiceInputLocaleOption(
                id: "",
                label: uiText(AppUIStrings.settingsVoiceInputLanguageAutomaticTitle)
            )
        ] + VoiceInputLocaleCatalog.majorOptions
    }

    var selectedVoiceInputLocaleOptionIndex: Int {
        let currentLocaleIdentifier = settings.voiceInputLocaleIdentifier ?? ""
        return voiceInputLocaleOptions.firstIndex(where: { $0.id == currentLocaleIdentifier }) ?? 0
    }

    var selectedVoiceInputLocaleOption: VoiceInputLocaleOption {
        voiceInputLocaleOptions[selectedVoiceInputLocaleOptionIndex]
    }

    func stepVoiceInputLocaleSelection(_ delta: Int) {
        let nextIndex = min(
            max(selectedVoiceInputLocaleOptionIndex + delta, 0),
            voiceInputLocaleOptions.count - 1
        )
        guard nextIndex != selectedVoiceInputLocaleOptionIndex else { return }
        let nextIdentifier = voiceInputLocaleOptions[nextIndex].id
        onChange(settings.updatingVoiceInputLocaleIdentifier(nextIdentifier.isEmpty ? nil : nextIdentifier))
    }

    var textSizeDisplayValue: String {
        let displayStep = settings.displayedTextSizeStep
        if displayStep == 0 {
            return "0"
        }
        return displayStep > 0 ? "+\(displayStep)" : "\(displayStep)"
    }

    var trackpadHorizontalSensitivityDisplayValue: String {
        let step = settings.trackpadHorizontalSensitivityStep
        let stepText = abs(step) < 0.0001
            ? "0.0"
            : String(format: "%+.1f", step)
        return "\(stepText) / \(String(format: "%.2fx", Double(settings.trackpadHorizontalSensitivityMultiplier)))"
    }

    var temporaryStorageUsageDisplayText: String {
        ByteCountFormatter.string(
            fromByteCount: temporaryWorkspaceUsage.byteCount,
            countStyle: .file
        )
    }

    var temporaryStorageFileCountText: String {
        appUILocalization.text(
            AppUIStrings.settingsTemporaryStorageFilesTemplate,
            replacements: ["{count}": "\(temporaryWorkspaceUsage.fileCount)"]
        )
    }
}
