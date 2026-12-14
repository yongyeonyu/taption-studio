import SwiftUI
import TaptionThemeKit
import UIKit

nonisolated enum CustomThemeHexFieldContrastPolicy {
    static func prefersLightAppearance(
        for customTheme: EditorThemeCustomPalette
    ) -> Bool {
        switch customTheme.splitArrangement {
        case EditorAccentTheme.SplitArrangement.lightUpperDarkLower.rawValue:
            return true
        case EditorAccentTheme.SplitArrangement.darkUpperLightLower.rawValue:
            return false
        default:
            return customTheme.appearanceFamily
                == EditorAccentTheme.AppearanceFamily.light.rawValue
        }
    }
}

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
            accessibilityID: "picker.settings.trackpad_horizontal_sensitivity"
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
            accessibilityID: "slider.settings.trackpad_detail_search_rate"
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
            accessibilityID: "slider.settings.fast_search_maximum_rate"
        )
    }


    var accentThemeRow: AnyView {
        AnyView(
            settingCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: TaptionDesignMetrics.compactSpacing) {
                        settingHeader(
                            title: uiText(AppUIStrings.settingsAccentThemeTitle),
                            detail: uiText(AppUIStrings.settingsAccentThemeDetail)
                        )
                        Spacer(minLength: 8)
                        Text(uiText(accentThemeDisplayName(settings.accentTheme)))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    }

                    customThemeActionRow

                    Rectangle()
                        .fill(editorInterfaceSettings.palette.divider)
                        .frame(height: 1)
                        .accessibilityHidden(true)

                    themeGallerySection(
                        title: AppUIStrings.settingsAccentThemeDarkGroupTitle,
                        themes: EditorAccentTheme.darkThemes
                    )
                    themeGallerySection(
                        title: AppUIStrings.settingsAccentThemeLightGroupTitle,
                        themes: EditorAccentTheme.lightThemes
                    )
                    themeGallerySection(
                        title: AppUIStrings.settingsAccentThemeSplitGroupTitle,
                        themes: EditorAccentTheme.splitThemes
                    )
                    userThemeGallerySection
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("picker.settings.accent_theme")
                }
            }
        )
    }

    /// UXD015C4: swatch, name and up to three text actions. The actions cannot
    /// compress, so beside the name they needed more than a phone card is wide
    /// and widened the whole Display scroll body. Compact width gives the
    /// actions a trailing line of their own; regular width keeps one row.
    private var customThemeActionRow: some View {
        let nameLabel = HStack(spacing: 8) {
            customThemePreviewSwatch
            Text(uiText(AppUIStrings.settingsAccentThemeCustomTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: settings.accentTheme == .custom ? .semibold : .medium
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        }
        let actions = HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            if settings.customTheme != nil {
                customThemeTextAction(
                    title: AppUIStrings.settingsAccentThemeCustomSelectTitle,
                    isAccent: false,
                    accessibilityID: "button.settings.accent_theme.custom.select"
                ) {
                    onChange(effectiveSettingsForSave.updatingAccentTheme(.custom))
                }
            }
            customThemeTextAction(
                title: AppUIStrings.settingsAccentThemeSaveAsThemeTitle,
                isAccent: true,
                accessibilityID: "button.settings.accent_theme.save_as_theme",
                action: beginNewUserTheme
            )
            customThemeTextAction(
                title: AppUIStrings.settingsAccentThemeCustomEditTitle,
                isAccent: true,
                accessibilityID: "button.settings.accent_theme.custom.edit",
                action: openCustomThemeEditor
            )
        }
        return Group {
            if horizontalSizeClass == .compact {
                VStack(alignment: .leading, spacing: 0) {
                    nameLabel
                        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                    actions
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(spacing: 8) {
                    nameLabel
                    Spacer(minLength: 8)
                    actions
                }
                .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            }
        }
    }

    private func customThemeTextAction(
        title: String,
        isAccent: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(uiText(title))
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(
                    isAccent
                        ? editorInterfaceSettings.palette.accentPrimaryStroke
                        : editorInterfaceSettings.palette.primaryText
                )
                .lineLimit(1)
                .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }

    private var themeGalleryColumnCount: Int {
        horizontalSizeClass == .compact ? 3 : 6
    }

    private var themeGalleryLayoutGap: CGFloat {
        CGFloat(
            horizontalSizeClass == .compact
                ? TaptionDesignTokens.semantic.responsive.compact.layoutGap
                : TaptionDesignTokens.semantic.responsive.regular.layoutGap
        )
    }

    private var themeGalleryCardPadding: CGFloat {
        CGFloat(
            horizontalSizeClass == .compact
                ? TaptionDesignTokens.semantic.responsive.compact.cardPadding
                : TaptionDesignTokens.semantic.responsive.regular.cardPadding
        )
    }

    private func themeGallerySection(
        title: String,
        themes: [EditorAccentTheme]
    ) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            Text(uiText(title))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            themeGalleryGrid(themes)
        }
    }

    private func themeGalleryGrid(_ themes: [EditorAccentTheme]) -> some View {
        let columns = Array(
            repeating: GridItem(
                .flexible(minimum: TaptionControlMetrics.minimumTouchTargetHeight),
                spacing: themeGalleryLayoutGap
            ),
            count: themeGalleryColumnCount
        )
        let placeholderCount = (themeGalleryColumnCount - themes.count % themeGalleryColumnCount)
            % themeGalleryColumnCount
        return LazyVGrid(
            columns: columns,
            alignment: .leading,
            spacing: themeGalleryLayoutGap
        ) {
            ForEach(themes, id: \.self) { theme in
                accentThemeGalleryTile(theme)
            }
            ForEach(0..<placeholderCount, id: \.self) { _ in
                Color.clear
                    .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                    .accessibilityHidden(true)
            }
        }
    }

    private func accentThemeGalleryTile(_ theme: EditorAccentTheme) -> some View {
        let isSelected = settings.accentTheme == theme
        let palette = editorInterfaceSettings.palette
        let preview = theme.previewColors
        return Button {
            onChange(effectiveSettingsForSave.updatingAccentTheme(theme))
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    VStack(spacing: 0) {
                        Rectangle().fill(preview[0])
                        Rectangle().fill(preview[1])
                    }
                    Circle()
                        .fill(preview[2])
                        .frame(width: 13, height: 13)
                        .overlay(Circle().stroke(Color.white.opacity(0.78), lineWidth: 1))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 27)
                .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous)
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
                Text(uiText(accentThemeDisplayName(theme)))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: isSelected ? .semibold : .medium
                    ))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 22)
            }
            .padding(themeGalleryCardPadding)
            .frame(
                maxWidth: .infinity,
                minHeight: TaptionControlMetrics.minimumTouchTargetHeight
            )
            .background(palette.subtleControlFill)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                    .stroke(
                        isSelected ? palette.primaryText : palette.border,
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(uiText(accentThemeDisplayName(theme)))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("button.settings.accent_theme.\(theme.rawValue)")
    }

    private var userThemeGallerySection: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            Text(uiText(AppUIStrings.settingsAccentThemeMyThemesTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)

            let columns = Array(
                repeating: GridItem(
                    .flexible(minimum: TaptionControlMetrics.minimumTouchTargetHeight),
                    spacing: themeGalleryLayoutGap
                ),
                count: themeGalleryColumnCount
            )
            let itemCount = userThemeCatalog.themes.count + 1
            let placeholderCount = (themeGalleryColumnCount - itemCount % themeGalleryColumnCount)
                % themeGalleryColumnCount
            LazyVGrid(
                columns: columns,
                alignment: .leading,
                spacing: themeGalleryLayoutGap
            ) {
                ForEach(userThemeCatalog.themes) { theme in
                    userThemeGalleryTile(theme)
                }
                newUserThemeGalleryTile
                ForEach(0..<placeholderCount, id: \.self) { _ in
                    Color.clear
                        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func userThemeGalleryTile(
        _ theme: EditorInterfaceUserTheme
    ) -> some View {
        let customPalette = EditorChromePalette(
            isWhiteModeEnabled: CustomThemeHexFieldContrastPolicy
                .prefersLightAppearance(for: theme.palette),
            accentTheme: .custom,
            customTheme: theme.palette
        )
        let isSelected = settings.accentTheme == .custom
            && settings.selectedUserThemeID == theme.id
        let preview = [
            customPalette.appBackground,
            customPalette.panelBackground,
            customPalette.accentPrimary
        ]
        return ZStack(alignment: .topTrailing) {
            Button {
                selectUserTheme(theme)
            } label: {
                VStack(spacing: 4) {
                    ZStack {
                        VStack(spacing: 0) {
                            Rectangle().fill(preview[0])
                            Rectangle().fill(preview[1])
                        }
                        Circle().fill(preview[2]).frame(width: 13, height: 13)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 27)
                    .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous)
                            .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                    )
                    Text(theme.name)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: isSelected ? .semibold : .medium
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 22)
                }
                .padding(themeGalleryCardPadding)
                .frame(
                    maxWidth: .infinity,
                    minHeight: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                        .stroke(
                            isSelected
                                ? editorInterfaceSettings.palette.primaryText
                                : editorInterfaceSettings.palette.border,
                            lineWidth: isSelected ? 2 : 1
                        )
                )
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(theme.name)
            .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            .accessibilityIdentifier("button.settings.my_theme.\(theme.id.uuidString)")

            TaptionPopupMenu(title: theme.name, systemImage: "paintpalette") {
                Button(uiText(AppUIStrings.settingsAccentThemeCustomEditTitle)) {
                    selectUserTheme(theme)
                    openCustomThemeEditor()
                }
                Button(uiText(AppUIStrings.settingsAccentThemeSaveAsCopyTitle)) {
                    duplicateUserTheme(theme)
                }
                Button(uiText(AppUIStrings.settingsAccentThemeRenameTitle)) {
                    beginRenameUserTheme(theme)
                }
                Button(uiText(AppUIStrings.settingsAccentThemeDeleteTitle), role: .destructive) {
                    requestDeleteUserTheme(theme)
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: TaptionTypographyMetrics.buttonFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .padding(4)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(theme.name)
            .accessibilityIdentifier("menu.settings.my_theme.\(theme.id.uuidString)")
            .offset(x: 3, y: -3)
        }
    }

    private var newUserThemeGalleryTile: some View {
        Button(action: beginNewUserTheme) {
            VStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: TaptionTypographyMetrics.screenTitleFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                    .frame(maxWidth: .infinity)
                    .frame(height: 27)
                Text(uiText(AppUIStrings.settingsAccentThemeNewThemeTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, minHeight: 22)
            }
            .padding(themeGalleryCardPadding)
            .frame(
                maxWidth: .infinity,
                minHeight: TaptionControlMetrics.minimumTouchTargetHeight
            )
            .background(editorInterfaceSettings.palette.subtleControlFill)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous)
                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.settings.my_theme.new")
        .accessibilityLabel(uiText(AppUIStrings.settingsAccentThemeNewThemeTitle))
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

    func accentThemeDisplayName(_ theme: EditorAccentTheme) -> String {
        switch theme {
        case .custom: return AppUIStrings.settingsAccentThemeCustomTitle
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
        case .electricLimeDark: return AppUIStrings.settingsAccentThemeElectricLimeDarkTitle
        case .neonPulseDark: return AppUIStrings.settingsAccentThemeNeonPulseDarkTitle
        case .pastelMonoLight: return AppUIStrings.settingsAccentThemePastelMonoLightTitle
        case .hanjiWarmLight: return AppUIStrings.settingsAccentThemeHanjiWarmLightTitle
        case .forestCanopyLight: return AppUIStrings.settingsAccentThemeForestCanopyLightTitle
        case .moonlitSeaSplit: return AppUIStrings.settingsAccentThemeMoonlitSeaSplitTitle
        case .pastelSkySplit: return AppUIStrings.settingsAccentThemePastelSkySplitTitle
        case .desertSunSplit: return AppUIStrings.settingsAccentThemeDesertSunSplitTitle
        case .velvetSignalDark: return AppUIStrings.settingsAccentThemeVelvetSignalDarkTitle
        case .copperNocturneDark: return AppUIStrings.settingsAccentThemeCopperNocturneDarkTitle
        case .evergreenCinemaDark: return AppUIStrings.settingsAccentThemeEvergreenCinemaDarkTitle
        case .porcelainArcadeLight: return AppUIStrings.settingsAccentThemePorcelainArcadeLightTitle
        case .mintLedgerLight: return AppUIStrings.settingsAccentThemeMintLedgerLightTitle
        case .apricotGalleryLight: return AppUIStrings.settingsAccentThemeApricotGalleryLightTitle
        case .midnightMosaicSplit: return AppUIStrings.settingsAccentThemeMidnightMosaicSplitTitle
        case .eclipseGardenSplit: return AppUIStrings.settingsAccentThemeEclipseGardenSplitTitle
        case .graphiteLagoonSplit: return AppUIStrings.settingsAccentThemeGraphiteLagoonSplitTitle
        }
    }

    private var customThemePreviewSwatch: some View {
        let custom = settings.customTheme
            ?? (try? EditorThemeCustomPalette.factorySeed())
        let colors = custom?.colors ?? [:]
        return ZStack {
            VStack(spacing: 0) {
                Rectangle().fill(customThemeColor(colors[EditorThemeColorID.surfaceApp] ?? "#1C1C1E"))
                Rectangle().fill(customThemeColor(colors[EditorThemeColorID.surfacePanel] ?? "#2C2C2E"))
            }
            Circle()
                .fill(customThemeColor(colors[EditorThemeColorID.accentSignature + ".onDark"] ?? "#C9A227"))
                .frame(width: 11, height: 11)
                .overlay(Circle().stroke(Color.white.opacity(0.78), lineWidth: 1))
        }
        .frame(width: 36, height: 24)
        .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous)
                .stroke(
                    editorInterfaceSettings.palette.primaryText,
                    lineWidth: settings.accentTheme == .custom ? 2 : 0
                )
                .padding(-3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.microCornerRadius, style: .continuous)
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
        .frame(width: 44, height: 36)
        .accessibilityHidden(true)
    }

    var customThemeEditorOverlay: some View {
        ZStack {
            PrimaryEditorPopupScrim(
                color: editorInterfaceSettings.palette.overlayScrim,
                onDismiss: cancelCustomThemeEditor
            )

            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                Text(uiText(AppUIStrings.settingsAccentThemeCustomEditorTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                if customThemeHasContrastWarning {
                    Label(
                        uiText(AppUIStrings.settingsAccentThemeCustomContrastWarning),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                    .fixedSize(horizontal: false, vertical: true)
                }

                if horizontalSizeClass == .compact {
                    if let customThemeDraft {
                        EditorThemePreviewScene(
                            settings: customThemePreviewSettings(customThemeDraft)
                        )
                        .frame(height: 220)
                    }
                    customThemeColorControls
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        customThemeColorControls
                            .frame(width: TaptionPopupMetrics.compactCardWidth)
                        if let customThemeDraft {
                            EditorThemePreviewScene(
                                settings: customThemePreviewSettings(customThemeDraft)
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                }

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.commonCancelTitle),
                        accessibilityID: "button.settings.custom_theme.cancel",
                        isProminent: false,
                        action: cancelCustomThemeEditor
                    )
                    Spacer(minLength: 0)
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.commonApplyTitle),
                        accessibilityID: "button.settings.custom_theme.apply",
                        isProminent: true,
                        action: applyCustomThemeEditor
                    )
                    .disabled(customThemeDraft == nil || customThemeHasInvalidHex)
                    .opacity(customThemeDraft == nil || customThemeHasInvalidHex ? 0.45 : 1)
                }
            }
            .padding(TaptionDesignMetrics.standardPadding)
            .frame(
                width: horizontalSizeClass == .compact ? 360 : 900,
                height: horizontalSizeClass == .compact ? 610 : 680,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.settings.custom_theme")
        }
    }

    private var customThemeColorControls: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(EditorThemeColorGroupID.ordered, id: \.self) { group in
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                        Text(uiText(customThemeGroupTitle(group)))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                        ForEach(customThemeColorIDs(in: group), id: \.self) { colorID in
                            customThemeColorRow(colorID, group: group)
                        }
                    }
                }
            }
            .padding(.trailing, 4)
        }
    }

    private func customThemePreviewSettings(
        _ customTheme: EditorThemeCustomPalette
    ) -> EditorInterfaceSettings {
        EditorInterfaceSettings(
            accentTheme: .custom,
            customTheme: customTheme
        )
    }

    private func customThemeColorRow(_ colorID: String, group: String) -> some View {
        let rawHex = customThemeHexDrafts[colorID] ?? customThemeDraft?.colors[colorID] ?? ""
        let valid = customThemeValidatedHex(rawHex) != nil
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 8) {
                ColorPicker(
                    "",
                    selection: Binding(
                        get: { customThemeColor(customThemeValidatedHex(rawHex) ?? "#000000") },
                        set: { updateCustomThemeColor(colorID, color: $0) }
                    ),
                    supportsOpacity: false
                )
                .labelsHidden()
                .frame(width: TaptionControlMetrics.minimumTouchTargetHeight)

                VStack(alignment: .leading, spacing: 1) {
                    Text(colorID)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold,
                            design: .monospaced
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    if let variant = customThemeVariantTitle(colorID) {
                        Text(uiText(variant))
                            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    }
                }
                Spacer(minLength: 6)
                TextField(
                    uiText(AppUIStrings.settingsAccentThemeCustomHexPlaceholder),
                    text: Binding(
                        get: { rawHex },
                        set: { updateCustomThemeHex(colorID, text: $0) }
                    )
                )
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .medium,
                    design: .monospaced
                ))
                .foregroundStyle(customThemeHexFieldForeground)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                .frame(
                    width: 94,
                    height: TaptionSettingsDropdownMetrics.standardVisibleHeight
                )
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                    .stroke(
                        valid ? editorInterfaceSettings.palette.cardBorder : editorInterfaceSettings.palette.destructiveAccent,
                        lineWidth: 1
                    )
                )
                .accessibilityIdentifier("field.settings.custom_theme.\(colorID)")
            }

            Text(customThemeUsageDescription(colorID, group: group))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            if valid {
                Text(customThemeRGBDescription(rawHex))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            } else {
                Text(uiText(AppUIStrings.settingsAccentThemeCustomInvalidHex))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
            }
        }
        .padding(8)
        .background(editorInterfaceSettings.palette.chromeWash(0.025))
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.settings.custom_theme.\(colorID)")
    }

    private var customThemeHexFieldForeground: Color {
        guard let customThemeDraft else {
            return editorInterfaceSettings.palette.primaryText
        }
        let prefersLightAppearance = CustomThemeHexFieldContrastPolicy
            .prefersLightAppearance(for: customThemeDraft)
        return EditorChromePalette(
            isWhiteModeEnabled: prefersLightAppearance,
            accentTheme: .custom,
            customTheme: customThemeDraft
        ).primaryText
    }

    func openCustomThemeEditor() {
        let snapshot = effectiveSettingsForSave
        let seed: EditorThemeCustomPalette?
        if let custom = snapshot.customTheme {
            seed = (try? custom.completingMissingColors()) ?? custom
        } else {
            seed = try? EditorThemeCustomPalette.factorySeed()
        }
        guard let seed else { return }
        customThemeEditorSnapshot = snapshot
        customThemeDraft = seed
        customThemeHexDrafts = seed.colors
        isCustomThemeEditorPresented = true
    }

    func beginNewUserTheme() {
        guard userThemeCatalog.themes.count < EditorInterfaceUserThemeCatalogDocument.maximumThemeCount else {
            userThemeOperationError = uiText(AppUIStrings.settingsAccentThemeMaximumReached)
            return
        }
        userThemeNameDraft = ""
        isUserThemeNamePromptPresented = true
    }

    func selectUserTheme(_ theme: EditorInterfaceUserTheme) {
        let applied = effectiveSettingsForSave
            .updatingCustomTheme(theme.palette)
            .updatingSelectedUserThemeID(theme.id)
        onChange(applied)
    }

    func duplicateUserTheme(_ theme: EditorInterfaceUserTheme) {
        do {
            let store = EditorInterfaceUserSettingsStore()
            _ = try store.createUserTheme(
                name: theme.name,
                palette: theme.palette,
                duplicateNamePolicy: .saveAsCopy
            )
            userThemeCatalog = store.loadUserThemeCatalog()
        } catch {
            userThemeOperationError = userThemeErrorMessage(error)
        }
    }

    func beginRenameUserTheme(_ theme: EditorInterfaceUserTheme) {
        pendingRenameUserThemeID = theme.id
        userThemeNameDraft = theme.name
        isUserThemeNamePromptPresented = true
    }

    func renameUserTheme(id: UUID, name: String) {
        do {
            let store = EditorInterfaceUserSettingsStore()
            _ = try store.updateUserTheme(id: id, name: name)
            userThemeCatalog = store.loadUserThemeCatalog()
            pendingRenameUserThemeID = nil
            userThemeNameDraft = ""
        } catch {
            userThemeOperationError = userThemeErrorMessage(error)
        }
    }

    func requestDeleteUserTheme(_ theme: EditorInterfaceUserTheme) {
        let current = effectiveSettingsForSave
        if current.accentTheme == .custom,
           current.selectedUserThemeID == theme.id {
            pendingActiveDeleteUserThemeID = theme.id
            return
        }
        pendingDeleteUserThemeID = theme.id
    }

    func replaceAndDeleteUserTheme(
        _ theme: EditorInterfaceUserTheme,
        with replacement: EditorAccentTheme
    ) {
        deleteUserTheme(
            theme,
            replacingWith: effectiveSettingsForSave.updatingAccentTheme(replacement)
        )
    }

    func replaceAndDeleteUserTheme(
        _ theme: EditorInterfaceUserTheme,
        with replacement: EditorInterfaceUserTheme
    ) {
        let replacementSettings = effectiveSettingsForSave
            .updatingCustomTheme(replacement.palette)
            .updatingSelectedUserThemeID(replacement.id)
        deleteUserTheme(theme, replacingWith: replacementSettings)
    }

    func deleteUserTheme(_ theme: EditorInterfaceUserTheme) {
        deleteUserTheme(theme, replacingWith: nil)
    }

    private func deleteUserTheme(
        _ theme: EditorInterfaceUserTheme,
        replacingWith replacement: EditorInterfaceSettings?
    ) {
        do {
            let store = EditorInterfaceUserSettingsStore()
            try store.deleteUserTheme(id: theme.id)
            userThemeCatalog = store.loadUserThemeCatalog()
            pendingDeleteUserThemeID = nil
            pendingActiveDeleteUserThemeID = nil
            if let replacement {
                onChange(replacement)
            }
        } catch {
            userThemeOperationError = userThemeErrorMessage(error)
        }
    }

    func cancelCustomThemeEditor() {
        if let snapshot = customThemeEditorSnapshot {
            onPreviewTheme(snapshot)
        }
        customThemeDraft = nil
        customThemeHexDrafts = [:]
        customThemeEditorSnapshot = nil
        isCustomThemeEditorPresented = false
        pendingNewUserThemeName = nil
        userThemeConflictName = nil
    }

    func applyCustomThemeEditor() {
        guard !customThemeHasInvalidHex,
              let customThemeDraft,
              let snapshot = customThemeEditorSnapshot else { return }
        let applied: EditorInterfaceSettings
        if let name = pendingNewUserThemeName {
            do {
                let saved = try persistNamedUserTheme(
                    name: name,
                    palette: customThemeDraft,
                    duplicateNamePolicy: .reject
                )
                applied = snapshot
                    .updatingCustomTheme(saved.palette)
                    .updatingSelectedUserThemeID(saved.id)
            } catch EditorInterfaceUserThemeCatalogError.duplicateName {
                userThemeConflictName = name
                return
            } catch {
                userThemeOperationError = userThemeErrorMessage(error)
                return
            }
        } else if let selectedID = snapshot.selectedUserThemeID,
                  userThemeCatalog.theme(id: selectedID) != nil {
            do {
                let saved = try persistNamedUserTheme(
                    id: selectedID,
                    palette: customThemeDraft
                )
                applied = snapshot
                    .updatingCustomTheme(saved.palette)
                    .updatingSelectedUserThemeID(saved.id)
            } catch {
                userThemeOperationError = userThemeErrorMessage(error)
                return
            }
        } else {
            applied = snapshot.updatingCustomTheme(customThemeDraft)
        }
        finishCustomThemeEditor(with: applied)
    }

    func resolveUserThemeConflict(
        policy: EditorInterfaceUserThemeDuplicateNamePolicy
    ) {
        guard let name = pendingNewUserThemeName,
              let customThemeDraft,
              let snapshot = customThemeEditorSnapshot else {
            userThemeConflictName = nil
            return
        }
        do {
            let saved = try persistNamedUserTheme(
                name: name,
                palette: customThemeDraft,
                duplicateNamePolicy: policy
            )
            userThemeConflictName = nil
            finishCustomThemeEditor(
                with: snapshot
                    .updatingCustomTheme(saved.palette)
                    .updatingSelectedUserThemeID(saved.id)
            )
        } catch {
            userThemeConflictName = nil
            userThemeOperationError = userThemeErrorMessage(error)
        }
    }

    private func persistNamedUserTheme(
        name: String,
        palette: EditorThemeCustomPalette,
        duplicateNamePolicy: EditorInterfaceUserThemeDuplicateNamePolicy
    ) throws -> EditorInterfaceUserTheme {
        let store = EditorInterfaceUserSettingsStore()
        let saved = try store.createUserTheme(
            name: name,
            palette: palette,
            duplicateNamePolicy: duplicateNamePolicy
        )
        let readback = store.loadUserThemeCatalog()
        guard let persisted = readback.theme(id: saved.id) else {
            throw EditorInterfaceUserThemeCatalogError.themeNotFound(saved.id)
        }
        userThemeCatalog = readback
        return persisted
    }

    private func persistNamedUserTheme(
        id: UUID,
        palette: EditorThemeCustomPalette
    ) throws -> EditorInterfaceUserTheme {
        let store = EditorInterfaceUserSettingsStore()
        let saved = try store.updateUserTheme(id: id, palette: palette)
        let readback = store.loadUserThemeCatalog()
        guard let persisted = readback.theme(id: saved.id) else {
            throw EditorInterfaceUserThemeCatalogError.themeNotFound(saved.id)
        }
        userThemeCatalog = readback
        return persisted
    }

    private func finishCustomThemeEditor(with applied: EditorInterfaceSettings) {
        onCommitTheme(applied)
        if var baseline = originalSettingsSnapshot {
            baseline.customTheme = applied.customTheme
            baseline.accentTheme = .custom
            baseline.selectedUserThemeID = applied.selectedUserThemeID
            originalSettingsSnapshot = baseline.normalized
        }
        self.customThemeDraft = nil
        customThemeHexDrafts = [:]
        customThemeEditorSnapshot = nil
        isCustomThemeEditorPresented = false
        pendingNewUserThemeName = nil
        userThemeConflictName = nil
    }

    private func userThemeErrorMessage(_ error: Error) -> String {
        switch error {
        case EditorInterfaceUserThemeCatalogError.maximumThemeCountReached:
            return uiText(AppUIStrings.settingsAccentThemeMaximumReached)
        case EditorInterfaceUserThemeCatalogError.blankName,
             EditorInterfaceUserThemeCatalogError.nameTooLong,
             EditorInterfaceUserThemeCatalogError.nameContainsControlCharacter:
            return uiText(AppUIStrings.settingsAccentThemeInvalidName)
        default:
            return uiText(AppUIStrings.settingsAccentThemeOperationFailed)
        }
    }

    func updateCustomThemeHex(_ colorID: String, text: String) {
        customThemeHexDrafts[colorID] = text
        guard let hex = customThemeValidatedHex(text), var draft = customThemeDraft else { return }
        var colors = draft.colors
        colors[colorID] = hex
        guard let updated = try? EditorThemeCustomPalette(
            schemaVersion: draft.schemaVersion,
            baseThemeID: draft.baseThemeID,
            appearanceFamily: draft.appearanceFamily,
            splitArrangement: draft.splitArrangement,
            colors: colors
        ) else { return }
        draft = updated
        customThemeDraft = draft
        customThemeHexDrafts[colorID] = draft.colors[colorID]
        if let snapshot = customThemeEditorSnapshot {
            onPreviewTheme(snapshot.updatingCustomTheme(draft))
        }
    }

    func updateCustomThemeColor(_ colorID: String, color: Color) {
        updateCustomThemeHex(colorID, text: customThemeHex(color))
    }

    private var customThemeHasInvalidHex: Bool {
        guard let customThemeDraft else { return true }
        return customThemeDraft.colors.keys.contains {
            customThemeValidatedHex(customThemeHexDrafts[$0] ?? "") == nil
        }
    }

    private var customThemeHasContrastWarning: Bool {
        guard let customThemeDraft,
              let definition = try? customThemeDraft.resolvedDefinition() else { return false }
        let surface = customThemeQuantizedColor(
            definition.rgb(EditorThemeColorID.surfaceApp)
        )
        let text = customThemeQuantizedColor(
            definition.rgb(EditorThemeColorID.inkPrimary)
        )
        let accent = customThemeQuantizedColor(definition.pairedRGB(
            EditorThemeColorID.accentSignature,
            onLightSurface: customThemeDraft.appearanceFamily == "light"
        ))
        return EditorThemeColorMath.contrastRatio(of: text, on: surface) < 4.5
            || EditorThemeColorMath.contrastRatio(of: accent, on: surface) < 3
    }

    private func customThemeQuantizedColor(
        _ color: EditorThemeRGB
    ) -> EditorThemeColorMath.QuantizedColor {
        EditorThemeColorMath.QuantizedColor(
            red: Int(color.red),
            green: Int(color.green),
            blue: Int(color.blue),
            alpha: 1_000
        )
    }

    private func customThemeColorIDs(in group: String) -> [String] {
        EditorThemeColorID.requiredThemeIDs
            .filter { $0 == group || $0.hasPrefix(group + ".") }
            .sorted()
    }

    private func customThemeGroupTitle(_ group: String) -> String {
        switch group {
        case "surface": return AppUIStrings.settingsAccentThemeCustomSurfaceGroupTitle
        case "ink": return AppUIStrings.settingsAccentThemeCustomTextGroupTitle
        case "accent": return AppUIStrings.settingsAccentThemeCustomAccentGroupTitle
        case "subtitleEditor": return AppUIStrings.settingsAccentThemeCustomSubtitleEditorGroupTitle
        case "timeline": return AppUIStrings.settingsAccentThemeCustomTimelineGroupTitle
        case "boundary": return AppUIStrings.settingsAccentThemeCustomBoundaryGroupTitle
        case "playhead": return AppUIStrings.settingsAccentThemeCustomPlayheadGroupTitle
        case "globalCanvas": return AppUIStrings.settingsAccentThemeCustomGlobalCanvasGroupTitle
        case "videoCanvas": return AppUIStrings.settingsAccentThemeCustomVideoCanvasGroupTitle
        default: return AppUIStrings.settingsAccentThemeCustomStateGroupTitle
        }
    }

    private func customThemeVariantTitle(_ colorID: String) -> String? {
        if colorID.hasSuffix(".onLight") {
            return AppUIStrings.settingsAccentThemeCustomOnLightTitle
        }
        if colorID.hasSuffix(".onDark") {
            return AppUIStrings.settingsAccentThemeCustomOnDarkTitle
        }
        return nil
    }

    private func customThemeUsageDescription(_ colorID: String, group: String) -> String {
        uiText(AppUIStrings.settingsAccentThemeCustomColorUsageTemplate)
            .replacingOccurrences(of: "{color}", with: colorID)
            .replacingOccurrences(of: "{group}", with: uiText(customThemeGroupTitle(group)))
    }

    private func customThemeRGBDescription(_ hex: String) -> String {
        guard let rgb = try? EditorThemeRGB(hex: customThemeValidatedHex(hex) ?? "") else { return "" }
        return uiText(AppUIStrings.settingsAccentThemeCustomRGBTemplate)
            .replacingOccurrences(of: "{red}", with: String(Int(rgb.red)))
            .replacingOccurrences(of: "{green}", with: String(Int(rgb.green)))
            .replacingOccurrences(of: "{blue}", with: String(Int(rgb.blue)))
    }

    private func customThemeValidatedHex(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let candidate = trimmed.hasPrefix("#") ? trimmed : "#" + trimmed
        guard candidate.count == 7, (try? EditorThemeRGB(hex: candidate)) != nil else { return nil }
        return candidate
    }

    private func customThemeColor(_ hex: String) -> Color {
        guard let rgb = try? EditorThemeRGB(hex: hex) else { return .clear }
        return Color(editorThemeRGB: rgb)
    }

    private func customThemeHex(_ color: Color) -> String {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection.current)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "#000000"
        }
        return String(
            format: "#%02X%02X%02X",
            Int((red * 255).rounded()),
            Int((green * 255).rounded()),
            Int((blue * 255).rounded())
        )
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
            accessibilityID: "slider.settings.zoom_window_duration"
        )
    }


    var mainPlaybackWidgetLocationRow: some View {
        segmentedSettingRow(
            title: uiText(AppUIStrings.settingsMainPlaybackWidgetTitle),
            detail: uiText(AppUIStrings.settingsMainPlaybackWidgetDetail),
            selection: Binding(
                get: { settings.mainPlaybackWidgetLocation },
                set: { onChange(settings.updatingMainPlaybackWidgetLocation($0)) }
            ),
            options: [
                SettingsSegmentedOption(
                    value: .top,
                    title: uiText(AppUIStrings.settingsMainPlaybackWidgetTopTitle)
                ),
                SettingsSegmentedOption(
                    value: .bottom,
                    title: uiText(AppUIStrings.settingsMainPlaybackWidgetBottomTitle)
                )
            ],
            accessibilityID: "picker.settings.main_playback_widget",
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

    var vadRegionsToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsVADRegionsTitle),
            detail: uiText(AppUIStrings.settingsVADRegionsDetail),
            isOn: settings.showsVADRegions,
            accessibilityID: "toggle.settings.shows_vad_regions"
        ) {
            onChange(settings.updatingShowsVADRegions(!settings.showsVADRegions))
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


    /// UXD015H P11/P12: the storage rows stack their actions on a trailing line
    /// of their own, so a long Korean label wraps instead of truncating to
    /// "새로…" / "캐시…" and the metadata lines stay trailing-aligned.
    private func storageActionButton(
        title: String,
        isMuted: Bool = false,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(
                    isMuted
                        ? editorInterfaceSettings.palette.mutedText
                        : editorInterfaceSettings.palette.primaryText
                )
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                .frame(minHeight: Metrics.footerButtonHeight)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.border
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }

    var temporaryStorageRow: some View {
        settingCard {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                HStack(alignment: .top, spacing: TaptionDesignMetrics.compactSpacing) {
                    settingLabelCell(
                        title: uiText(AppUIStrings.settingsTemporaryStorageTitle),
                        detail: uiText(AppUIStrings.settingsTemporaryStorageDetail)
                    )

                    Spacer(minLength: TaptionDesignMetrics.compactSpacing)

                    VStack(alignment: .trailing, spacing: TaptionDesignMetrics.microSpacing) {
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
                    .multilineTextAlignment(.trailing)
                }

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    Spacer(minLength: 0)
                    storageActionButton(
                        title: uiText(AppUIStrings.settingsTemporaryStorageRefreshTitle),
                        accessibilityID: "button.settings.temporary_storage.refresh",
                        action: onRefreshTemporaryWorkspaceUsage
                    )
                    storageActionButton(
                        title: uiText(AppUIStrings.clearCacheMenuTitle),
                        accessibilityID: "button.settings.temporary_storage.clear",
                        action: onClearTemporaryWorkspace
                    )
                }
            }
        }
    }

    /// Owner-approved storage-cleanup UI: shows installed recognition-model usage
    /// (models are the app's largest storage category — e.g. Large-v3 ≈ 626MB) and
    /// deletes every installed model except the selected one. Explicit action only;
    /// the deletion path also removes HuggingFace download staging.
    var modelStorageRow: some View {
        settingCard {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                HStack(alignment: .top, spacing: TaptionDesignMetrics.compactSpacing) {
                    settingLabelCell(
                        title: uiText(AppUIStrings.settingsModelStorageTitle),
                        detail: uiText(AppUIStrings.settingsModelStorageDetail)
                    )

                    Spacer(minLength: TaptionDesignMetrics.compactSpacing)

                    VStack(alignment: .trailing, spacing: TaptionDesignMetrics.microSpacing) {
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
                    .multilineTextAlignment(.trailing)
                }

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    Spacer(minLength: 0)
                    storageActionButton(
                        title: uiText(AppUIStrings.settingsModelStorageDeleteUnusedTitle),
                        isMuted: whisperModelStorageSummary.unusedModelIDs.isEmpty,
                        accessibilityID: "button.settings.model_storage.delete_unused",
                        action: onDeleteUnusedWhisperModels
                    )
                    .disabled(whisperModelStorageSummary.unusedModelIDs.isEmpty)
                }
            }
        }
    }

    /// STRGBD1206: every line of what the app stores, so the rows above (which
    /// each cover one owner) can be compared with the system's app size.
    var storageBreakdownRow: some View {
        StorageBreakdownCard(
            refreshToken: StorageBreakdownRefreshToken(
                temporaryWorkspaceUsage: temporaryWorkspaceUsage,
                whisperModelStorageSummary: whisperModelStorageSummary,
                isLocalModelInstalled:
                    subtitleLearningLocalModelPresentation.installState == .installed
            )
        ) {
            settingLabelCell(
                title: uiText(AppUIStrings.settingsStorageBreakdownTitle),
                detail: uiText(AppUIStrings.settingsStorageBreakdownDetail)
            )
        }
    }

    var modelStorageUsageDisplayText: String {
        ByteCountFormatter.string(
            fromByteCount: Int64(whisperModelStorageSummary.totalInstalledByteCount),
            countStyle: .file
        )
    }


    /// Reports begin at the non-persisted consent gate and go to PostHog. The
    /// iCloud log upload stays wired but hidden (owner decision, BGXPOS1126).
    var bugReportRow: some View {
        Group {
            if showsDiagnosticsLogExport {
                menuSettingRow(
                    title: uiText(AppUIStrings.settingsBugReportTitle),
                    detail: uiText(AppUIStrings.settingsBugReportDetail)
                        + " " + uiText(AppUIStrings.bugReportScreenRecordingGuidance)
                ) {
                    Button(uiText(AppUIStrings.settingsBugReportActionTitle)) {
                        var session = bugReportConsentSession
                        session.open()
                        bugReportConsentSession = session
                    }
                    .font(.system(
                        size: TaptionTypographyMetrics.buttonFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .padding(.horizontal, TaptionSettingsDropdownMetrics.horizontalPadding)
                    .frame(height: TaptionSettingsDropdownMetrics.standardVisibleHeight)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.border
                    )
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.report_problem")
                }
            }
        }
    }

    /// PHG1208A01: anonymous usage statistics, on by default. Off stops the
    /// SDK at once; problem reports the user sends are not tied to it.
    var usageStatisticsRow: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsUsageStatisticsTitle),
            detail: uiText(AppUIStrings.settingsUsageStatisticsDetail),
            isOn: isUsageSharingEnabled,
            accessibilityID: "toggle.settings.usage_statistics"
        ) {
            let isEnabled = !isUsageSharingEnabled
            FinalierAnalytics.setUsageSharingEnabled(isEnabled)
            isUsageSharingEnabled = isEnabled
        }
    }

    var bugReportConsentOverlay: some View {
        ZStack {
            PrimaryEditorPopupScrim(
                color: editorInterfaceSettings.palette.overlayScrim,
                onDismiss: cancelBugReportConsent
            )

            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                Text(uiText(AppUIStrings.bugReportConsentTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                if let bugReportReviewText {
                    BugReportReviewTextView(
                        text: bugReportReviewText,
                        textColor: UIColor(editorInterfaceSettings.palette.primaryText)
                    )
                    .frame(height: 220)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .accessibilityIdentifier("text.settings.report_problem.review")
                } else {
                    Text(uiText(AppUIStrings.bugReportConsentDetail))
                        .font(.system(
                            size: TaptionTypographyMetrics.bodyFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(
                    uiText(
                        bugReportReviewText == nil
                            ? AppUIStrings.bugReportReviewContentsTitle
                            : AppUIStrings.bugReportHideContentsTitle
                    ),
                    action: toggleBugReportReview
                )
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.settings.report_problem.review")

                Button {
                    var session = bugReportConsentSession
                    session.toggleAgreement()
                    bugReportConsentSession = session
                } label: {
                    HStack(alignment: .top, spacing: TaptionDesignMetrics.compactSpacing) {
                        Image(systemName: bugReportConsentSession.isGranted ? "checkmark.square.fill" : "square")
                            .font(.system(size: TaptionTypographyMetrics.standardIconSize, weight: .semibold))
                            .foregroundStyle(
                                bugReportConsentSession.isGranted
                                    ? editorInterfaceSettings.palette.accentPrimaryStroke
                                    : editorInterfaceSettings.palette.mutedText
                            )
                        Text(uiText(AppUIStrings.bugReportConsentCheckboxTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .medium
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("toggle.settings.report_problem.consent")
                .accessibilityValue(
                    bugReportConsentSession.isGranted
                        ? uiText(AppUIStrings.commonOnAccessibilityValue)
                        : uiText(AppUIStrings.commonOffAccessibilityValue)
                )

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.commonCancelTitle),
                        accessibilityID: "button.settings.report_problem.cancel",
                        isProminent: false,
                        action: cancelBugReportConsent
                    )
                    Spacer(minLength: 0)
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.bugReportShareFileTitle),
                        accessibilityID: "button.settings.report_problem.share_file",
                        isProminent: false,
                        action: submitBugReportFileConsent
                    )
                    .disabled(!bugReportConsentSession.isGranted)
                    .opacity(bugReportConsentSession.isGranted ? 1 : 0.45)
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.bugReportSendTitle),
                        accessibilityID: "button.settings.report_problem.send",
                        isProminent: true,
                        action: submitBugReportConsent
                    )
                    .disabled(!bugReportConsentSession.isGranted)
                    .opacity(bugReportConsentSession.isGranted ? 1 : 0.45)
                }
            }
            .padding(TaptionDesignMetrics.standardPadding)
            .frame(
                width: min(horizontalSizeClass == .compact ? 340 : 460, 460),
                alignment: .leading
            )
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.settings.report_problem.consent")
        }
    }

    func cancelBugReportConsent() {
        var session = bugReportConsentSession
        session.cancel()
        bugReportConsentSession = session
        bugReportReviewText = nil
    }

    func toggleBugReportReview() {
        if bugReportReviewText == nil {
            bugReportReviewText = onReviewBugReport()
                ?? uiText(AppUIStrings.bugReportPreparationFailedMessage)
        } else {
            bugReportReviewText = nil
        }
    }

    func submitBugReportFileConsent() {
        var session = bugReportConsentSession
        guard session.consumeSubmission() else { return }
        bugReportConsentSession = session
        bugReportReviewText = nil
        onExportBugReportFile()
    }

    func submitBugReportConsent() {
        var session = bugReportConsentSession
        guard session.consumeSubmission() else { return }
        bugReportConsentSession = session
        bugReportReviewText = nil
        onSendBugReport()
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
            TaptionPopupMenu(title: uiText(AppUIStrings.settingsVoiceInputLanguageTitle), systemImage: "globe") {
                ForEach(voiceInputLocaleOptions) { option in
                    Button(uiText(option.label)) {
                        onChange(settings.updatingVoiceInputLocaleIdentifier(option.id.isEmpty ? nil : option.id))
                    }
                }
            } label: {
                SettingsPopupDropdownLabel(width: 168, height: .compact) {
                    Text(uiText(selectedVoiceInputLocaleOption.label))
                }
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
            mainPlaybackWidgetLocationRow
            timeFrameWidgetToggle
            subtitleTimeFormatRow
            vadRegionsToggle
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
            // Owner 2026-11-30 20:02: the engine choice is inserted here; the
            // existing rows below keep their order and behaviour. STTENG1212:
            // hidden until the relay ships (no relay URL in this build).
            if STTEngineRelayConfiguration.showsEngineChoice {
                sttEngineSettingsRow
            }
            waveformFloorRow
            waveformHeightRow
            voiceSettingsCompactSection
        }
     }

    var systemCategoryContent: some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            voiceInputLocaleRow
            // ELB1212A01: the user's own cloud recognition keys (Keychain, this device only).
            // AITAB1213 (owner 2026-12-14): shown here only while the AI tab
            // is closed; once it opens, its API Keys sub-tab is their one place.
            if SettingsCloudKeySectionPlacement.shows(
                .system,
                connectionPreviewEnabled: Self.showsExternalAIConnectionPreview
            ) {
                CloudRecognitionSettingsSection()
            }
            temporaryStorageRow
            modelStorageRow
            storageBreakdownRow
            bugReportRow
            usageStatisticsRow
            videoExportSettingsSection
            Button {
                // UXD015H C16: ask first; the confirmation menu is presented by
                // the Settings view itself (performFactoryReset runs on confirm).
                isFactoryResetConfirmationPresented = true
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
