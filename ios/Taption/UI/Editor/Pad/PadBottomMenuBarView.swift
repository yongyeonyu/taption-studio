import SwiftUI

struct PadBottomMenuBarView: View {
    let statusMessage: String
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onVoice: () -> Void
    let onSettings: () -> Void
    let isVoiceEnabled: Bool
    let showsVoiceMenu: Bool
    let showsFCPXMLMenu: Bool
    let showsLumaMenu: Bool
    let isVoiceScriptModeActive: Bool
    let isVoiceScriptRecordingActive: Bool
    let isVideoLoaded: Bool
    let isPlaying: Bool
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    let onSaveSRT: () -> Void
    let onExportFCPXML: (FinalCutProjectExportVideoMode) -> Void
    let onExportLuma: () -> Void
    let onStyle: () -> Void
    let isPremiumActive: Bool
    let transportLiftAdjustment: CGFloat
    var selectedMenuID: BottomMenuItemID?
    let onHelp: () -> Void
    let onExit: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var voiceBlinkActive = false
    @State private var voiceBlinkTimer: Timer?

    private let transportButtonSize: CGFloat = 62 * 0.7
    private let transportIconSize: CGFloat = 44 * 0.7
    private let transportReservedWidth: CGFloat = 362 * 0.7
    private let transportVerticalLift: CGFloat = 12 * 0.7
    private let transportHorizontalSpacing: CGFloat = 6 * 0.7

