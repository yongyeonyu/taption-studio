import SwiftUI

/// Shared compact selector for popup-level navigation. Settings and Caption
/// deliberately use the same single container so a tab set reads as one
/// control instead of a row of independent bordered buttons.
struct CompactPopupSegmentedControl<Item: Hashable>: View {
    let items: [Item]
    let selectedItem: Item
    let title: (Item) -> String
    let showsPremiumBadge: (Item) -> Bool
    let accessibilityIdentifier: (Item) -> String
    var isEnabled: (Item) -> Bool = { _ in true }
    /// Drawn like a disabled segment but still selectable (a "coming soon" tab).
    var isDimmed: (Item) -> Bool = { _ in false }
    var progress: (Item) -> Double? = { _ in nil }
    var progressTint: Color? = nil
    var usesAccentUnderline = false
    let onSelect: (Item) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    /// Full titles always: equal segments when they fit (iPad, short sets), a
    /// scrolling row that keeps the selected segment in view when they do not.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            segmentRow(scrolls: false)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    segmentRow(scrolls: true)
                }
                .onAppear { reader.scrollTo(selectedItem, anchor: .center) }
                .onChange(of: selectedItem) { _, item in
                    withAnimation(.easeOut(duration: 0.18)) {
                        reader.scrollTo(item, anchor: .center)
                    }
                }
            }
        }
        .padding(3)
        .background(usesAccentUnderline ? Color.clear : editorInterfaceSettings.palette.subtleControlFill)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
    }

    private func segmentRow(scrolls: Bool) -> some View {
        HStack(spacing: TaptionDesignMetrics.microSpacing) {
            ForEach(items, id: \.self) { item in
                let isSelected = selectedItem == item
                let itemIsEnabled = isEnabled(item)
                Button {
                    onSelect(item)
                } label: {
                    Text(title(item))
                        .font(.system(
                            size: TaptionPopupMetrics.actionFontSize,
                            weight: isSelected ? .semibold : .regular
                        ))
                        .foregroundStyle(
                            isSelected
                                ? (usesAccentUnderline ? editorInterfaceSettings.palette.accentPrimary : editorInterfaceSettings.palette.accentOnPrimary)
                                : (usesAccentUnderline ? editorInterfaceSettings.palette.secondaryText : editorInterfaceSettings.palette.chromeInk(0.72))
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, scrolls ? TaptionDesignMetrics.standardSpacing : 0)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: TaptionPopupMetrics.rowHeight)
                        .background(
                            isSelected && !usesAccentUnderline
                                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                : Color.clear
                        )
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: TaptionDesignMetrics.controlCornerRadius - 2,
                                style: .continuous
                            )
                        )
                        .overlay(alignment: .bottom) {
                            if usesAccentUnderline && isSelected {
                                Rectangle()
                                    .fill(editorInterfaceSettings.palette.accentPrimary)
                                    .frame(height: 2)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!itemIsEnabled)
                .opacity(itemIsEnabled && !isDimmed(item) ? 1 : 0.45)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    if showsPremiumBadge(item) {
                        PremiumCrownBadgeView(compact: true)
                            .offset(x: 4, y: 4)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottom) {
                    if let fraction = progress(item) {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(editorInterfaceSettings.palette.chromeInk(0.16))
                                Capsule()
                                    .fill(
                                        progressTint
                                            ?? editorInterfaceSettings.palette.accentPrimary
                                    )
                                    .frame(
                                        width: geometry.size.width
                                            * CGFloat(min(1, max(0, fraction)))
                                    )
                            }
                        }
                        .frame(height: 3)
                        .padding(.horizontal, 4)
                        .padding(.bottom, TaptionDesignMetrics.hairlineSpacing)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier(
                            "progress.\(accessibilityIdentifier(item))"
                        )
                    }
                }
                // CMP015C-D A11Y-24: the crown overlay carries no text for assistive
                // technology, so a locked tab says "Premium" as its value.
                .accessibilityValue(
                    showsPremiumBadge(item)
                        ? appUILocalization.text(
                            AppUIStrings.settingsSubtitleSaveFormatPremiumLockedTitle
                        )
                        : ""
                )
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                .accessibilityIdentifier(accessibilityIdentifier(item))
                .id(item)
            }
        }
    }
}

