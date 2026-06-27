import SwiftUI

struct BottomMenuBarView: View {
    let statusMessage: String
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    let whisperRecognitionMenuState: WhisperRecognitionMenuState
    let onSelectWhisperRecognitionModel: (WhisperRecognitionModelID) -> Void
    let onDownloadWhisperRecognitionModel: () -> Void
    let onCancelWhisperRecognitionModelDownload: () -> Void
    let onDeleteWhisperRecognitionModel: () -> Void
    let onStartWhisperRecognition: () -> Void
    let onStopWhisperRecognition: () -> Void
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
    let locksPlaybackTransportToKeyboardEdge: Bool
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
                    onOpenProjectFile: onOpenProjectFile,
                    whisperRecognitionMenuState: whisperRecognitionMenuState,
                    onSelectWhisperRecognitionModel: onSelectWhisperRecognitionModel,
                    onDownloadWhisperRecognitionModel: onDownloadWhisperRecognitionModel,
                    onCancelWhisperRecognitionModelDownload: onCancelWhisperRecognitionModelDownload,
                    onDeleteWhisperRecognitionModel: onDeleteWhisperRecognitionModel,
                    onStartWhisperRecognition: onStartWhisperRecognition,
                    onStopWhisperRecognition: onStopWhisperRecognition,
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
                    locksPlaybackTransportToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
                    selectedMenuID: selectedMenuID,
                    onHelp: onHelp,
                    onExit: onExit
                )
            } else {
                PhoneBottomMenuBarView(
                    statusMessage: statusMessage,
                    onOpenFiles: onOpenFiles,
                    onOpenVideo: onOpenVideo,
                    onOpenProjectFile: onOpenProjectFile,
                    whisperRecognitionMenuState: whisperRecognitionMenuState,
                    onSelectWhisperRecognitionModel: onSelectWhisperRecognitionModel,
                    onDownloadWhisperRecognitionModel: onDownloadWhisperRecognitionModel,
                    onCancelWhisperRecognitionModelDownload: onCancelWhisperRecognitionModelDownload,
                    onDeleteWhisperRecognitionModel: onDeleteWhisperRecognitionModel,
                    onStartWhisperRecognition: onStartWhisperRecognition,
                    onStopWhisperRecognition: onStopWhisperRecognition,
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
                    locksPlaybackTransportToKeyboardEdge: locksPlaybackTransportToKeyboardEdge,
                    selectedMenuID: selectedMenuID,
                    onHelp: onHelp,
                    onExit: onExit
                )
            }
        }
    }
}

struct STTRecognitionMenuContent: View {
    let state: WhisperRecognitionMenuState
    let onSelectModel: (WhisperRecognitionModelID) -> Void
    let onDownloadModel: () -> Void
    let onCancelDownload: () -> Void
    let onDeleteModel: () -> Void
    let onStartRecognition: () -> Void
    let onStopRecognition: () -> Void

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var canStartRecognition: Bool {
        !state.phase.isBusy || state.phase == .failed || state.phase == .cancelled
    }

    private var isModelOperationBusy: Bool {
        switch state.phase {
        case .downloading, .deleting:
            return true
        case .recognizing, .idle, .installed, .cancelled, .failed:
            return false
        }
    }

    private var isDownloadingSelectedModel: Bool {
        state.phase == .downloading
    }

    var body: some View {
        Section("Whisper Model") {
            ForEach(WhisperRecognitionModelCatalog.descriptors, id: \.id) { descriptor in
                Button {
                    onSelectModel(descriptor.id)
                } label: {
                    Label(
                        modelTitle(for: descriptor),
                        systemImage: descriptor.id == state.selectedModelID ? "checkmark.circle.fill" : "circle"
                    )
                }
            }
        }

        Section("Model Files") {
            if isDownloadingSelectedModel {
                ProgressView(value: state.progressFraction)
                Text("Download \(Int((state.progressFraction * 100).rounded()))%")
            }

            Button {
                onDownloadModel()
            } label: {
                Label("Download Model", systemImage: "arrow.down.circle")
            }
            .disabled(isModelOperationBusy || state.isRecognitionRunning || state.isSelectedModelInstalled)

            Button(role: .cancel) {
                onCancelDownload()
            } label: {
                Label("Cancel Download", systemImage: "xmark.circle")
            }
            .disabled(!isDownloadingSelectedModel)

            Button(role: .destructive) {
                onDeleteModel()
            } label: {
                Label("Delete Model", systemImage: "trash")
            }
            .disabled(isModelOperationBusy || state.isRecognitionRunning)
        }

        Section("Recognition") {
            Button {
                onStartRecognition()
            } label: {
                Label("Start Recognition", systemImage: "waveform.badge.mic")
            }
            .disabled(!canStartRecognition)

            Button {
                onStopRecognition()
            } label: {
                Label("Stop Recognition", systemImage: "stop.circle")
            }
            .disabled(!state.isRecognitionRunning)
        }

        Section {
            Text(selectedModelStatusText)
            Text(state.detailText)
            Text(state.compactEnsembleStatusText)
            if state.isRecognitionRunning {
                Text("\(Int((state.progressFraction * 100).rounded()))%")
            }
        }
    }

