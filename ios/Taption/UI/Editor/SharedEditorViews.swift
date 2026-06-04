import SwiftUI

struct BottomMenuBarView: View {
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
    private let compactTransportButtonSize: CGFloat = 58 * 0.7
    private let expandedTransportButtonSize: CGFloat = 62 * 0.7
    private let compactTransportIconSize: CGFloat = 42 * 0.7
    private let expandedTransportIconSize: CGFloat = 44 * 0.7
    private let compactBarVerticalPadding: CGFloat = 2
    private let expandedBarVerticalPadding: CGFloat = 2
    private let compactBarBottomPadding: CGFloat = 1
    private let expandedBarBottomPadding: CGFloat = 1
    private let compactTransportReserveWidth: CGFloat = 338 * 0.7
    private let expandedTransportReserveWidth: CGFloat = 362 * 0.7
    private let compactTransportVerticalLift: CGFloat = 8 * 0.7
    private let expandedTransportVerticalLift: CGFloat = 12 * 0.7
    private let compactTransportHorizontalSpacing: CGFloat = 5 * 0.7
    private let expandedTransportHorizontalSpacing: CGFloat = 6 * 0.7
    private let footerSideButtonSize: CGFloat = 30

    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                PadBottomMenuBarView(
                    statusMessage: statusMessage,
                    onOpenFiles: onOpenFiles,
                    onOpenVideo: onOpenVideo,
                    onVoice: onVoice,
                    onSettings: onSettings,
                    isVoiceEnabled: isVoiceEnabled,
                    showsVoiceMenu: showsVoiceMenu,
                    showsFCPXMLMenu: showsFCPXMLMenu,
                    showsLumaMenu: showsLumaMenu,
                    isVoiceScriptModeActive: isVoiceScriptModeActive,
                    isVoiceScriptRecordingActive: isVoiceScriptRecordingActive,
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    onJumpBackward: onJumpBackward,
                    onStepBackwardFrame: onStepBackwardFrame,
                    onTogglePlayback: onTogglePlayback,
                    onStepForwardFrame: onStepForwardFrame,
                    onJumpForward: onJumpForward,
                    onSaveSRT: onSaveSRT,
                    onExportFCPXML: onExportFCPXML,
                    onExportLuma: onExportLuma,
                    onStyle: onStyle,
                    isPremiumActive: isPremiumActive,
                    transportLiftAdjustment: transportLiftAdjustment,
                    selectedMenuID: selectedMenuID,
                    onHelp: onHelp,
                    onExit: onExit
                )
            } else {
                PhoneBottomMenuBarView(
                    statusMessage: statusMessage,
                    onOpenFiles: onOpenFiles,
                    onOpenVideo: onOpenVideo,
                    onVoice: onVoice,
                    onSettings: onSettings,
                    isVoiceEnabled: isVoiceEnabled,
                    showsVoiceMenu: showsVoiceMenu,
                    showsFCPXMLMenu: showsFCPXMLMenu,
                    showsLumaMenu: showsLumaMenu,
                    isVoiceScriptModeActive: isVoiceScriptModeActive,
                    isVoiceScriptRecordingActive: isVoiceScriptRecordingActive,
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    onJumpBackward: onJumpBackward,
                    onStepBackwardFrame: onStepBackwardFrame,
                    onTogglePlayback: onTogglePlayback,
                    onStepForwardFrame: onStepForwardFrame,
                    onJumpForward: onJumpForward,
                    onSaveSRT: onSaveSRT,
                    onExportFCPXML: onExportFCPXML,
                    onExportLuma: onExportLuma,
                    onStyle: onStyle,
                    isPremiumActive: isPremiumActive,
                    transportLiftAdjustment: transportLiftAdjustment,
                    selectedMenuID: selectedMenuID,
                    onHelp: onHelp,
                    onExit: onExit
                )
            }
        }
    }
}

struct FooterMenuIconLabel: View {
    let symbolName: String
    let isSelected: Bool
    let accentColor: Color?
    let size: CGFloat
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Image(systemName: symbolName)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(iconColor)
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: min(12, size * 0.28), style: .continuous)
                    .stroke(strokeColor, lineWidth: 1)
            )
    }

    private var iconColor: Color {
        if let accentColor {
            return accentColor
        }
        return BottomMenuItemPresentation.foregroundColor(
            isEnabled: true,
            isSelected: isSelected,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
    }

    private var strokeColor: Color {
        if editorInterfaceSettings.whiteModeEnabled {
            return editorInterfaceSettings.palette.border.opacity(0.82)
        }
        return Color.white.opacity(0.16)
    }
}