/// Shared primary action used by the Auto Caption, VAD and Cut Analysis
/// footers. Callers own only the action and availability; the rendered theme,
/// hit target and disabled treatment stay identical across tabs.
struct PrimaryEditorFooterActionButton: View {
    let title: String
    var systemImage: String? = nil
    var isProminent = true
    var isEnabled = true
    let action: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Button(action: action) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
            }
            .font(TaptionPopupTextRole.action.font)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .foregroundStyle(
                isEnabled
                    ? (isProminent
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : editorInterfaceSettings.palette.chromeInk(0.8))
                    : editorInterfaceSettings.palette.mutedText
            )
            .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
            .padding(
                .horizontal,
                TaptionButtonFamily.listRowAction.metrics.horizontalPadding
            )
            .background(
                isProminent
                    ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                    : editorInterfaceSettings.palette.subtleControlFill
            )
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(
                    isProminent ? 0.16 : 0.14
                )
            )
        }
        .buttonStyle(.plain)
        .taptionButtonFamilyHitTarget(.touchWidgetAction)
        .disabled(!isEnabled)
        .accessibilityLabel(title)
    }
}


struct SubtitleImportRepairPopupView: View {
    let prompt: SubtitleImportRepairPromptState
    let onConfirm: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(uiText(AppUIStrings.subtitleImportRepairTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(importRepairDetailText)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Spacer(minLength: 0)
                Button(uiText(AppUIStrings.subtitleImportRepairOKTitle), action: onConfirm)
                    .buttonStyle(.plain)
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .taptionButtonFamilyBox(.popupPrimary)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                    )
                    .accessibilityIdentifier("button.subtitle_import_repair.ok")
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.standardCardWidth)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleImportRepairTitle))
        .accessibilityValue(prompt.accessibilityValue)
        .accessibilityIdentifier("popup.subtitle_import_repair")
    }

    private var importRepairDetailText: String {
        appUILocalization.text(
            AppUIStrings.subtitleImportRepairDetailTemplate,
            replacements: ["{count}": "\(prompt.overlappingSegmentCount)"]
        )
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

/// Project-open damage repair OFFER.
///
/// Owner batch 2026-08-04 (L): this was the last app popup still drawn by a
/// system `.alert`, so it alone ignored the selected theme and the shared popup
/// chrome. It now uses the same card, type scale, ink weights and button row as
/// its sibling repair popup; every color resolves through
/// `editorInterfaceSettings.palette`, so all 15 themes (including the 6 light
/// ones) carry it. Behavior is unchanged: `[Repair]` and `[Later]` remain the
/// only two decisions, and each still carries the presented prompt value.
struct SubtitleDamageRepairPopupView: View {
    let prompt: SubtitleDamageRepairPromptState
    let onRepair: () -> Void
    let onLater: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(uiText(AppUIStrings.subtitleDamageRepairTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(damageRepairDetailText)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Spacer(minLength: 0)

                Button(uiText(AppUIStrings.subtitleDamageRepairLaterTitle), action: onLater)
                    .buttonStyle(.plain)
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.88))
                    .taptionButtonFamilyBox(.popupSecondary)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.chromeOutline(0.22)
                    )
                    .accessibilityIdentifier("button.subtitle_damage_repair.later")

                Button(uiText(AppUIStrings.subtitleDamageRepairConfirmTitle), action: onRepair)
                    .buttonStyle(.plain)
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .taptionButtonFamilyBox(.popupPrimary)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                    )
                    .accessibilityIdentifier("button.subtitle_damage_repair.repair")
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.standardCardWidth)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleDamageRepairTitle))
        .accessibilityValue(prompt.accessibilityValue)
        .accessibilityIdentifier("popup.subtitle_damage_repair")
    }

    /// Same two sentences the alert composed, in the same order: the repairable
    /// count, then the manual-review count only when there is one.
    private var damageRepairDetailText: String {
        var message = appUILocalization.text(
            AppUIStrings.subtitleDamageRepairDetailTemplate,
            replacements: ["{count}": "\(prompt.repairableSegmentCount)"]
        )
        if prompt.manualReviewSegmentCount > 0 {
            message += "\n"
            message += appUILocalization.text(
                AppUIStrings.subtitleDamageRepairManualReviewDetailTemplate,
                replacements: ["{count}": "\(prompt.manualReviewSegmentCount)"]
            )
        }
        return message
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct SubtitleSpeakerSavePopupView: View {
    let prompt: SubtitleSpeakerSavePromptState
    let onSavePlain: () -> Void
    let onSaveSpeakerColors: () -> Void
    let onCancel: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
                Image(systemName: "person.3.sequence.fill")
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptDetail))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(uiText(AppUIStrings.subtitleSaveCurrentFileTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                    .frame(width: 90, alignment: .leading)

                Text(prompt.targetFilename)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(TaptionPopupMetrics.contentPadding)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
            )

            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Button(uiText(AppUIStrings.subtitleSpeakerSavePromptCancelTitle), action: onCancel)
                    .buttonStyle(.plain)
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.88))
                    .taptionButtonFamilyBox(.popupSecondary)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.chromeOutline(0.22)
                    )
                    .accessibilityIdentifier("button.subtitle_speaker_save.cancel")

                Spacer(minLength: 0)

                speakerSaveOptionButton(
                    title: uiText(AppUIStrings.subtitleSpeakerSavePromptPlainTitle),
                    isSelected: prompt.suggestedMode == .plain,
                    accessibilityIdentifier: "button.subtitle_speaker_save.plain",
                    action: onSavePlain
                )

                speakerSaveOptionButton(
                    title: uiText(AppUIStrings.subtitleSpeakerSavePromptSpeakerColorsTitle),
                    isSelected: prompt.suggestedMode == .speakerColorTags,
                    accessibilityIdentifier: "button.subtitle_speaker_save.speaker_colors",
                    action: onSaveSpeakerColors
                )
            }

            Text(
                appUILocalization.text(
                    AppUIStrings.subtitleSpeakerSavePromptRecommendedTitle
                ) + ": " + uiText(
                    prompt.suggestedMode == .speakerColorTags
                        ? AppUIStrings.subtitleSpeakerSavePromptSpeakerColorsTitle
                        : AppUIStrings.subtitleSpeakerSavePromptPlainTitle
                )
            )
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .regular
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.54))
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.standardCardWidth)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleSpeakerSavePromptTitle))
        .accessibilityValue(prompt.accessibilityValue)
        .accessibilityIdentifier("popup.subtitle_speaker_save")
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    @ViewBuilder
    private func speakerSaveOptionButton(
        title: String,
        isSelected: Bool,
        accessibilityIdentifier: String,
        action: @escaping () -> Void
    ) -> some View {
        let foregroundColor: Color = isSelected
            ? editorInterfaceSettings.palette.accentOnPrimary
            : editorInterfaceSettings.palette.chromeInk(0.88)
        let backgroundColor: Color = isSelected
            ? editorInterfaceSettings.palette.accentPrimaryStrongFill
            : editorInterfaceSettings.palette.chromeWash(0.045)
        let borderWidth: CGFloat = isSelected ? 0 : 1

        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(foregroundColor)
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .padding(.horizontal, 16)
            .background(backgroundColor)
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
                    editorInterfaceSettings.palette.chromeOutline(0.18),
                    lineWidth: borderWidth
                )
            )
            .accessibilityIdentifier(accessibilityIdentifier)
    }
}

