import SwiftUI

struct SettingsPopupCard<Content: View>: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EditorSettingsPopupView.Metrics.panelPadding)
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
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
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
                            optionShape.stroke(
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

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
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
                            .padding(.horizontal, 10)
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
            .padding(.horizontal, 28)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.info")
    }

}