    private func modelTitle(for descriptor: WhisperRecognitionModelDescriptor) -> String {
        if state.installedModelIDs.contains(descriptor.id) {
            return "\(descriptor.displayName) · downloaded"
        }
        if descriptor.id == state.selectedModelID, state.phase == .downloading {
            return "\(descriptor.displayName) · downloading"
        }
        return descriptor.displayName
    }

    private var selectedModelStatusText: String {
        let name = selectedDescriptor?.displayName ?? state.selectedModelID.rawValue
        if state.isSelectedModelInstalled {
            return "\(name) · downloaded"
        }
        if isDownloadingSelectedModel {
            return "\(name) · downloading"
        }
        return "\(name) · not downloaded"
    }
}

struct STTRecognitionMenuButton: View {
    let state: WhisperRecognitionMenuState
    let selectedMenuID: BottomMenuItemID?
    var compact = false
    let onSelectModel: (WhisperRecognitionModelID) -> Void
    let onDownloadModel: () -> Void
    let onCancelDownload: () -> Void
    let onDeleteModel: () -> Void
    let onStartRecognition: () -> Void
    let onStopRecognition: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var isDownloadingSelectedModel: Bool {
        state.phase == .downloading
    }

    var body: some View {
        Menu {
            STTRecognitionMenuContent(
                state: state,
                onSelectModel: onSelectModel,
                onDownloadModel: onDownloadModel,
                onCancelDownload: onCancelDownload,
                onDeleteModel: onDeleteModel,
                onStartRecognition: onStartRecognition,
                onStopRecognition: onStopRecognition
            )
        } label: {
            VStack(spacing: 3) {
                Text(sttMenuTitle)
                    .font(.system(size: compact ? 13 : 16, weight: .bold))
                if isDownloadingSelectedModel {
                    ProgressView(value: state.progressFraction)
                        .progressViewStyle(.linear)
                        .frame(width: compact ? 42 : 54)
                        .tint(Color.cyan)
                        .accessibilityIdentifier("progress.stt_model_download")
                } else if state.isRecognitionRunning {
                    ProgressView(value: state.progressFraction)
                        .progressViewStyle(.linear)
                        .frame(width: compact ? 42 : 54)
                        .tint(Color.cyan)
                        .accessibilityIdentifier("progress.stt_recognition")
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .frame(minWidth: compact ? 44 : 56, minHeight: compact ? 30 : 34)
            .contentShape(Rectangle())
            .foregroundStyle(menuForegroundColor)
            .overlay(alignment: .topTrailing) {
                if state.isRecognitionRunning {
                    Circle()
                        .fill(Color.cyan)
                        .frame(width: 6, height: 6)
                        .offset(x: 2, y: -1)
                }
            }
            .offset(y: BottomMenuItemPresentation.loweredTextOffsetY)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Subtitle Recognition STT")
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("button.stt_recognition")
    }

    private var sttMenuTitle: String {
        appUILocalization.text(key: "menu.stt", source: AppUIStrings.sttMenuTitle)
    }

    private var menuForegroundColor: Color {
        if state.isRecognitionRunning {
            return Color.cyan
        }
        return BottomMenuItemPresentation.foregroundColor(
            isEnabled: true,
            isSelected: selectedMenuID == .stt,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
        .opacity(BottomMenuItemPresentation.enabledTextOpacity)
    }

    private var accessibilityValue: String {
        [
            selectedDescriptor?.displayName ?? state.selectedModelID.rawValue,
            state.phase.rawValue,
            state.compactEnsembleStatusText,
            state.detailText
        ].joined(separator: " | ")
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
                accentColor: Color.playheadAccent(
                    for: .moving,
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                ),
                showsAccent: true,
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
                accentColor: Color.playheadAccent(
                    for: .moving,
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                ),
                showsAccent: true,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.62,
                action: onJumpForward
            )
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black)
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
            .contentShape(Rectangle())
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