struct KeyboardAccessibilitySentinel: View {
    let label: String
    let identifier: String

    var body: some View {
        Text(label)
            .font(.system(size: 1, weight: .regular))
            .foregroundStyle(Color.clear)
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
    }
}

struct AV1TranscodingPromptPopupView: View {
    let codecName: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
                Image(systemName: "video.badge.plus")
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(appUILocalization.text("\(codecName) Video Detected"))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(appUILocalization.text("This video is encoded in \(codecName). To open it in FINALiER, it will be transcoded to H.265 (HEVC) while preserving its resolution, duration, and audio."))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Spacer(minLength: 0)

                Button(appUILocalization.text("Cancel"), action: onCancel)
                    .buttonStyle(.plain)
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.88))
                    .taptionButtonFamilyBox(.popupSecondary)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.chromeOutline(0.22)
                    )
                    .accessibilityIdentifier("button.av1_transcode.cancel")

                Button(appUILocalization.text("Transcode"), action: onConfirm)
                    .buttonStyle(.plain)
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .taptionButtonFamilyBox(.popupPrimary)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                            style: .continuous
                        )
                    )
                    .accessibilityIdentifier("button.av1_transcode.confirm")
            }
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .frame(maxWidth: TaptionPopupMetrics.standardCardWidth)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(appUILocalization.text("AV1 Video Transcode Prompt"))
        .accessibilityIdentifier("popup.av1_transcode")
    }
}
