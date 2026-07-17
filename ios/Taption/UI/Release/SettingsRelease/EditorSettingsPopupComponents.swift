import SwiftUI

extension EditorSettingsPopupView {
    @ViewBuilder
    func infoPopupOverlay(_ info: SettingsInfoPopupContent) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture { activeInfoPopup = nil }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(info.title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        activeInfoPopup = nil
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.info.close")
                }

                Text(info.detail)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 320 : 420, 420), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.info")
    }

    @ViewBuilder
    func internalSettingsOverlay(_ configuration: InternalBuildConfiguration) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture { isInternalSettingsPresented = false }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(uiText(AppUIStrings.internalSettingsPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        isInternalSettingsPresented = false
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.internal.close")
                }

                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.internalSettingsProductSurfaceTitle),
                        detail: uiText(AppUIStrings.internalSettingsProductSurfaceDetail)
                    )

                    settingsSegmentedControl(
                        selection: Binding(
                            get: { configuration.productSurfaceMode },
                            set: { onUpdateInternalProductSurfaceMode($0) }
                        ),
                        options: [
                            SettingsSegmentedOption(
                                value: .release,
                                title: uiText(AppUIStrings.internalSettingsReleaseModeTitle)
                            ),
                            SettingsSegmentedOption(
                                value: .beta,
                                title: uiText(AppUIStrings.internalSettingsBetaModeTitle)
                            )
                        ],
                        accessibilityID: "picker.settings.internal.product_surface"
                    )
                }

                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.internalSettingsAccessModeTitle),
                        detail: uiText(AppUIStrings.internalSettingsAccessModeDetail)
                    )

                    settingsSegmentedControl(
                        selection: Binding(
                            get: { configuration.accessMode },
                            set: { onUpdateInternalAccessMode($0) }
                        ),
                        options: [
                            SettingsSegmentedOption(
                                value: .free,
                                title: uiText(AppUIStrings.internalSettingsFreeModeTitle)
                            ),
                            SettingsSegmentedOption(
                                value: .paid,
                                title: uiText(AppUIStrings.internalSettingsPaidModeTitle)
                            )
                        ],
                        accessibilityID: "picker.settings.internal.access_mode"
                    )
                }

                HStack {
                    settingsFooterButton(
                        title: uiText(AppUIStrings.internalSettingsResetTitle),
                        accessibilityID: "button.settings.internal.reset",
                        isProminent: false
                    ) {
                        onResetInternalBuildConfiguration()
                    }

                    Spacer()
                }
            }
            .padding(10)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 320 : 420, 420), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.internal")
    }
}
