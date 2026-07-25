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

    var magnetSnappingToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsMagnetSnappingTitle),
            detail: uiText(AppUIStrings.settingsMagnetSnappingDetail),
            isOn: settings.enableMagnetSnapping,
            accessibilityID: "toggle.settings.enable_magnet_snapping"
        ) {
            onChange(settings.updatingEnableMagnetSnapping(!settings.enableMagnetSnapping))
        }
    }

    var magnetSnappingStrengthRow: some View {
        let strengthBinding = Binding<Double>(
            get: { Double(settings.displayedMagnetSnappingStrengthStep) },
            set: { newValue in
                onChange(settings.updatingDisplayedMagnetSnappingStrengthStep(Int(newValue.rounded())))
            }
        )
        return sliderValueRow(
            title: uiText(AppUIStrings.settingsMagnetSnappingStrengthTitle),
            detail: uiText(AppUIStrings.settingsMagnetSnappingStrengthDetail),
            value: strengthBinding,
            range: Double(EditorInterfaceSettings.minimumDisplayedMagnetSnappingStrengthStep)...Double(EditorInterfaceSettings.maximumDisplayedMagnetSnappingStrengthStep),
            step: 1,
            valueText: magnetSnappingStrengthDisplayValue,
            minLabel: "-10",
            maxLabel: "+10",
            accessibilityID: "slider.settings.magnet_snapping_strength"
        )
        .opacity(settings.enableMagnetSnapping ? 1 : 0.5)
        .disabled(!settings.enableMagnetSnapping)
    }

    var trackpadHorizontalSensitivityRow: some View {
        sliderValueRow(
            title: uiText(AppUIStrings.settingsTrackpadHorizontalSensitivityTitle),
            detail: uiText(AppUIStrings.settingsTrackpadHorizontalSensitivityDetail),
            value: Binding(
                get: { settings.trackpadHorizontalSensitivityStep },
                set: { onChange(settings.updatingTrackpadHorizontalSensitivityStep($0)) }
            ),
            range: EditorInterfaceSettings.minimumTrackpadHorizontalSensitivityStep...EditorInterfaceSettings.maximumTrackpadHorizontalSensitivityStep,
            step: EditorInterfaceSettings.trackpadHorizontalSensitivityStepInterval,
            valueText: trackpadHorizontalSensitivityDisplayValue,
            minLabel: String(format: "%.0f", EditorInterfaceSettings.minimumTrackpadHorizontalSensitivityStep),
            maxLabel: String(format: "+%.0f", EditorInterfaceSettings.maximumTrackpadHorizontalSensitivityStep),
            accessibilityID: "picker.settings.trackpad_horizontal_sensitivity",
            valueWidth: 125
        )
    }

    var trackpadToolColumnSideRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsTrackpadToolColumnSideTitle),
            detail: uiText(AppUIStrings.settingsTrackpadToolColumnSideDetail),
            selection: Binding(
                get: { settings.trackpadToolColumnSide },
                set: { onChange(settings.updatingTrackpadToolColumnSide($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .left,
                    title: uiText(AppUIStrings.settingsTrackpadToolColumnSideLeftTitle)
                ),
                SettingsSegmentedOption(
                    value: .right,
                    title: uiText(AppUIStrings.settingsTrackpadToolColumnSideRightTitle)
                )
            ],
            accessibilityID: "picker.settings.trackpad_tool_column_side",
            maxControlWidth: 210
        )
    }

    var accentThemeRow: AnyView {
        AnyView(
            menuSettingRow(
                title: uiText(AppUIStrings.settingsAccentThemeTitle),
                detail: uiText(AppUIStrings.settingsAccentThemeDetail)
            ) {
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.fixed(48), spacing: 6),
                        count: 5
                    ),
                    spacing: 4
                ) {
                    ForEach(EditorAccentTheme.allCases, id: \.self) { theme in
                        accentThemeSwatch(theme)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("picker.settings.accent_theme")
            }
        )
    }

    private func accentThemeSwatch(_ theme: EditorAccentTheme) -> AnyView {
        let isSelected = settings.accentTheme == theme
        let palette = editorInterfaceSettings.palette
        return AnyView(
            Button {
                onChange(settings.updatingAccentTheme(theme))
            } label: {
                HStack(spacing: 0) {
                    ForEach(Array(theme.previewColors.enumerated()), id: \.offset) { _, color in
                        Rectangle().fill(color)
                    }
                }
                    .frame(width: 36, height: 24)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(palette.primaryText, lineWidth: isSelected ? 2 : 0)
                            .padding(-3)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(palette.border, lineWidth: 1)
                    )
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: appearanceBadgeSystemName(for: theme))
                            .font(.system(size: 8, weight: .black))
                            .foregroundStyle(appearanceBadgeForeground(for: theme))
                            .frame(width: 13, height: 13)
                            .background(appearanceBadgeBackground(for: theme))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(palette.border, lineWidth: 0.5))
                            .offset(x: 3, y: 3)
                            .accessibilityHidden(true)
                    }
                    .frame(width: 44, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(uiText(accentThemeDisplayName(theme)))
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            .accessibilityIdentifier("button.settings.accent_theme.\(theme.rawValue)")
        )
    }

    private func appearanceBadgeSystemName(for theme: EditorAccentTheme) -> String {
        switch theme.appearanceFamily {
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        case .contrast: return "circle.lefthalf.filled"
        }
    }

    private func appearanceBadgeForeground(for theme: EditorAccentTheme) -> Color {
        switch theme.appearanceFamily {
        case .dark: return .white
        case .light: return .black
        case .contrast: return theme.prefersLightAppearance ? .black : .white
        }
    }

    private func appearanceBadgeBackground(for theme: EditorAccentTheme) -> Color {
        switch theme.appearanceFamily {
        case .dark: return Color.black.opacity(0.88)
        case .light: return Color.white.opacity(0.94)
        case .contrast:
            return theme.prefersLightAppearance
                ? Color.white.opacity(0.94)
                : Color.black.opacity(0.88)
        }
    }

    private func accentThemeDisplayName(_ theme: EditorAccentTheme) -> String {
        switch theme {
        case .blue: return AppUIStrings.settingsAccentThemeBlueTitle
        case .orange: return AppUIStrings.settingsAccentThemeOrangeTitle
        case .green: return AppUIStrings.settingsAccentThemeGreenTitle
        case .yellow: return AppUIStrings.settingsAccentThemeYellowTitle
        case .arcticBlue: return AppUIStrings.settingsAccentThemeArcticBlueTitle
        case .rosePaper: return AppUIStrings.settingsAccentThemeRosePaperTitle
        case .sageStudio: return AppUIStrings.settingsAccentThemeSageStudioTitle
        case .warmSand: return AppUIStrings.settingsAccentThemeWarmSandTitle
        case .auroraContrast: return AppUIStrings.settingsAccentThemeAuroraContrastTitle
        case .monoContrast: return AppUIStrings.settingsAccentThemeMonoContrastTitle
        }
    }

    var zoomWindowDurationRow: some View {
        sliderValueRow(
            title: uiText(AppUIStrings.settingsZoomWindowDurationTitle),
            detail: uiText(AppUIStrings.settingsZoomWindowDurationDetail),
            value: Binding(
                get: { settings.zoomWindowDurationSeconds },
                set: { onChange(settings.updatingZoomWindowDurationSeconds($0)) }
            ),
            range: EditorInterfaceSettings.minimumZoomWindowDurationSeconds...EditorInterfaceSettings.maximumZoomWindowDurationSeconds,
            step: EditorInterfaceSettings.zoomWindowDurationStepSeconds,
            valueText: settings.zoomWindowDurationDisplayText,
            minLabel: "\(Int(EditorInterfaceSettings.minimumZoomWindowDurationSeconds))s",
            maxLabel: "\(Int(EditorInterfaceSettings.maximumZoomWindowDurationSeconds))s",
            accessibilityID: "slider.settings.zoom_window_duration",
            valueWidth: 54
        )
    }

    var playbackWidgetPositionRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsPlaybackWidgetPositionTitle),
            detail: uiText(AppUIStrings.settingsPlaybackWidgetPositionDetail),
            selection: Binding(
                get: { settings.playbackWidgetPosition },
                set: { onChange(settings.updatingPlaybackWidgetPosition($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .bottomOfTouchpad,
                    title: uiText(AppUIStrings.settingsPlaybackWidgetPositionBottomTitle)
                ),
                SettingsSegmentedOption(
                    value: .topOfTouchpad,
                    title: uiText(AppUIStrings.settingsPlaybackWidgetPositionTopTitle)
                )
            ],
            accessibilityID: "picker.settings.playback_widget_position",
            maxControlWidth: 210
        )
    }

    var portraitKeyboardPositionRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsPortraitKeyboardPositionTitle),
            detail: uiText(AppUIStrings.settingsPortraitKeyboardPositionDetail),
            selection: Binding(
                get: { settings.portraitKeyboardPosition },
                set: { onChange(settings.updatingPortraitKeyboardPosition($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .belowTrackpad,
                    title: uiText(AppUIStrings.settingsPortraitKeyboardBottomTitle)
                ),
                SettingsSegmentedOption(
                    value: .aboveTrackpad,
                    title: uiText(AppUIStrings.settingsPortraitKeyboardTopTitle)
                )
            ],
            accessibilityID: "picker.settings.portrait_keyboard_position",
            maxControlWidth: 260
        )
    }

    var timeFrameWidgetToggle: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsTimeFrameWidgetTitle),
            detail: uiText(AppUIStrings.settingsTimeFrameWidgetDetail),
            selection: Binding(
                get: { settings.timeFrameWidgetLocation },
                set: { onChange(settings.updatingTimeFrameWidgetLocation($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .playhead,
                    title: uiText(AppUIStrings.settingsTimeFrameWidgetPlayheadTitle)
                ),
                SettingsSegmentedOption(
                    value: .videoWidget,
                    title: uiText(AppUIStrings.settingsTimeFrameWidgetVideoTitle)
                )
            ],
            accessibilityID: "picker.settings.time_frame_widget_location",
            maxControlWidth: 260
        )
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

    var subtitleStartTimeToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsSubtitleStartTimeTitle),
            detail: uiText(AppUIStrings.settingsSubtitleStartTimeDetail),
            isOn: settings.showsSubtitleStartTime,
            accessibilityID: "toggle.settings.shows_subtitle_start_time"
        ) {
            onChange(settings.updatingShowsSubtitleStartTime(!settings.showsSubtitleStartTime))
        }
    }

    var subtitleEndTimeToggle: some View {
        // Owner B2 cascade: the end toggle is only actionable while the start
        // time is shown.
        settingToggleRow(
            title: uiText(AppUIStrings.settingsSubtitleEndTimeTitle),
            detail: uiText(AppUIStrings.settingsSubtitleEndTimeDetail),
            isOn: settings.resolvedShowsSubtitleEndTime,
            accessibilityID: "toggle.settings.shows_subtitle_end_time"
        ) {
            onChange(settings.updatingShowsSubtitleEndTime(!settings.showsSubtitleEndTime))
        }
        .disabled(!settings.showsSubtitleStartTime)
        .opacity(settings.showsSubtitleStartTime ? 1 : 0.4)
    }

    var subtitleTimeFormatRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsSubtitleTimeFormatTitle),
            detail: uiText(AppUIStrings.settingsSubtitleTimeFormatDetail),
            selection: Binding(
                get: { settings.subtitleTimeDisplayFormat },
                set: { onChange(settings.updatingSubtitleTimeDisplayFormat($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .clock,
                    title: uiText(AppUIStrings.settingsSubtitleTimeFormatClockTitle)
                ),
                SettingsSegmentedOption(
                    value: .frame,
                    title: uiText(AppUIStrings.settingsSubtitleTimeFormatFrameTitle)
                )
            ],
            accessibilityID: "picker.settings.subtitle_time_format",
            maxControlWidth: 210
        )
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

    var playheadSliceActionRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsPlayheadSliceActionTitle),
            detail: uiText(AppUIStrings.settingsPlayheadSliceActionDetail),
            selection: Binding(
                get: { settings.playheadSliceAction },
                set: { onChange(settings.updatingPlayheadSliceAction($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .clip,
                    title: uiText(AppUIStrings.settingsPlayheadSliceActionClipTitle)
                ),
                SettingsSegmentedOption(
                    value: .subtitle,
                    title: uiText(AppUIStrings.settingsPlayheadSliceActionSubtitleTitle)
                )
            ],
            accessibilityID: "picker.settings.playhead_slice_action",
            maxControlWidth: 210
        )
    }

    var temporaryStorageRow: some View {
        settingCard {
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(
                    title: uiText(AppUIStrings.settingsTemporaryStorageTitle),
                    detail: uiText(AppUIStrings.settingsTemporaryStorageDetail)
                )

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(temporaryStorageUsageDisplayText)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .accessibilityIdentifier("label.settings.temporary_storage.usage")
                    Text(temporaryStorageFileCountText)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityIdentifier("label.settings.temporary_storage.file_count")
                }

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

    /// Owner-approved storage-cleanup UI: shows installed recognition-model usage
    /// (models are the app's largest storage category — e.g. Large-v3 ≈ 626MB) and
    /// deletes every installed model except the selected one. Explicit action only;
    /// the deletion path also removes HuggingFace download staging.
    var modelStorageRow: some View {
        settingCard {
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(
                    title: uiText(AppUIStrings.settingsModelStorageTitle),
                    detail: uiText(AppUIStrings.settingsModelStorageDetail)
                )

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(modelStorageUsageDisplayText)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .accessibilityIdentifier("label.settings.model_storage.usage")
                    Text(appUILocalization.text(AppUIStrings.settingsModelStorageInstalledTemplate, replacements: ["{count}": "\(whisperModelStorageSummary.installedModelCount)"]))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityIdentifier("label.settings.model_storage.installed_count")
                }

                Button(action: onDeleteUnusedWhisperModels) {
                    Text(uiText(AppUIStrings.settingsModelStorageDeleteUnusedTitle))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(
                            whisperModelStorageSummary.unusedModelIDs.isEmpty
                                ? editorInterfaceSettings.palette.mutedText
                                : editorInterfaceSettings.palette.primaryText
                        )
                        .padding(.horizontal, 8)
                        .frame(height: Metrics.footerButtonHeight)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(whisperModelStorageSummary.unusedModelIDs.isEmpty)
                .accessibilityIdentifier("button.settings.model_storage.delete_unused")
            }
        }
    }

    var modelStorageUsageDisplayText: String {
        ByteCountFormatter.string(
            fromByteCount: Int64(whisperModelStorageSummary.totalInstalledByteCount),
            countStyle: .file
        )
    }


    var diagnosticsLogExportRow: some View {
        Group {
            if showsDiagnosticsLogExport {
                menuSettingRow(
                    title: uiText(AppUIStrings.settingsDiagnosticsLogExportTitle),
                    detail: uiText(AppUIStrings.settingsDiagnosticsLogExportDetail)
                ) {
                    Button(action: onPrepareDiagnosticsLogPackage) {
                        HStack(spacing: 10) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                            Text(uiText(AppUIStrings.settingsDiagnosticsLogExportActionTitle))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.send_logs")
                }
            }
        }
    }

    var subtitleLearningRow: some View {
        menuSettingRow(
            title: uiText("Subtitle Learning"),
            detail: uiText("Train per-language caption policies, edit correction rules, and prepare bilingual exports.")
        ) {
            Button(action: onOpenSubtitleLearning) {
                HStack(spacing: 10) {
                    Image(systemName: "text.badge.checkmark")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                    Text(uiText("Open"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.settings.subtitle_learning")
        }
    }

    var waveformFloorRow: some View {
        let floorBinding = Binding<Double>(
            get: { settings.waveformFloor },
            set: { newValue in
                var copy = settings
                copy.waveformFloor = newValue
                onChange(copy.normalized)
            }
        )
        return sliderValueRow(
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
    }

    var waveformHeightRow: some View {
        let heightBinding = Binding<Double>(
            get: { settings.waveformHeightScale },
            set: { newValue in
                var copy = settings
                copy.waveformHeightScale = newValue
                onChange(copy.normalized)
            }
        )

        return sliderValueRow(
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
    }

    var voiceInputLocaleRow: some View {
        menuSettingRow(
            title: uiText(AppUIStrings.settingsVoiceInputLanguageTitle),
            detail: uiText(AppUIStrings.settingsVoiceInputLanguageDetail)
        ) {
            Menu {
                ForEach(voiceInputLocaleOptions) { option in
                    Button(uiText(option.label)) {
                        onChange(settings.updatingVoiceInputLocaleIdentifier(option.id.isEmpty ? nil : option.id))
                    }
                }
            } label: {
                HStack {
                    Text(uiText(selectedVoiceInputLocaleOption.label))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                }
                .padding(.horizontal, 10)
                .frame(width: 168)
                .frame(height: Metrics.valueBadgeHeight)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            }
            .accessibilityIdentifier("picker.settings.voice_input_locale")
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

    var magnetSnappingStrengthDisplayValue: String {
        let step = settings.displayedMagnetSnappingStrengthStep
        if step == 0 {
            return "0"
        }
        return step > 0 ? "+\(step)" : "\(step)"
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

    var controlCategoryContent: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            trackpadDirectionToggle
            magnetSnappingToggle
            magnetSnappingStrengthRow
            trackpadHorizontalSensitivityRow
            trackpadToolColumnSideRow
            zoomWindowDurationRow
            playheadSliceActionRow
        }
    }

    var displayCategoryContent: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            displayAppearanceSection
            displaySubtitleSection
            displayWaveformSection
        }
    }

    /// Keep the Display tab split into small result-builder trees. Adding the
    /// accent picker made the former single VStack deeply instantiate all ten
    /// heterogeneous rows at once, which overflowed Swift's generic metadata
    /// resolver on physical iPad when the tab first appeared.
    private var displayAppearanceSection: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            accentThemeRow
            playbackWidgetPositionRow
            portraitKeyboardPositionRow
            timeFrameWidgetToggle
            subtitlePreviewWidgetToggle
        }
    }

    private var displaySubtitleSection: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            subtitleStartTimeToggle
            subtitleEndTimeToggle
            subtitleTimeFormatRow
            textSizeRow
        }
    }

    @ViewBuilder
    private var displayWaveformSection: some View {
        if !showsVoiceSettings {
            VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
                waveformFloorRow
                waveformHeightRow
            }
        }
    }

    var speechCategoryContent: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            waveformFloorRow
            waveformHeightRow
            vadSettingsSection
            speakerRecognitionToggle
            speakerLearningToggle
            voiceSettingsCompactSection
        }
     }

    var systemCategoryContent: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            voiceInputLocaleRow
            if SubtitleLearningFeature.isEnabled {
                subtitleLearningRow
            }
            temporaryStorageRow
            modelStorageRow
            diagnosticsLogExportRow
            speakerSettingsSection
            videoExportSettingsSection
        }
    }

}
