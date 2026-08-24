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
        HStack(alignment: .center, spacing: 6) {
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
                    .foregroundStyle(editorInterfaceSettings.palette.contextHelpBadgeAccent)
                    .frame(width: Metrics.detailButtonSize, height: Metrics.detailButtonSize)
                    .contentShape(Rectangle())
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
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Metrics.panelPadding)
            .background(editorInterfaceSettings.palette.chromeWash(0.035))
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
            )
    }

    func settingToggleRow(
        title: String,
        detail: String,
        isOn: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        return settingCard {
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(title: title, detail: detail)

                Spacer(minLength: 10)

                Button(action: action) {
                    TaptionStandardToggleSwitch(isOn: isOn)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityHint(detail)
                .accessibilityValue(isOn ? "on" : "off")
                .accessibilityIdentifier(accessibilityID)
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
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(title: title, detail: detail)

                Spacer(minLength: 10)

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

        return settingCard {
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(title: title, detail: detail)

                Spacer(minLength: 8)

                Button {
                    value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
                } label: {
                    Text(minLabel)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight,
                            alignment: .trailing
                        )
                }
                .buttonStyle(.plain)
                .disabled(value.wrappedValue <= range.lowerBound)
                .accessibilityLabel(decreaseAccessibilityLabel)
                .accessibilityIdentifier("\(accessibilityID).decrease")

                Slider(value: value, in: range, step: step)
                    .tint(editorInterfaceSettings.palette.accentPrimary)
                    .accessibilityValue(valueText)
                    .accessibilityIdentifier(accessibilityID)
                    .frame(width: Metrics.sliderControlWidth)

                Button {
                    value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
                } label: {
                    Text(maxLabel)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight,
                            alignment: .leading
                        )
                }
                .buttonStyle(.plain)
                .disabled(value.wrappedValue >= range.upperBound)
                .accessibilityLabel(increaseAccessibilityLabel)
                .accessibilityIdentifier("\(accessibilityID).increase")

                Text(valueText)
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(width: valueWidth, height: Metrics.valueBadgeHeight)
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
        Button(action: action) {
            Text(title)
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(
                    isProminent
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : editorInterfaceSettings.palette.chromeInk(0.8)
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
        .accessibilityIdentifier(accessibilityID)
    }

    func settingsSegmentedControl<Value: Hashable>(
        selection: Binding<Value>,
        options: [SettingsSegmentedOption<Value>],
        accessibilityID: String
    ) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                let isSelected = selection.wrappedValue == option.value
                let radius = TaptionDesignMetrics.controlCornerRadius
                let optionShape = UnevenRoundedRectangle(
                    topLeadingRadius: index == 0 ? radius : 0,
                    bottomLeadingRadius: index == 0 ? radius : 0,
                    bottomTrailingRadius: index == options.count - 1 ? radius : 0,
                    topTrailingRadius: index == options.count - 1 ? radius : 0,
                    style: .continuous
                )
                Button {
                    selection.wrappedValue = option.value
                } label: {
                    Text(option.title)
                        .font(.system(
                            size: 12,
                            weight: isSelected ? .semibold : .medium
                        ))
                        .foregroundStyle(
                            isSelected
                                ? editorInterfaceSettings.palette.primaryText
                                : editorInterfaceSettings.palette.primaryText
                        )
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 32)
                        .background(
                            optionShape.fill(
                                isSelected
                                    ? editorInterfaceSettings.palette.selectedControlFill
                                    : editorInterfaceSettings.palette.subtleControlFill
                            )
                        )
                        .overlay(
                            optionShape
                                .stroke(
                                    isSelected
                                        ? editorInterfaceSettings.palette.accentPrimaryBorder
                                        : editorInterfaceSettings.palette.cardBorder,
                                    lineWidth: 1
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(accessibilityID).\(index)")
            }
        }
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityID)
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
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(title: title, detail: detail)
                Spacer(minLength: 8)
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
            HStack(alignment: .center, spacing: 10) {
                settingLabelCell(title: title, detail: detail)
                Spacer(minLength: 8)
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
