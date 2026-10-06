import SwiftUI

extension SubtitleStylePopupView {
    var systemControls: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            controlRow(title: uiText(AppUIStrings.settingsSubtitleSaveFormatTitle)) {
                if isPremiumActive {
                    CompactPopupSegmentedControl(
                        items: [
                            EditorInterfaceSettings.SubtitleSaveFormat.plain,
                            .speakerColorTags
                        ],
                        selectedItem: draftSubtitleSaveFormat,
                        title: {
                            uiText($0 == .speakerColorTags
                                ? AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle
                                : AppUIStrings.settingsSubtitleSaveFormatPlainTitle)
                        },
                        showsPremiumBadge: { _ in false },
                        accessibilityIdentifier: {
                            "button.subtitle_style.subtitle_save_format.\($0.rawValue)"
                        },
                        onSelect: {
                            setSpeakerColorTagsEnabled($0 == .speakerColorTags)
                        }
                    )
                    .accessibilityIdentifier("picker.subtitle_style.subtitle_save_format")
                } else {
                    Button {
                        onRequestPremiumFeature(.speakerSettings)
                    } label: {
                        HStack(spacing: TaptionSettingsDropdownMetrics.horizontalPadding) {
                            Text(uiText(AppUIStrings.settingsSubtitleSaveFormatPremiumLockedTitle))
                                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                            PremiumCrownBadgeView(compact: true)
                            Text(uiText(draftSubtitleSaveFormat == .speakerColorTags
                                ? AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle
                                : AppUIStrings.settingsSubtitleSaveFormatPlainTitle))
                                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        }
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .padding(.horizontal, TaptionSettingsDropdownMetrics.horizontalPadding)
                        .frame(height: TaptionSettingsDropdownMetrics.standardVisibleHeight)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.border
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.subtitle_style.subtitle_save_format.locked")
                }
            }

            Text(uiText(AppUIStrings.settingsSubtitleSaveFormatDetail))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