    var body: some View {
        GeometryReader { proxy in
            let safeBottomInset = max(0, proxy.safeAreaInsets.bottom)
            let isAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
            let transportLift: CGFloat = isAtTop
                ? (transportLiftAdjustment - 6)
                : (transportVerticalLift + max(0, safeBottomInset - 2))
            let chromeStyle = editorInterfaceSettings.palette

            ZStack {
                Text(statusMessage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(chromeStyle.secondaryText)
                    .lineLimit(1)
                    .opacity(0)
                    .accessibilityIdentifier("label.status")

                FooterVideoTransportControlsView(
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    compact: false,
                    size: transportButtonSize,
                    iconFontSize: transportIconSize,
                    buttonSpacing: transportHorizontalSpacing,
                    onJumpBackward: onJumpBackward,
                    onStepBackwardFrame: onStepBackwardFrame,
                    onTogglePlayback: onTogglePlayback,
                    onStepForwardFrame: onStepForwardFrame,
                    onJumpForward: onJumpForward
                )
                .frame(width: transportReservedWidth, alignment: .center)
                .offset(y: -transportLift)

                HStack(alignment: .bottom, spacing: 18) {
                    leftMenuGroup
                    Spacer(minLength: 20)
                    rightMenuGroup
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(chromeStyle.panelBackground)
        }
        .onAppear(perform: updateVoiceBlinking)
        .onChange(of: isVoiceScriptModeActive) { _, _ in
            updateVoiceBlinking()
        }
        .onChange(of: isVoiceScriptRecordingActive) { _, _ in
            updateVoiceBlinking()
        }
        .onDisappear {
            voiceBlinkTimer?.invalidate()
            voiceBlinkTimer = nil
            voiceBlinkActive = false
        }
    }

    private var leftMenuGroup: some View {
        HStack(spacing: 14) {
            footerButton(.openFiles, AppUIStrings.openFilesMenuTitle, action: onOpenFiles)
            footerButton(.openVideo, AppUIStrings.openVideoMenuTitle, action: onOpenVideo)
            footerButton(.save, AppUIStrings.saveMenuTitle, action: onSaveSRT)
            if showsFCPXMLMenu {
                fcpxmlMenu
            }
            if showsLumaMenu {
                lumaMenu
            }
        }
    }

    private var fcpxmlMenu: some View {
        Menu {
            Button(uiText(AppUIStrings.fcpxmlExportIPadMenuTitle)) {
                onExportFCPXML(.ipad)
            }
            Button(uiText(AppUIStrings.fcpxmlExportMacBookMenuTitle)) {
                onExportFCPXML(.macbook)
            }
            Button(uiText(AppUIStrings.fcpxmlExportExcludeVideoMenuTitle)) {
                onExportFCPXML(.excludeVideo)
            }
        } label: {
            Text(uiText(AppUIStrings.fcpxmlExportMenuTitle))
                .font(.system(size: 16, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(minWidth: 44, minHeight: 34)
                .contentShape(Rectangle())
                .overlay(alignment: .topLeading) {
                    if !isPremiumActive {
                        PremiumCrownBadgeView(compact: true)
                            .offset(x: -3, y: -2)
                    }
                }
                .foregroundStyle(
                    BottomMenuItemPresentation.foregroundColor(
                        isEnabled: true,
                        isSelected: selectedMenuID == .fcpxml,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .opacity(BottomMenuItemPresentation.enabledTextOpacity)
                )
                .offset(y: BottomMenuItemPresentation.loweredTextOffsetY)
        }
        .accessibilityLabel(uiText(AppUIStrings.fcpxmlExportMenuTitle))
        .accessibilityIdentifier("button.fcpxml")
    }

    private var lumaMenu: some View {
        Button {
            onExportLuma()
        } label: {
            Text(uiText(AppUIStrings.lumaMenuTitle))
                .font(.system(size: 16, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(minWidth: 44, minHeight: 34)
                .contentShape(Rectangle())
                .overlay(alignment: .topLeading) {
                    if !isPremiumActive {
                        PremiumCrownBadgeView(compact: true)
                            .offset(x: -3, y: -2)
                    }
                }
                .foregroundStyle(
                    BottomMenuItemPresentation.foregroundColor(
                        isEnabled: true,
                        isSelected: selectedMenuID == .luma,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .opacity(BottomMenuItemPresentation.enabledTextOpacity)
                )
                .offset(y: BottomMenuItemPresentation.loweredTextOffsetY)
        }
        .accessibilityLabel(uiText(AppUIStrings.lumaMenuTitle))
        .accessibilityIdentifier("button.luma")
    }

    private var rightMenuGroup: some View {
        HStack(spacing: 14) {
            if showsVoiceMenu {
                footerButton(
                    .voice,
                    AppUIStrings.voiceMenuTitle,
                    isEnabled: isVoiceEnabled,
                    overrideColor: voiceIndicatorColor,
                    showsPremiumBadge: !isPremiumActive,
                    action: onVoice
                )
            }
            footerButton(
                .style,
                AppUIStrings.styleMenuTitle,
                action: onStyle
            )
            footerButton(.settings, AppUIStrings.settingsMenuTitle, action: onSettings)
            footerButton(.help, AppUIStrings.helpMenuTitle, action: onHelp)
            footerButton(.exit, AppUIStrings.exitMenuTitle, action: onExit)
        }
    }

    private func footerButton(
        _ itemID: BottomMenuItemID,
        _ title: String,
        isEnabled: Bool = true,
        overrideColor: Color? = nil,
        showsPremiumBadge: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        BottomMenuTextButton(
            itemID: itemID,
            title: uiText(title),
            isEnabled: isEnabled,
            overrideColor: overrideColor,
            showsPremiumBadge: showsPremiumBadge,
            selectedMenuID: selectedMenuID,
            accessibilityID: "button.\(itemID.rawValue)",
            compactMenuFontSize: 16,
            minHeight: 34,
            action: action
        )
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private var voiceIndicatorColor: Color? {
        guard isVoiceScriptModeActive else { return nil }
        let base = editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : Color(red: 1.0, green: 0.12, blue: 0.35)
        guard isVoiceScriptRecordingActive else {
            return base
        }
        return base.opacity(voiceBlinkActive ? 0.98 : 0.52)
    }

    private func updateVoiceBlinking() {
        voiceBlinkTimer?.invalidate()
        voiceBlinkTimer = nil
        guard isVoiceScriptModeActive, isVoiceScriptRecordingActive else {
            voiceBlinkActive = false
            return
        }
        voiceBlinkActive = true
        voiceBlinkTimer = Timer.scheduledTimer(withTimeInterval: 0.62, repeats: true) { _ in
            voiceBlinkActive.toggle()
        }
    }
}
