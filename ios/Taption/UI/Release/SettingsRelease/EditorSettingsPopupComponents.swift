import SwiftUI

struct SettingsPopupSectionLabel: View {
    let title: String
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        // UXD015H T5: a section label sits one step above the 14 pt row titles
        // it heads.
        Text(title)
            .font(.system(
                size: TaptionTypographyMetrics.sectionTitleFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
    }
}

private struct SettingsPopupValueChrome: ViewModifier {
    let width: CGFloat?
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    func body(content: Content) -> some View {
        content
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .tint(editorInterfaceSettings.palette.accentPrimary)
            .frame(width: width)
            .frame(minHeight: EditorSettingsPopupView.Metrics.valueBadgeHeight)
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

extension View {
    func settingsPopupValueChrome(width: CGFloat? = nil) -> some View {
        modifier(SettingsPopupValueChrome(width: width))
    }
}

struct SettingsPopupDropdownLabel<Content: View>: View {
    enum Height {
        case compact
        case standard

        var value: CGFloat {
            switch self {
            case .compact: TaptionSettingsDropdownMetrics.compactVisibleHeight
            case .standard: TaptionSettingsDropdownMetrics.standardVisibleHeight
            }
        }
    }

    let width: CGFloat?
    let height: Height
    let content: Content
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        width: CGFloat? = nil,
        height: Height = .standard,
        @ViewBuilder content: () -> Content
    ) {
        self.width = width
        self.height = height
        self.content = content()
    }

    var body: some View {
        HStack(spacing: TaptionPopupMetrics.rowSpacing) {
            content
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
        }
        .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        .padding(.horizontal, TaptionSettingsDropdownMetrics.horizontalPadding)
        .frame(width: width)
        .frame(minHeight: height.value)
        .background(editorInterfaceSettings.palette.badgeBackground)
        .taptionSoftControlChrome(border: editorInterfaceSettings.palette.border)
    }
}

struct SettingsPopupSliderValueControl: View {
    let value: Binding<Double>
    let range: ClosedRange<Double>
    let step: Double
    let valueText: String
    let minLabel: String
    let maxLabel: String
    let decreaseAccessibilityLabel: String
    let increaseAccessibilityLabel: String
    let accessibilityID: String
    var valueWidth: CGFloat = EditorSettingsPopupView.Metrics.sliderValueBadgeWidth
    var isEnabled = true
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                sliderControls
                valueBadge
            }

            VStack(alignment: .trailing, spacing: TaptionDesignMetrics.microSpacing) {
                sliderControls
                valueBadge
            }
        }
    }

    private var sliderControls: some View {
        HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
            boundButton(
                title: minLabel,
                accessibilityLabel: decreaseAccessibilityLabel,
                accessibilityID: "\(accessibilityID).decrease",
                alignment: .trailing,
                isEnabled: isEnabled && value.wrappedValue > range.lowerBound
            ) {
                value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
            }

            Slider(value: value, in: range, step: step)
                .tint(editorInterfaceSettings.palette.accentPrimary)
                .disabled(!isEnabled)
                .accessibilityValue(valueText)
                .accessibilityIdentifier(accessibilityID)
                .frame(width: EditorSettingsPopupView.Metrics.sliderControlWidth)

            boundButton(
                title: maxLabel,
                accessibilityLabel: increaseAccessibilityLabel,
                accessibilityID: "\(accessibilityID).increase",
                alignment: .leading,
                isEnabled: isEnabled && value.wrappedValue < range.upperBound
            ) {
                value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
            }
        }
    }

    private var valueBadge: some View {
        Text(valueText)
            .font(.system(
                size: TaptionTypographyMetrics.timecodeFontSize,
                weight: .semibold,
                design: .monospaced
            ))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .settingsPopupValueChrome(width: valueWidth)
    }

    private func boundButton(
        title: String,
        accessibilityLabel: String,
        accessibilityID: String,
        alignment: Alignment,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight,
                    alignment: alignment
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityID)
    }
}

struct SettingsPopupToggleControl: View {
    @Environment(\.appUILocalization) private var appUILocalization
    let title: String
    let detail: String?
    let isOn: Bool
    let isEnabled: Bool
    let accessibilityID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // The shared switch already reads `\.isEnabled` (set by the
            // `.disabled` below) and dims with the 0.40 disabled token, so a
            // second opacity here would dim the control twice.
            TaptionStandardToggleSwitch(isOn: isOn)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail ?? "")
        .accessibilityValue(
            appUILocalization.text(
                isOn
                    ? AppUIStrings.commonOnAccessibilityValue
                    : AppUIStrings.commonOffAccessibilityValue
            )
        )
        .accessibilityIdentifier(accessibilityID)
    }
}

struct SettingsPopupCard<Content: View>: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(TaptionDesignMetrics.standardSpacing)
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
}

struct SettingsPopupSegmentedControl<Value: Hashable>: View {
    let selection: Binding<Value>
    let options: [SettingsSegmentedOption<Value>]
    let accessibilityID: String
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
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
                            size: TaptionPopupMetrics.actionFontSize,
                            weight: isSelected ? .semibold : .medium
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: TaptionPopupMetrics.rowHeight)
                        .background(
                            optionShape.fill(
                                isSelected
                                    ? editorInterfaceSettings.palette.selectedControlFill
                                    : editorInterfaceSettings.palette.subtleControlFill
                            )
                        )
                        .overlay(
                            optionShape.strokeBorder(
                                isSelected
                                    ? editorInterfaceSettings.palette.accentPrimaryBorder
                                    : editorInterfaceSettings.palette.cardBorder,
                                lineWidth: isSelected ? 2 : 1
                            )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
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
}

struct SettingsPopupFooterActionButton: View {
    let title: String
    let accessibilityID: String
    let isProminent: Bool
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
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
}

extension EditorSettingsPopupView {
    @ViewBuilder
    func infoPopupOverlay(_ info: SettingsInfoPopupContent) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture { activeInfoPopup = nil }

            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                    Text(info.title)
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        activeInfoPopup = nil
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.buttonFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, TaptionPopupMetrics.rowSpacing)
                            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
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
                                    .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.info.close")
                }

                Text(info.detail)
                    .font(.system(
                        size: TaptionTypographyMetrics.bodyFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(TaptionDesignMetrics.standardPadding)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 320 : 420, 420), alignment: .leading)
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .padding(.horizontal, TaptionPopupMetrics.contentPadding)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.info")
    }

}
