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

    var trackpadHapticsToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsTrackpadHapticsTitle),
            detail: uiText(AppUIStrings.settingsTrackpadHapticsDetail),
            isOn: settings.trackpadHapticsEnabled,
            accessibilityID: "toggle.settings.trackpad_haptics"
        ) {
            onChange(settings.updatingTrackpadHapticsEnabled(!settings.trackpadHapticsEnabled))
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
            minLabel: String(
                format: "x%.2f",
                EditorInterfaceSettings.trackpadHorizontalSensitivityMultiplier(
                    for: EditorInterfaceSettings.minimumTrackpadHorizontalSensitivityStep
                )
            ),
            maxLabel: String(
                format: "x%.2f",
                EditorInterfaceSettings.trackpadHorizontalSensitivityMultiplier(
                    for: EditorInterfaceSettings.maximumTrackpadHorizontalSensitivityStep
                )
            ),
            accessibilityID: "picker.settings.trackpad_horizontal_sensitivity",
            valueWidth: 125
        )
    }

    var trackpadDetailSearchRateRow: some View {
        sliderValueRow(
            title: uiText(AppUIStrings.settingsTrackpadDetailSearchRateTitle),
            detail: uiText(AppUIStrings.settingsTrackpadDetailSearchRateDetail),
            value: Binding(
                get: { Double(detailSearchRate) },
                set: { newValue in
                    TrackpadPreciseScrubRatePolicy.setConfiguredRate(CGFloat(newValue))
                    detailSearchRate = TrackpadPreciseScrubRatePolicy.initialRate
                }
            ),
            range: 0.1...1,
            step: 0.1,
            valueText: TrackpadPreciseScrubRatePolicy.label(for: detailSearchRate),
            minLabel: "x0.1",
            maxLabel: "x1.0",
            accessibilityID: "slider.settings.trackpad_detail_search_rate",
            valueWidth: 58
        )
        .onAppear {
            detailSearchRate = TrackpadPreciseScrubRatePolicy.initialRate
        }
    }

    var fastSearchMaximumRateRow: some View {
        let minimumRate = Double(EditorInterfaceSettings.minimumFastSearchMaximumRate)
        let maximumRate = Double(EditorInterfaceSettings.maximumFastSearchMaximumRate)
        let maximumRateRange = minimumRate...maximumRate
        return sliderValueRow(
            title: uiText(AppUIStrings.settingsFastSearchMaximumRateTitle),
            detail: uiText(AppUIStrings.settingsFastSearchMaximumRateDetail),
            value: Binding(
                get: { Double(settings.fastSearchMaximumRate) },
                set: { newValue in
                    onChange(
                        settings.updatingFastSearchMaximumRate(
                            Int(newValue.rounded())
                        )
                    )
                }
            ),
            range: maximumRateRange,
            step: 1,
            valueText: "x\(settings.fastSearchMaximumRate)",
            minLabel: "x\(EditorInterfaceSettings.minimumFastSearchMaximumRate)",
            maxLabel: "x\(EditorInterfaceSettings.maximumFastSearchMaximumRate)",
            accessibilityID: "slider.settings.fast_search_maximum_rate",
            valueWidth: 58
        )
    }


    var accentThemeRow: AnyView {
        AnyView(
            settingCard {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        settingHeader(
                            title: uiText(AppUIStrings.settingsAccentThemeTitle),
                            detail: uiText(AppUIStrings.settingsAccentThemeDetail)
                        )
                        Text(uiText(accentThemeDisplayName(settings.accentTheme)))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    }
                    .frame(minWidth: 118, alignment: .leading)

                    Spacer(minLength: 8)

                    VStack(alignment: .leading, spacing: 6) {
                        accentThemeSwatchRow(EditorAccentTheme.darkThemes)
                        accentThemeSwatchRow(EditorAccentTheme.lightThemes)
                        accentThemeSwatchRow(EditorAccentTheme.splitThemes)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("picker.settings.accent_theme")
                }
            }
        )
    }

    private func accentThemeSwatchRow(_ themes: [EditorAccentTheme]) -> some View {
        HStack(spacing: 6) {
            ForEach(themes, id: \.self) { theme in
                accentThemeSwatch(theme)
            }
        }
    }

    private func accentThemeSwatch(_ theme: EditorAccentTheme) -> AnyView {
        let isSelected = settings.accentTheme == theme
        let palette = editorInterfaceSettings.palette
        let preview = theme.previewColors
        return AnyView(
            Button {
                onChange(settings.updatingAccentTheme(theme))
            } label: {
                ZStack {
                    VStack(spacing: 0) {
                        Rectangle().fill(preview[0])
                        Rectangle().fill(preview[1])
                    }

                    Circle()
                        .fill(preview[2])
                        .frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Color.white.opacity(0.78), lineWidth: 1))
                        .padding(.trailing, 2)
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
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(appearanceBadgeForeground(for: theme))
                            .frame(width: 16, height: 16)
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
        case .split: return "circle.lefthalf.filled"
        }
    }

    private func appearanceBadgeForeground(for theme: EditorAccentTheme) -> Color {
        switch theme.appearanceFamily {
        case .dark: return .white
        case .light: return .black
        case .split: return theme.prefersLightAppearance ? .black : .white
        }
    }

    private func appearanceBadgeBackground(for theme: EditorAccentTheme) -> Color {
        switch theme.appearanceFamily {
        case .dark: return Color.black.opacity(0.88)
        case .light: return Color.white.opacity(0.94)
        case .split:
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
        case .violetNoir: return AppUIStrings.settingsAccentThemeVioletNoirTitle
        case .arcticBlue: return AppUIStrings.settingsAccentThemeArcticBlueTitle
        case .rosePaper: return AppUIStrings.settingsAccentThemeRosePaperTitle
        case .sageStudio: return AppUIStrings.settingsAccentThemeSageStudioTitle
        case .warmSand: return AppUIStrings.settingsAccentThemeWarmSandTitle
        case .lavenderFog: return AppUIStrings.settingsAccentThemeLavenderFogTitle
        case .auroraContrast: return AppUIStrings.settingsAccentThemeAuroraContrastTitle
        case .fluorescentSplit: return AppUIStrings.settingsAccentThemeFluorescentSplitTitle
        case .neonSplit: return AppUIStrings.settingsAccentThemeNeonSplitTitle
        case .monoContrast: return AppUIStrings.settingsAccentThemeMonoContrastTitle
        case .cobaltSplit: return AppUIStrings.settingsAccentThemeCobaltSplitTitle
        case .watercolorSplit: return AppUIStrings.settingsAccentThemeWatercolorSplitTitle
        case .amberShieldLight: return AppUIStrings.settingsAccentThemeAmberShieldLightTitle
        case .amberShieldDark: return AppUIStrings.settingsAccentThemeAmberShieldDarkTitle
        case .blueprintDark: return AppUIStrings.settingsAccentThemeBlueprintDarkTitle
        case .pastelMonoLight: return AppUIStrings.settingsAccentThemePastelMonoLightTitle
        case .pastelSkySplit: return AppUIStrings.settingsAccentThemePastelSkySplitTitle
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

    var subtitleEditLogToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsSubtitleEditLogTitle),
            detail: uiText(AppUIStrings.settingsSubtitleEditLogDetail),
            isOn: settings.showsSubtitleEditLog,
            accessibilityID: "toggle.settings.shows_subtitle_edit_log"
        ) {
            onChange(settings.updatingShowsSubtitleEditLog(!settings.showsSubtitleEditLog))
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
            maxControlWidth: 260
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
                        .font(.system(
                            size: TaptionTypographyMetrics.timecodeFontSize,
                            weight: .semibold,
                            design: .monospaced
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .accessibilityIdentifier("label.settings.temporary_storage.usage")
                    Text(temporaryStorageFileCountText)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityIdentifier("label.settings.temporary_storage.file_count")
                    Text(temporaryStorageLogicalAllocatedText)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityIdentifier("label.settings.temporary_storage.logical_allocated")
                    if temporaryWorkspaceUsage.e5rtPurgeDeferred {
                        Text(uiText(AppUIStrings.settingsTemporaryStorageDeferredE5RTTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                            .accessibilityIdentifier("label.settings.temporary_storage.e5rt_deferred")
                    }
                }

                Button(action: onRefreshTemporaryWorkspaceUsage) {
                    Text(uiText(AppUIStrings.settingsTemporaryStorageRefreshTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(.horizontal, 8)
                        .frame(height: Metrics.footerButtonHeight)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.border
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.settings.temporary_storage.refresh")

                Button(action: onClearTemporaryWorkspace) {
                    Text(uiText(AppUIStrings.clearCacheMenuTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(.horizontal, 8)
                        .frame(height: Metrics.footerButtonHeight)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.border
                        )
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
                        .font(.system(
                            size: TaptionTypographyMetrics.timecodeFontSize,
                            weight: .semibold,
                            design: .monospaced
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .accessibilityIdentifier("label.settings.model_storage.usage")
                    Text(appUILocalization.text(AppUIStrings.settingsModelStorageInstalledTemplate, replacements: ["{count}": "\(whisperModelStorageSummary.installedModelCount)"]))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityIdentifier("label.settings.model_storage.installed_count")
                }

                Button(action: onDeleteUnusedWhisperModels) {
                    Text(uiText(AppUIStrings.settingsModelStorageDeleteUnusedTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(
                            whisperModelStorageSummary.unusedModelIDs.isEmpty
                                ? editorInterfaceSettings.palette.mutedText
                                : editorInterfaceSettings.palette.primaryText
                        )
                        .padding(.horizontal, 8)
                        .frame(height: Metrics.footerButtonHeight)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.border
                        )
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
                                .font(.system(
                                    size: TaptionTypographyMetrics.standardIconSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                            Text(uiText(AppUIStrings.settingsDiagnosticsLogExportActionTitle))
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.border
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.send_logs")
                }
            }
        }
    }

    /// Owner batch 2026-08-04 stage 1: offline 문제 신고. Builds the same log
    /// package as Send Logs and hands it to the system share sheet, so a public
    /// user can mail/AirDrop it without any backend. The detail line carries the
    /// screen-recording guidance.
    var bugReportRow: some View {
        Group {
            if showsDiagnosticsLogExport {
                menuSettingRow(
                    title: uiText(AppUIStrings.settingsBugReportTitle),
                    detail: uiText(AppUIStrings.settingsBugReportDetail)
                        + " " + uiText(AppUIStrings.bugReportScreenRecordingGuidance)
                ) {
                    Button {
                        onShareBugReport(bugReportShareAnchor)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.bubble")
                                .font(.system(
                                    size: TaptionTypographyMetrics.standardIconSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                            Text(uiText(AppUIStrings.settingsBugReportActionTitle))
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.border
                        )
                    }
                    .buttonStyle(.plain)
                    // iPad anchors the activity popover to this exact rect.
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .global)
                    } action: { frame in
                        bugReportShareAnchor = frame
                    }
                    .accessibilityIdentifier("button.settings.report_problem")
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
                        .font(.system(
                            size: TaptionTypographyMetrics.standardIconSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                    Text(uiText("Open"))
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.border
                )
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
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .medium
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                }
                .padding(.horizontal, 10)
                .frame(width: 168)
                .frame(height: Metrics.valueBadgeHeight)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.border
                )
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
        String(
            format: "x%.2f",
            Double(settings.trackpadHorizontalSensitivityMultiplier)
        )
    }

    var magnetSnappingStrengthDisplayValue: String {
        let step = settings.displayedMagnetSnappingStrengthStep
        if step == 0 {
            return "0"
        }
        return step > 0 ? "+\(step)" : "\(step)"
    }

    var temporaryStorageUsageDisplayText: String {
        appUILocalization.text(
            AppUIStrings.settingsTemporaryStorageReclaimableTemplate,
            replacements: [
                "{bytes}": ByteCountFormatter.string(
                    fromByteCount: temporaryWorkspaceUsage.reclaimableByteCount,
                    countStyle: .file
                )
            ]
        )
    }

    var temporaryStorageLogicalAllocatedText: String {
        appUILocalization.text(
            AppUIStrings.settingsTemporaryStorageLogicalAllocatedTemplate,
            replacements: [
                "{logical}": ByteCountFormatter.string(
                    fromByteCount: temporaryWorkspaceUsage.byteCount,
                    countStyle: .file
                ),
                "{allocated}": ByteCountFormatter.string(
                    fromByteCount: temporaryWorkspaceUsage.allocatedByteCount,
                    countStyle: .file
                )
            ]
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
            trackpadHapticsToggle
            magnetSnappingToggle
            magnetSnappingStrengthRow
            trackpadHorizontalSensitivityRow
            trackpadDetailSearchRateRow
            fastSearchMaximumRateRow
            zoomWindowDurationRow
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
            portraitKeyboardPositionRow
            timeFrameWidgetToggle
            subtitleTimeFormatRow
            subtitlePreviewWidgetToggle
        }
    }

    private var displaySubtitleSection: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            subtitleEditLogToggle
            subtitleStartTimeToggle
            subtitleEndTimeToggle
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

    /// Owner menu merge: VAD, 화자 인식 and 화자 학습 left this category. They
    /// now live only in the merged 자동 자막 menu, in the tab that runs them —
    /// the stores and persisted keys behind them are unchanged.
    var speechCategoryContent: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            waveformFloorRow
            waveformHeightRow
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
            bugReportRow
            speakerSettingsSection
            videoExportSettingsSection
            Button {
                onChange(EditorInterfaceSettings())
            } label: {
                Text(uiText(AppUIStrings.settingsFactoryResetTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.buttonFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.destructiveAccent.opacity(0.5)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.settings.factory_reset")
        }
    }

}