struct FooterVideoTransportControlsView: View {
    let isVideoLoaded: Bool
    let isPlaying: Bool
    var compact = false
    var size: CGFloat? = nil
    let iconFontSize: CGFloat
    let buttonSpacing: CGFloat
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        HStack(spacing: buttonSpacing) {
            VideoTransportButton(
                title: "<<",
                symbolName: "backward.fill",
                accessibilityID: "button.video.prevCut",
                isEnabled: isVideoLoaded,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.62,
                action: onJumpBackward
            )
            VideoTransportButton(
                title: "<",
                symbolName: "chevron.left",
                accessibilityID: "button.video.prevFrame",
                isEnabled: isVideoLoaded,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                action: onStepBackwardFrame
            )
            VideoTransportButton(
                title: isPlaying ? "||" : "▶",
                symbolName: isPlaying ? "pause.fill" : "play.fill",
                accessibilityID: "button.video.playPause",
                isEnabled: isVideoLoaded,
                accentColor: BottomMenuItemPresentation.selectedColor(
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                ),
                showsAccent: isPlaying,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.70,
                action: onTogglePlayback
            )
            VideoTransportButton(
                title: ">",
                symbolName: "chevron.right",
                accessibilityID: "button.video.nextFrame",
                isEnabled: isVideoLoaded,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                action: onStepForwardFrame
            )
            VideoTransportButton(
                title: ">>",
                symbolName: "forward.fill",
                accessibilityID: "button.video.nextCut",
                isEnabled: isVideoLoaded,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.62,
                action: onJumpForward
            )
        }
        .padding(.horizontal, editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad ? 8 : 0)
        .padding(.vertical, editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad ? 4 : 0)
        .background(
            Group {
                if editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.black)
                }
            }
        )
        .padding(5)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.video.transport")
    }
}

struct VideoTransportButton: View {
    let title: String
    let symbolName: String?
    let accessibilityID: String
    let isEnabled: Bool
    var accentColor: Color? = nil
    var showsAccent = false
    let compact: Bool
    let size: CGFloat
    let iconFontSize: CGFloat
    var iconScale: CGFloat = 1
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Button(action: action) {
            Group {
                if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: iconFontSize * iconScale, weight: .semibold))
                } else {
                    Text(title)
                        .font(.system(size: iconFontSize * iconScale, weight: .bold, design: .monospaced))
                }
            }
            .foregroundStyle(iconColor)
            .frame(width: size, height: size)
            .overlay(
                RoundedRectangle(cornerRadius: min(12, size * 0.28), style: .continuous)
                    .stroke(strokeColor, lineWidth: 1)
            )
            .accessibilityIdentifier(accessibilityID)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
    }

    private var iconColor: Color {
        if isEnabled, showsAccent, let accentColor {
            return accentColor
        }
        if editorInterfaceSettings.whiteModeEnabled {
            return isEnabled
                ? editorInterfaceSettings.palette.primaryText
                : editorInterfaceSettings.palette.mutedText.opacity(0.55)
        }
        return isEnabled ? Color.white : Color.white.opacity(0.38)
    }

    private var strokeColor: Color {
        if editorInterfaceSettings.whiteModeEnabled {
            return editorInterfaceSettings.palette.border.opacity(isEnabled ? 0.82 : 0.48)
        }
        return Color.white.opacity(isEnabled ? 0.16 : 0.08)
    }
}

struct BottomMenuTextButton: View {
    let itemID: BottomMenuItemID
    let title: String
    var isEnabled = true
    var overrideColor: Color? = nil
    var showsPremiumBadge = false
    var selectedMenuID: BottomMenuItemID?
    let accessibilityID: String
    var compactMenuFontSize: CGFloat = 16
    var minHeight: CGFloat = 34
    let action: () -> Void

    private var isSelected: Bool {
        isEnabled && selectedMenuID == itemID
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: compactMenuFontSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(minWidth: 44, minHeight: minHeight)
                .contentShape(Rectangle())
                .overlay(alignment: .topLeading) {
                    if showsPremiumBadge {
                        PremiumCrownBadgeView(compact: true)
                            .offset(x: -3, y: -2)
                    }
                }
        }
        .buttonStyle(BottomMenuTextButtonStyle(isEnabled: isEnabled, isSelected: isSelected))
        .environment(\.bottomMenuOverrideColor, overrideColor)
        .disabled(!isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
        .accessibilityValue(isSelected ? "selected" : "normal")
    }
}

struct PremiumCrownBadgeView: View {
    var compact = false

    private var size: CGFloat {
        compact ? 14 : 17
    }

    private var iconSize: CGFloat {
        compact ? 7 : 9
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.93, blue: 0.46),
                            Color(red: 0.96, green: 0.74, blue: 0.14)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "crown.fill")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(Color(red: 0.42, green: 0.24, blue: 0.02))
                .offset(y: compact ? 0.2 : 0.4)
        }
        .frame(width: size, height: size)
        .overlay(
            Circle()
                .stroke(Color.white.opacity(0.5), lineWidth: 0.7)
        )
        .shadow(color: Color.black.opacity(0.28), radius: 2, y: 1)
        .accessibilityHidden(true)
    }
}

private struct BottomMenuTextButtonStyle: ButtonStyle {
    let isEnabled: Bool
    let isSelected: Bool
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.bottomMenuOverrideColor) private var overrideColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(
                (overrideColor ?? BottomMenuItemPresentation.foregroundColor(
                    isEnabled: isEnabled,
                    isSelected: isSelected,
                    isPressed: configuration.isPressed,
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                ))
                .opacity(BottomMenuItemPresentation.foregroundOpacity(isEnabled: isEnabled))
            )
            .offset(y: BottomMenuItemPresentation.loweredTextOffsetY)
    }
}

private struct BottomMenuOverrideColorKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

