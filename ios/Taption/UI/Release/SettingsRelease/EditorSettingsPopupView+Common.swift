import SwiftUI

struct SettingsSegmentedOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    let id: String

    init(value: Value, title: String, id: String? = nil) {
        self.value = value
        self.title = title
        self.id = id ?? title
    }
}

extension EditorSettingsPopupView {
    func settingHeader(title: String, detail: String) -> some View {
        HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(title)
                .font(.system(size: Metrics.titleFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Button {
                activeInfoPopup = SettingsInfoPopupContent(
                    id: title,
                    title: title,
                    detail: detail
                )
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.infoAccentColor)
                    .frame(width: Metrics.detailButtonSize, height: Metrics.detailButtonSize)
                    // UXD015H C17: 44 pt finger target, layout unchanged.
                    .padding(Metrics.detailButtonHitInset)
                    .contentShape(Rectangle())
                    .padding(-Metrics.detailButtonHitInset)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                appUILocalization.text("\(title) info")
            )
            .accessibilityHint(detail)
            .accessibilityIdentifier("button.settings.info.\(sanitizedAccessibilityID(from: title))")
        }
    }

    func settingLabelCell(title: String, detail: String, minWidth: CGFloat = 118) -> some View {
        settingHeader(title: title, detail: detail)
            .frame(minWidth: minWidth, alignment: .leading)
    }

    func settingCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        SettingsPopupCard(content: content)
    }

    func settingToggleRow(
        title: String,
        detail: String,
        isOn: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        return settingCard {
            HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                settingLabelCell(title: title, detail: detail)

                Spacer(minLength: TaptionPopupMetrics.rowSpacing)

                SettingsPopupToggleControl(
                    title: title,
                    detail: detail,
                    isOn: isOn,
                    isEnabled: true,
                    accessibilityID: accessibilityID,
                    action: action
                )
            }
        }
    }

    func steppedValueRow(
        title: String,
        detail: String,
        valueText: String,
        valueMinWidth: CGFloat = 70,
        decreaseAccessibilityID: String,
        increaseAccessibilityID: String,
        isDecreaseEnabled: Bool,
        isIncreaseEnabled: Bool,
        onDecrease: @escaping () -> Void,
        onIncrease: @escaping () -> Void
    ) -> some View {
        settingCard {
            HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                settingLabelCell(title: title, detail: detail)

                Spacer(minLength: TaptionPopupMetrics.rowSpacing)

                sizeStepButton(
                    title: "-",
                    accessibilityID: decreaseAccessibilityID,
                    isEnabled: isDecreaseEnabled,
                    action: onDecrease
                )

                Text(valueText)
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: valueMinWidth, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.microCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.microCornerRadius,
                            style: .continuous
                        )
                        .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                    )

                sizeStepButton(
                    title: "+",
                    accessibilityID: increaseAccessibilityID,
                    isEnabled: isIncreaseEnabled,
                    action: onIncrease
                )

            }
        }
    }

    func sliderValueRow(
        title: String,
        detail: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String,
        minLabel: String,
        maxLabel: String,
        accessibilityID: String,
        valueWidth: CGFloat = Metrics.sliderValueBadgeWidth
    ) -> some View {
        let decreaseAccessibilityLabel = title + ", "
            + appUILocalization.text(AppUIStrings.settingsSliderDecreaseAccessibilityTitle)
        let increaseAccessibilityLabel = title + ", "
            + appUILocalization.text(AppUIStrings.settingsSliderIncreaseAccessibilityTitle)

        let control = SettingsPopupSliderValueControl(
            value: value,
            range: range,
            step: step,
            valueText: valueText,
            minLabel: minLabel,
            maxLabel: maxLabel,
            decreaseAccessibilityLabel: decreaseAccessibilityLabel,
            increaseAccessibilityLabel: increaseAccessibilityLabel,
            accessibilityID: accessibilityID,
            valueWidth: valueWidth
        )

        return settingCard {
            // UXD015C4: the slider group is 314 pt wide (44 + 140 + 44 buttons,
            // 58 badge, three gaps), so beside the 118 pt label cell the row
            // needs ~440 pt and widened the whole scroll body past a phone.
            // Compact width puts the label on its own line and the group on a
            // trailing line of its own; regular width keeps the one-line row.
            if horizontalSizeClass == .compact {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    settingLabelCell(title: title, detail: detail)
                    control
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                    settingLabelCell(title: title, detail: detail)

                    Spacer(minLength: TaptionPopupMetrics.rowSpacing)

                    control
                }
            }
        }
    }

    func sizeStepButton(
        title: String,
        accessibilityID: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(width: Metrics.stepButtonWidth, height: Metrics.stepButtonHeight)
                .background(
                    isEnabled
                        ? editorInterfaceSettings.palette.subtleControlFill
                        : editorInterfaceSettings.palette.subtleControlFill.opacity(0.65)
                )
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
                        editorInterfaceSettings.palette.cardBorder.opacity(isEnabled ? 1 : 0.6),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    func settingsFooterButton(
        title: String,
        accessibilityID: String,
        isProminent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: title,
            accessibilityID: accessibilityID,
            isProminent: isProminent,
            action: action
        )
    }

    func settingsSegmentedControl<Value: Hashable>(
        selection: Binding<Value>,
        options: [SettingsSegmentedOption<Value>],
        accessibilityID: String
    ) -> some View {
        SettingsPopupSegmentedControl(
            selection: selection,
            options: options,
            accessibilityID: accessibilityID
        )
    }

    func segmentedSettingRow<Value: Hashable>(
        title: String,
        detail: String,
        selection: Binding<Value>,
        options: [SettingsSegmentedOption<Value>],
        accessibilityID: String,
        maxControlWidth: CGFloat = 240
    ) -> some View {
        settingCard {
            HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                settingLabelCell(title: title, detail: detail)
                Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                settingsSegmentedControl(
                    selection: selection,
                    options: options,
                    accessibilityID: accessibilityID
                )
                .frame(maxWidth: maxControlWidth)
            }
        }
    }

    func menuSettingRow<Label: View>(
        title: String,
        detail: String,
        @ViewBuilder label: () -> Label
    ) -> some View {
        settingCard {
            HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                settingLabelCell(title: title, detail: detail)
                Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                label()
            }
        }
    }

    func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    func combinedInfoDetail(_ detail: String, extraDetail: String? = nil) -> String {
        guard let extraDetail, !extraDetail.isEmpty else { return detail }
        return "\(detail)\n\n\(extraDetail)"
    }

    func sanitizedAccessibilityID(from title: String) -> String {
        title
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }
}