private extension EnvironmentValues {
    var bottomMenuOverrideColor: Color? {
        get { self[BottomMenuOverrideColorKey.self] }
        set { self[BottomMenuOverrideColorKey.self] = newValue }
    }
}

struct KeyboardEditBarView: View {
    var body: some View {
        HStack(spacing: 10) {
            Button(action: {}) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppUIStrings.keyboardEditSettingsTitle)
            .accessibilityIdentifier("button.keyboard_edit.settings")

            HStack {
                Text(AppUIStrings.keyboardEditPlaceholder)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.44))
                    .lineLimit(1)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(Color.white.opacity(0.10))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.12), lineWidth: 1))
            .accessibilityIdentifier("label.keyboard_edit_prompt")

            Button(action: {}) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.86))
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(AppUIStrings.keyboardEditApplyTitle)
            .accessibilityIdentifier("button.keyboard_edit.apply")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.98))
        .overlay(alignment: .top) {
            DividerLine()
        }
        .overlay(alignment: .topLeading) {
            KeyboardAccessibilitySentinel(
                label: AppUIStrings.keyboardEditBarTitle,
                identifier: "bar.keyboard_edit"
            )
        }
    }
}

struct HomeRecentProjectsView: View {
    let entries: [RecentProjectEntry]
    let onOpenProject: (RecentProjectEntry) -> Void

    var body: some View {
        let visibleEntries = Array(entries.prefix(5).enumerated())

        VStack(alignment: .leading, spacing: 8) {
            Text(AppUIStrings.recentProjectsTitle)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.88))
                .lineLimit(1)

            VStack(spacing: 6) {
                ForEach(visibleEntries, id: \.element.id) { index, entry in
                    Button {
                        onOpenProject(entry)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.cyan.opacity(0.92))
                                .frame(width: 20, height: 20)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.displayName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.92))
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Text(entry.folderDisplayName)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.48))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer(minLength: 6)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.42))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 44)
                        .background(Color.white.opacity(0.045))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.cyan.opacity(index == 0 ? 0.55 : 0.22), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppUIStrings.openRecentProjectAccessibility(entry.displayName))
                    .accessibilityIdentifier("button.recent_project.\(index)")
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.86))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.16), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.recent_projects")
    }
}

struct CompactPhoneHomeView: View {
    let recentProjects: [RecentProjectEntry]
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onHelp: () -> Void
    let onOpenProject: (RecentProjectEntry) -> Void

    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.05, blue: 0.07),
                    Color(red: 0.02, green: 0.02, blue: 0.03)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(AppUIStrings.editorTitle)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.96))

                        Text(uiText(AppUIStrings.helpScreenSubtitle))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.64))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 12) {
                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openFilesMenuTitle),
                            systemImage: "folder.fill",
                            accent: Color(red: 0.06, green: 0.62, blue: 0.95),
                            action: onOpenFiles
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openVideoMenuTitle),
                            systemImage: "photo.on.rectangle.angled",
                            accent: Color(red: 0.08, green: 0.76, blue: 0.47),
                            action: onOpenVideo
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.helpMenuTitle),
                            systemImage: "questionmark.circle.fill",
                            accent: Color(red: 0.95, green: 0.58, blue: 0.18),
                            action: onHelp
                        )
                    }

                    if !recentProjects.isEmpty {
                        HomeRecentProjectsView(
                            entries: recentProjects,
                            onOpenProject: onOpenProject
                        )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 24)
            }
        }
        .accessibilityIdentifier("view.compact_phone_home")
    }

    private func compactHomeActionButton(
        title: String,
        systemImage: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 30, height: 30)

                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))

                Spacer(minLength: 10)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.36))
            }
            .padding(.horizontal, 16)
            .frame(height: 60)
            .background(Color.white.opacity(0.05))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(accent.opacity(0.5), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct HomeBannerAdPlaceholderView: View {
    let presentation: HomeBannerAdPresentation

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "rectangle.inset.filled")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.cyan.opacity(0.95))
                .frame(width: 24, height: 24)

            Text(AppUIStrings.homeBannerAdTitle)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.92))
                .lineLimit(1)

            Rectangle()
                .fill(Color.white.opacity(0.16))
                .frame(width: 1, height: 24)

            Text(AppUIStrings.homeBannerAdDetail)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.66))
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 8)

            Text(AppUIStrings.homeBannerAdUnitTitle)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .lineLimit(1)

            Text(presentation.adUnitID)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
        .background(Color(red: 0.025, green: 0.034, blue: 0.038).opacity(0.98))
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.cyan.opacity(0.64), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.28), radius: 8, x: 0, y: 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppUIStrings.homeBannerAdTitle)
        .accessibilityValue(presentation.accessibilityValue)
        .accessibilityIdentifier("panel.ad.banner")
    }
}

struct ExportAdGatePlaceholderView: View {
    let presentation: ExportAdGatePresentation
    let onSave: () -> Void
    let onSaveAs: () -> Void
    let onCancel: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(Color.cyan.opacity(0.95))
                        .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(uiText(AppUIStrings.exportAdGateTitle))
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color.white)
                        Text(uiText(AppUIStrings.exportAdGateDetail))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.68))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)
                }

                VStack(alignment: .leading, spacing: 8) {
                    gateInfoRow(
                        uiText(AppUIStrings.exportAdGateChangedSubtitleCountTitle),
                        value: "\(presentation.changedSubtitleCount)"
                    )
                    gateInfoRow(
                        uiText(AppUIStrings.exportAdGateTextChangeCountTitle),
                        value: "\(presentation.textChangeCount)"
                    )
                    gateInfoRow(
                        uiText(AppUIStrings.exportAdGateTimingChangeCountTitle),
                        value: "\(presentation.timingChangeCount)"
                    )
                    gateInfoRow(uiText(AppUIStrings.exportAdGateCurrentFileTitle), value: presentation.currentFilename)
                    gateInfoRow(uiText(AppUIStrings.exportAdGateSaveAsFileTitle), value: presentation.saveAsFilename)
                }
                .padding(12)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

                HStack(spacing: 10) {
                    Spacer(minLength: 0)

                    Button(uiText(AppUIStrings.exportAdGateSaveAsTitle), action: onSaveAs)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .overlay(Rectangle().stroke(Color.cyan.opacity(0.54), lineWidth: 1))
                        .accessibilityIdentifier("button.ad.export_gate.save_as")

                    Button(uiText(AppUIStrings.exportAdGateSaveTitle), action: onSave)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(height: 40)
                        .padding(.horizontal, 24)
                        .background(Color.cyan.opacity(0.95))
                        .accessibilityIdentifier("button.ad.export_gate.save")
                }
            }
            .padding(18)
            .frame(maxWidth: 430)
            .background(Color(red: 0.035, green: 0.038, blue: 0.042))
            .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
            .padding(.horizontal, 22)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.exportAdGateTitle))
        .accessibilityValue(presentation.accessibilityValue)
        .accessibilityIdentifier("panel.ad.export_gate")
    }

    private func gateInfoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 104, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct TimedExportAdGateView: View {
    let presentation: ExportAdGatePresentation
    let onContinue: () -> Void
    let onCancel: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(Color.cyan.opacity(0.95))
                        .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(uiText(AppUIStrings.subtitleVideoExportAdGateTitle))
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color.white)
                        Text(uiText(AppUIStrings.subtitleVideoExportAdGateDetail))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.68))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)
                }

                VStack(alignment: .leading, spacing: 8) {
                    gateInfoRow(uiText(AppUIStrings.subtitleVideoExportAdGateFormatTitle), value: presentation.format.rawValue)
                    gateInfoRow(
                        uiText(AppUIStrings.subtitleVideoExportAdGateDurationTitle),
                        value: "\(presentation.requiredWatchSeconds ?? 0)s"
                    )
                    gateInfoRow(uiText(AppUIStrings.subtitleVideoExportAdGateOutputTitle), value: presentation.saveAsFilename)
                }
                .padding(12)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

                HStack(spacing: 10) {
                    Spacer(minLength: 0)

                    Button(uiText(AppUIStrings.subtitleVideoExportAdGateCancelTitle), action: onCancel)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .overlay(Rectangle().stroke(Color.cyan.opacity(0.54), lineWidth: 1))
                        .accessibilityIdentifier("button.ad.subtitle_video.cancel")

                    Button(uiText(AppUIStrings.subtitleVideoExportAdGateContinueTitle), action: onContinue)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(height: 40)
                        .padding(.horizontal, 24)
                        .background(Color.cyan.opacity(0.95))
                        .accessibilityIdentifier("button.ad.subtitle_video.continue")
                }
            }
            .padding(18)
            .frame(maxWidth: 430)
            .background(Color(red: 0.035, green: 0.038, blue: 0.042))
            .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
            .padding(.horizontal, 22)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleVideoExportAdGateTitle))
        .accessibilityValue(presentation.accessibilityValue)
        .accessibilityIdentifier("panel.ad.subtitle_video_export_gate")
    }

    private func gateInfoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 104, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(2)
                .minimumScaleFactor(0.78)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct SubtitleImportRepairPopupView: View {
    let prompt: SubtitleImportRepairPromptState
    let onConfirm: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleImportRepairTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(importRepairDetailText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer(minLength: 0)
                Button(uiText(AppUIStrings.subtitleImportRepairOKTitle), action: onConfirm)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(height: 40)
                    .padding(.horizontal, 24)
                    .background(Color.cyan.opacity(0.95))
                    .accessibilityIdentifier("button.subtitle_import_repair.ok")
            }
        }
        .padding(18)
        .frame(maxWidth: 430)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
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

struct SubtitleSpeakerSavePopupView: View {
    let prompt: SubtitleSpeakerSavePromptState
    let onSavePlain: () -> Void
    let onSaveSpeakerColors: () -> Void
    let onCancel: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.3.sequence.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptDetail))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Text(uiText(AppUIStrings.exportAdGateCurrentFileTitle))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.78))
                    .frame(width: 90, alignment: .leading)

                Text(prompt.targetFilename)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            HStack(spacing: 10) {
                Button(uiText(AppUIStrings.subtitleSpeakerSavePromptCancelTitle), action: onCancel)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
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
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.54))
        }
        .padding(18)
        .frame(maxWidth: 450)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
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
        let foregroundColor: Color = isSelected ? .black : Color.white.opacity(0.88)
        let backgroundColor: Color = isSelected ? Color.cyan.opacity(0.95) : Color.white.opacity(0.045)
        let borderWidth: CGFloat = isSelected ? 0 : 1

        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(foregroundColor)
            .frame(height: 40)
            .padding(.horizontal, 16)
            .background(backgroundColor)
            .overlay(Rectangle().stroke(Color.white.opacity(0.18), lineWidth: borderWidth))
            .accessibilityIdentifier(accessibilityIdentifier)
    }
}

struct SubtitleAutosaveRecoveryPopupView: View {
    let prompt: SubtitleAutosaveRecoveryPromptState
    let onRestore: () -> Void
    let onLater: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleAutosaveRecoveryTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(autosaveDetailText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.68))
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoverySourceTitle),
                    value: prompt.sourceDisplayName
                )
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoverySavedTitle),
                    value: prompt.savedAtDisplayText
                )
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoverySubtitleCountTitle),
                    value: "\(prompt.subtitleCount)"
                )
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoveryChangedCountTitle),
                    value: "\(prompt.changedSegmentCount)"
                )
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            HStack(spacing: 10) {
                Spacer(minLength: 0)

                Button(uiText(AppUIStrings.subtitleAutosaveRecoveryLaterTitle), action: onLater)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .accessibilityIdentifier("button.subtitle_autosave_recovery.later")

                Button(uiText(AppUIStrings.subtitleAutosaveRecoveryRestoreTitle), action: onRestore)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(height: 40)
                    .padding(.horizontal, 24)
                    .background(Color.cyan.opacity(0.95))
                    .accessibilityIdentifier("button.subtitle_autosave_recovery.restore")
            }
        }
        .padding(18)
        .frame(maxWidth: 430)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleAutosaveRecoveryTitle))
        .accessibilityValue(prompt.accessibilityValue)
        .accessibilityIdentifier("popup.subtitle_autosave_recovery")
    }

    private var autosaveDetailText: String {
        appUILocalization.text(
            AppUIStrings.subtitleAutosaveRecoveryDetailTemplate,
            replacements: [
                "{sourceDisplayName}": prompt.sourceDisplayName,
                "{savedAt}": prompt.savedAtDisplayText
            ]
        )
    }

    private func autosaveInfoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 74, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VoiceInputBoundaryPanelView: View {
    let draft: VoiceInputBoundaryDraftState
    let menuState: VoiceInputMenuState
    let onOpenVideo: () -> Void
    let onMarkStart: () -> Void
    let onStartLiveVAD: () -> Void
    let onStartScriptAuthoring: () -> Void
    let onCreateSegment: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    private var helperText: String {
        menuState.helperText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.badge.mic")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(uiText(AppUIStrings.voiceSegmentPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(uiText(helperText))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.70))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(menuState.routes) { route in
                    voiceRouteRow(route)
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            if menuState.isVideoReady {
                VStack(alignment: .leading, spacing: 7) {
                    voiceInfoRow(
                        title: uiText(AppUIStrings.voiceSegmentCurrentTitle),
                        value: draft.currentPositionText,
                        identifier: "label.voice_input.current"
                    )
                    if let startPositionText = draft.startPositionText {
                        voiceInfoRow(
                            title: uiText(AppUIStrings.voiceSegmentStartTitle),
                            value: startPositionText,
                            identifier: "label.voice_input.start"
                        )
                        voiceInfoRow(
                            title: uiText(AppUIStrings.voiceSegmentDurationTitle),
                            value: draft.durationText,
                            identifier: "label.voice_input.duration"
                        )
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            }

            HStack(spacing: 10) {
                if menuState.shouldShowOpenVideoAction {
                    Button(uiText(AppUIStrings.voiceInputOpenVideoTitle), action: onOpenVideo)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .background(Color.cyan.opacity(0.95))
                        .accessibilityIdentifier("button.voice_input.open_video")
                } else if draft.hasMarkedStart {
                    HStack(spacing: 10) {
                        Button(uiText(AppUIStrings.voiceSegmentCreateTitle), action: onCreateSegment)
                            .buttonStyle(.plain)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(height: 40)
                            .padding(.horizontal, 20)
                            .background(Color.cyan.opacity(0.95))
                            .opacity(menuState.canCreateSegment ? 1 : 0.42)
                            .disabled(!menuState.canCreateSegment)
                            .accessibilityIdentifier("button.voice_input.create_segment")

                        scriptAuthoringButton
                    }
                } else {
                    HStack(spacing: 10) {
                        Button(uiText(AppUIStrings.voiceInputLiveVADQuickStartTitle), action: onStartLiveVAD)
                            .buttonStyle(.plain)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.84))
                            .frame(height: 38)
                            .padding(.horizontal, 16)
                            .overlay(Rectangle().stroke(Color.cyan.opacity(0.32), lineWidth: 1))
                            .opacity(menuState.canStartLiveVAD ? 1 : 0.42)
                            .disabled(!menuState.canStartLiveVAD)
                            .accessibilityIdentifier("button.voice_input.live_vad")

                        Button(uiText(AppUIStrings.voiceSegmentMarkStartTitle), action: onMarkStart)
                            .buttonStyle(.plain)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.black)
                            .frame(height: 40)
                            .padding(.horizontal, 20)
                            .background(Color.cyan.opacity(0.95))
                            .opacity(menuState.canMarkStart ? 1 : 0.42)
                            .disabled(!menuState.canMarkStart)
                            .accessibilityIdentifier("button.voice_input.mark_start")

                        scriptAuthoringButton
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 24, x: 0, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceSegmentPanelTitle))
        .accessibilityValue(menuState.accessibilityValue)
        .accessibilityIdentifier("panel.voice_input_boundary")
    }

    private var scriptAuthoringButton: some View {
        Button(uiText(AppUIStrings.voiceScriptAuthoringTitle), action: onStartScriptAuthoring)
            .buttonStyle(.plain)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.9))
            .frame(height: 38)
            .padding(.horizontal, 16)
            .overlay(Rectangle().stroke(Color(red: 1.0, green: 0.2, blue: 0.42).opacity(0.42), lineWidth: 1))
            .accessibilityIdentifier("button.voice_input.script_authoring")
    }

    @ViewBuilder
    private func voiceRouteRow(_ route: VoiceInputMenuState.Route) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(route.title))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.white)
                Text(uiText(route.detail))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.70))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            Text(availabilityTitle(route.availability))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(availabilityForeground(route.availability))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .overlay(
                    Rectangle()
                        .stroke(availabilityForeground(route.availability).opacity(0.36), lineWidth: 1)
                )
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("row.voice_input.\(route.kind.rawValue)")
    }

    private func voiceInfoRow(title: String, value: String, identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 76, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func availabilityTitle(_ availability: VoiceInputMenuState.RouteAvailability) -> String {
        switch availability {
        case .ready:
            return uiText(AppUIStrings.voiceRouteAvailabilityReadyTitle)
        case .next:
            return uiText(AppUIStrings.voiceRouteAvailabilityNextTitle)
        case .blocked:
            return uiText(AppUIStrings.voiceRouteAvailabilityBlockedTitle)
        }
    }

    private func availabilityForeground(_ availability: VoiceInputMenuState.RouteAvailability) -> Color {
        switch availability {
        case .ready:
            return Color.cyan.opacity(0.92)
        case .next:
            return Color.white.opacity(0.78)
        case .blocked:
            return Color.white.opacity(0.56)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VoiceInputLiveVADPanelView: View {
    let session: VoiceInputLiveVADSessionState
    let onStartCapture: () -> Void
    let onStopCapture: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    private var helperText: String {
        if let failure = session.failure {
            return AppUIStrings.voiceInputLiveVADFailureDetail(failure)
        }

        switch session.phase {
        case .ready:
            return AppUIStrings.voiceInputLiveVADReadyDetail
        case .requestingPermissions:
            return AppUIStrings.voiceInputLiveVADRequestingPermissionsDetail
        case .listening:
            return AppUIStrings.voiceInputLiveVADListeningDetail
        case .transcribing:
            return AppUIStrings.voiceInputLiveVADTranscribingDetail
        case .failed:
            return AppUIStrings.voiceInputLiveVADUnavailableMessage
        }
    }

    private var primaryButtonTitle: String {
        switch session.phase {
        case .ready:
            return uiText(AppUIStrings.voiceInputLiveVADStartTitle)
        case .requestingPermissions:
            return uiText(AppUIStrings.voiceInputLiveVADStartTitle)
        case .listening:
            return uiText(AppUIStrings.voiceInputLiveVADStopTitle)
        case .transcribing:
            return uiText(AppUIStrings.voiceInputLiveVADStopTitle)
        case .failed:
            return uiText(AppUIStrings.voiceInputLiveVADStartTitle)
        }
    }

    private var primaryAction: () -> Void {
        switch session.phase {
        case .ready, .failed:
            return onStartCapture
        case .listening:
            return onStopCapture
        case .requestingPermissions, .transcribing:
            return {}
        }
    }

    private var primaryEnabled: Bool {
        switch session.phase {
        case .ready, .listening, .failed:
            return true
        case .requestingPermissions, .transcribing:
            return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "mic.badge.waveform")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(uiText(AppUIStrings.voiceInputLiveVADPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(uiText(helperText))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.70))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputLiveVADDurationTitle),
                    value: session.durationText,
                    identifier: "label.voice_input.live_vad_duration"
                )
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputLiveVADDetectedTitle),
                    value: "\(session.detectedSegmentCount)",
                    identifier: "label.voice_input.live_vad_segment_count"
                )
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputLiveVADDetectorTitle),
                    value: uiText(session.detectorLabel),
                    identifier: "label.voice_input.live_vad_detector"
                )
                if let sourceLabel = session.sourceLabel, !sourceLabel.isEmpty {
                    voiceInfoRow(
                        title: uiText(AppUIStrings.voiceInputLiveVADSourceTitle),
                        value: sourceLabel,
                        identifier: "label.voice_input.live_vad_source"
                    )
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            HStack(spacing: 10) {
                Spacer(minLength: 0)
                Button(primaryButtonTitle, action: primaryAction)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .background(Color.cyan.opacity(0.95))
                    .opacity(primaryEnabled ? 1 : 0.42)
                    .disabled(!primaryEnabled)
                    .accessibilityIdentifier(
                        session.phase == .listening
                            ? "button.voice_input.stop_live_vad"
                            : "button.voice_input.start_live_vad"
                    )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 24, x: 0, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceInputLiveVADPanelTitle))
        .accessibilityValue(session.phase.rawValue)
        .accessibilityIdentifier("panel.voice_input_live_vad")
    }

    private func voiceInfoRow(title: String, value: String, identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 76, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VoiceInputSpeechPanelView: View {
    enum LayoutStyle {
        case full
        case touchWidgetCompact
    }

    let session: VoiceSegmentSpeechInputSessionState
    let onStartListening: () -> Void
    let onConfirm: () -> Void
    var layoutStyle: LayoutStyle = .full
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var helperText: String {
        if let failure = session.failure {
            return AppUIStrings.voiceInputSpeechFailureDetail(failure)
        }

        switch session.phase {
        case .ready:
            return AppUIStrings.voiceInputSpeechReadyDetail
        case .requestingPermissions:
            return AppUIStrings.voiceInputSpeechRequestingPermissionsDetail
        case .listening:
            return AppUIStrings.voiceInputSpeechListeningDetail
        case .finalizing:
            return AppUIStrings.voiceInputSpeechFinalizingDetail
        case .review:
            return AppUIStrings.voiceInputSpeechReviewDetail
        case .failed:
            return AppUIStrings.voiceInputSpeechUnavailableMessage
        }
    }

    private var transcriptText: String {
        if !session.transcript.isEmpty {
            return session.transcript
        }
        if session.phase == .failed {
            return uiText(session.placeholderText)
        }
        return uiText(AppUIStrings.voiceInputSpeechTranscriptPlaceholder)
    }

    private var currentSubtitleText: String {
        let trimmed = session.currentSubtitleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? " " : session.currentSubtitleText
    }

    private var transcriptForegroundColor: Color {
        session.transcript.isEmpty
            ? Color.white.opacity(0.62)
            : editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
    }

    private var shouldShowConfirmButton: Bool {
        session.phase == .review
    }

    private var confirmEnabled: Bool {
        session.phase == .review
            && !session.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var showsRecordingWaveform: Bool {
        switch session.phase {
        case .requestingPermissions, .listening, .finalizing:
            return true
        case .ready, .review, .failed:
            return false
        }
    }

    var body: some View {
        Group {
            switch layoutStyle {
            case .full:
                fullPanelBody
            case .touchWidgetCompact:
                compactTouchWidgetBody
            }
        }
    }

    private var fullPanelBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.and.mic")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(uiText(helperText))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.70))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputSpeechSegmentTitle),
                    value: session.segmentRangeText,
                    identifier: "label.voice_input.segment"
                )
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputSpeechDurationTitle),
                    value: session.durationText,
                    identifier: "label.voice_input.speech_duration"
                )
                /*
                 Legacy voice source badge disabled for direct voice-input mode.
                 We do not show "Apple Speech ..." inside the editor voice surface right now.
                 if let sourceLabel = session.sourceLabel, !sourceLabel.isEmpty {
                     voiceInfoRow(
                         title: AppUIStrings.voiceInputSpeechSourceTitle,
                         value: sourceLabel,
                         identifier: "label.voice_input.source"
                     )
                 }
                 */
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            VStack(alignment: .leading, spacing: 6) {
                Text(uiText(AppUIStrings.voiceInputSpeechTranscriptTitle))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.78))

                Text(transcriptText)
                    .font(.system(
                        size: EditorTextScaleMetrics.voiceInputTranscriptFontSize(for: editorInterfaceSettings),
                        weight: .medium
                    ))
                    .foregroundStyle(transcriptForegroundColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 58, alignment: .topLeading)
                    .accessibilityIdentifier("label.voice_input.transcript")

                Rectangle()
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 1)
                    .padding(.vertical, 2)

                Text(uiText(AppUIStrings.voiceInputSpeechCurrentSubtitleTitle))
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.56))

                Text(currentSubtitleText)
                    .font(.system(
                        size: max(11, EditorTextScaleMetrics.voiceInputTranscriptFontSize(for: editorInterfaceSettings) - 1),
                        weight: .medium
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(3)
                    .accessibilityIdentifier("label.voice_input.current_subtitle")
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            if showsRecordingWaveform {
                VoiceInputRecordingWaveformView(
                    levels: session.microphoneWaveformLevels,
                    recordingStartedUptime: session.recordingStartedUptime,
                    compact: false
                )
                .frame(height: 48)
            }

            HStack(spacing: 10) {
                Spacer(minLength: 0)
                if shouldShowConfirmButton {
                    Button(uiText(AppUIStrings.voiceInputSpeechOKTitle), action: onConfirm)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .background(Color.cyan.opacity(0.95))
                        .opacity(confirmEnabled ? 1 : 0.42)
                        .disabled(!confirmEnabled)
                        .accessibilityIdentifier("button.voice_input.confirm_speech")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 24, x: 0, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
        .accessibilityValue(session.phase.rawValue)
        .accessibilityIdentifier("panel.voice_input_speech")
    }

    private var compactTouchWidgetBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "waveform.and.mic")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)

                    Text(uiText(helperText))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 4) {
                compactVoiceInfoPill(
                    title: uiText(AppUIStrings.voiceInputSpeechSegmentTitle),
                    value: session.segmentRangeText
                )
                compactVoiceInfoPill(
                    title: uiText(AppUIStrings.voiceInputSpeechDurationTitle),
                    value: session.durationText
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.voiceInputSpeechTranscriptTitle))
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.78))
                Text(transcriptText)
                    .font(.system(
                        size: EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: editorInterfaceSettings),
                        weight: .medium
                    ))
                    .foregroundStyle(transcriptForegroundColor)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityIdentifier("label.voice_input.transcript")

                Text(uiText(AppUIStrings.voiceInputSpeechCurrentSubtitleTitle))
                    .font(.system(size: 7, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.54))
                    .lineLimit(1)

                Text(currentSubtitleText)
                    .font(.system(
                        size: max(9, EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: editorInterfaceSettings) - 1),
                        weight: .medium
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.82))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("label.voice_input.current_subtitle")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Spacer(minLength: 0)

            if showsRecordingWaveform {
                VoiceInputRecordingWaveformView(
                    levels: session.microphoneWaveformLevels,
                    recordingStartedUptime: session.recordingStartedUptime,
                    compact: true
                )
                .frame(height: 32)
            }

            if shouldShowConfirmButton {
                HStack(spacing: 6) {
                    Button(uiText(AppUIStrings.voiceInputSpeechOKTitle), action: onConfirm)
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background(Color.cyan.opacity(0.95))
                        .opacity(confirmEnabled ? 1 : 0.42)
                        .disabled(!confirmEnabled)
                        .accessibilityIdentifier("button.voice_input.confirm_speech")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
        .accessibilityValue(session.phase.rawValue)
        .accessibilityIdentifier("panel.voice_input_speech")
    }

    private func voiceInfoRow(title: String, value: String, identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 76, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func compactVoiceInfoPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 7, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.74))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.045))
        .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

private struct VoiceInputRecordingWaveformView: View {
    let levels: [Float]
    let recordingStartedUptime: TimeInterval?
    let compact: Bool

    private var displayedLevels: [Float] {
        let source = levels.isEmpty ? VoiceInputMicrophoneWaveformPolicy.placeholderLevels : levels
        return Array(source.suffix(compact ? 24 : VoiceInputMicrophoneWaveformPolicy.sampleLimit))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            GeometryReader { proxy in
                let levels = displayedLevels
                let barCount = max(1, levels.count)
                let spacing: CGFloat = compact ? 2 : 3
                let topInset: CGFloat = compact ? 12 : 16
                let availableHeight = max(1, proxy.size.height - topInset - 4)
                let barWidth = max(
                    compact ? 2 : 3,
                    (proxy.size.width - CGFloat(max(0, barCount - 1)) * spacing) / CGFloat(barCount)
                )

                ZStack(alignment: .topLeading) {
                    Color.white.opacity(0.045)

                    HStack(alignment: .center, spacing: spacing) {
                        ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                            let amplitude = max(0.05, CGFloat(VoiceInputMicrophoneWaveformPolicy.clampedLevel(level)))
                            Rectangle()
                                .fill(Color.cyan.opacity(0.84))
                                .frame(width: barWidth, height: max(2, availableHeight * amplitude))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: availableHeight, alignment: .center)
                    .padding(.top, topInset)

                    Text(VoiceInputMicrophoneWaveformPolicy.elapsedText(
                        startedUptime: recordingStartedUptime,
                        currentUptime: ProcessInfo.processInfo.systemUptime
                    ))
                    .font(.system(size: compact ? 9 : 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 1.0, green: 0.04, blue: 0.18))
                    .padding(.leading, compact ? 4 : 6)
                    .padding(.top, compact ? 2 : 4)
                    .accessibilityIdentifier("label.voice_input.recording_timer")
                }
            }
        }
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.24), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Microphone waveform")
        .accessibilityIdentifier("view.voice_input.microphone_waveform")
    }
}

private struct KeyboardAccessibilitySentinel: View {
    let label: String
    let identifier: String

    var body: some View {
        Text(label)
            .font(.system(size: 1, weight: .regular))
            .foregroundStyle(Color.white.opacity(0.01))
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
    }
}

struct BorderPanel<Content: View>: View {
    let title: String
    var showsTitle = true
    var drawsBorder = true
    @ViewBuilder var content: Content
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette
        VStack(spacing: 0) {
            if showsTitle {
                HStack {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(chromeStyle.primaryText)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(chromeStyle.panelBackground)

                DividerLine()
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(chromeStyle.panelBackground)
        }
        .overlay(
            Group {
                if drawsBorder {
                    Rectangle().stroke(chromeStyle.border, lineWidth: 1)
                }
            }
        )
    }
}

struct OutlineButton: View {
    let title: String
    var isEnabled = true
    var isCompact = false
    var accessibilityID: String = ""
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette
        Button(action: action) {
            Text(title)
                .font(.system(size: isCompact ? 12 : 14, weight: .semibold))
                .foregroundStyle(isEnabled ? chromeStyle.primaryText : chromeStyle.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, isCompact ? 9 : 14)
                .padding(.vertical, isCompact ? 8 : 10)
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(chromeStyle.border.opacity(isEnabled ? 1 : 0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }
}

struct DividerLine: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Rectangle()
            .fill(editorInterfaceSettings.palette.divider)
            .frame(height: 1)
    }
}
