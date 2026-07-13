import SwiftUI
import UIKit

struct BottomMenuBarView: View {
    let statusMessage: String
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    let whisperRecognitionMenuState: WhisperRecognitionMenuState
    let showsSTT2CandidateControls: Bool
    let onSTTRecognitionMenu: () -> Void
    let onVADMenu: () -> Void
    /// Video analysis (VAD or cut analysis) currently running — tints the menu
    /// button blue like Auto Caption does while recognizing (owner request).
    var isVideoAnalysisRunning = false
    /// Determinate 0…1 progress for clip (video) analysis; `nil` = idle. Drives
    /// the thin bar under the Video Analysis menu button, mirroring the Auto
    /// Caption recognition bar (owner request).
    var clipAnalysisProgress: Double? = nil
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
    var isClipEditTargetActive = false
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onTabTiming: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    var onSlice: () -> Void = {}
    var isSliceEnabled: Bool = false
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
    // Widened for the 7th transport button (scissors); were 406 / 430 (6 buttons).
    private let compactTransportReserveWidth: CGFloat = 474 * 0.7
    private let expandedTransportReserveWidth: CGFloat = 502 * 0.7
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
                    showsSTT2CandidateControls: showsSTT2CandidateControls,
                    onSTTRecognitionMenu: onSTTRecognitionMenu,
                    onVADMenu: onVADMenu,
                    isVideoAnalysisRunning: isVideoAnalysisRunning,
                    clipAnalysisProgress: clipAnalysisProgress,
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
                    isClipEditTargetActive: isClipEditTargetActive,
                    onJumpBackward: onJumpBackward,
                    onStepBackwardFrame: onStepBackwardFrame,
                    onTogglePlayback: onTogglePlayback,
                    onTabTiming: onTabTiming,
                    onStepForwardFrame: onStepForwardFrame,
                    onJumpForward: onJumpForward,
                    onSlice: onSlice,
                    isSliceEnabled: isSliceEnabled,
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
                    showsSTT2CandidateControls: showsSTT2CandidateControls,
                    onSTTRecognitionMenu: onSTTRecognitionMenu,
                    onVADMenu: onVADMenu,
                    isVideoAnalysisRunning: isVideoAnalysisRunning,
                    clipAnalysisProgress: clipAnalysisProgress,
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
                    isClipEditTargetActive: isClipEditTargetActive,
                    onJumpBackward: onJumpBackward,
                    onStepBackwardFrame: onStepBackwardFrame,
                    onTogglePlayback: onTogglePlayback,
                    onTabTiming: onTabTiming,
                    onStepForwardFrame: onStepForwardFrame,
                    onJumpForward: onJumpForward,
                    onSlice: onSlice,
                    isSliceEnabled: isSliceEnabled,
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

struct STTRecognitionMenuButton: View {
    let state: WhisperRecognitionMenuState
    var showsSTT2CandidateControls = false
    let selectedMenuID: BottomMenuItemID?
    var compact = false
    var showsInlineProgress = true
    let onPresentMenu: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var isDownloadingSelectedModel: Bool {
        state.phase == .downloading
    }

    private var isRecognizing: Bool {
        state.phase == .recognizing
    }

    private var visibleProgressFraction: Double? {
        guard showsInlineProgress else { return nil }
        if isDownloadingSelectedModel || isRecognizing {
            return state.progressFraction
        }
        return nil
    }

    private var progressTint: Color {
        isDownloadingSelectedModel ? Color.pink : Color.blue
    }

    var body: some View {
        Button(action: onPresentMenu) {
            BottomMenuTextLabel(
                title: sttMenuTitle,
                fontSize: compact ? 13 : 16,
                minWidth: compact ? 44 : 56,
                minHeight: compact ? 30 : 34,
                progressFraction: visibleProgressFraction,
                progressAccessibilityID: isDownloadingSelectedModel
                    ? "progress.stt_model_download"
                    : "progress.stt_recognition",
                progressTint: progressTint,
                reservesProgressSlot: showsInlineProgress,
                showsActivityDot: isRecognizing && !showsInlineProgress,
                activityDotColor: Color.blue
            )
        }
        .buttonStyle(BottomMenuTextButtonStyle(isEnabled: true, isSelected: selectedMenuID == .stt))
        // On iPad the progressive blue label fill must remain visible while
        // recognition advances. A solid blue override is reserved for compact
        // layouts that intentionally hide inline progress.
        .environment(
            \.bottomMenuOverrideColor,
            BottomMenuProgressPresentation.usesSolidSTTActivityTint(
                isRecognizing: isRecognizing,
                showsInlineProgress: showsInlineProgress
            ) ? Color.blue : nil
        )
        .accessibilityLabel("Auto Caption")
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("button.stt_recognition")
    }

    private var sttMenuTitle: String {
        appUILocalization.text(key: "menu.stt", source: AppUIStrings.sttMenuTitle)
    }

    private var accessibilityValue: String {
        var values = [
            selectedDescriptor?.displayName ?? state.selectedModelID.rawValue,
            state.phase.rawValue,
            state.detailText
        ]
        if showsSTT2CandidateControls {
            values.insert(state.compactEnsembleStatusText, at: 2)
        }
        return values.joined(separator: " | ")
    }
}

struct STTRecognitionPopupView: View {
    let state: WhisperRecognitionMenuState
    var showsSTT2CandidateControls = false
    let onSelectModel: (WhisperRecognitionModelID) -> Void
    let onDownloadModel: () -> Void
    let onUpdateModel: () -> Void
    let onCancelDownload: () -> Void
    let onDeleteModel: () -> Void
    var onDownloadSTT2TurboModel: () -> Void = {}
    var onDeleteSTT2TurboModel: () -> Void = {}
    let onToggleSTT2Candidate: (Bool) -> Void
    var onToggleSTT2FullComparison: (Bool) -> Void = { _ in }
    var canAlignCutsAndGaps = false
    var onAlignCutsAndGaps: () -> Void = {}
    let onStartRecognition: () -> Void
    let onStopRecognition: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.appUILocalization) private var appUILocalization

    private var selectedDescriptor: WhisperRecognitionModelDescriptor? {
        WhisperRecognitionModelCatalog.descriptor(for: state.selectedModelID)
    }

    private var canStartRecognition: Bool {
        WhisperRecognitionMenuPresentation.canStartRecognition(state)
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

    private var selectedModelCanDownload: Bool {
        WhisperRecognitionMenuPresentation.canDownloadModel(state.selectedModelID)
    }

    private var selectedModelCanDelete: Bool {
        selectedDescriptor != nil
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 12) {
                header
                sectionTitle("Whisper Model")
                modelRows
                sectionTitle("Model Files")
                modelFileControls
                if showsSTT2CandidateControls {
                    sectionTitle("STT2 Turbo")
                    stt2ModelControls
                }
                sectionTitle(appUILocalization.text(key: "menu.stt", source: AppUIStrings.sttMenuTitle))
                if showsSTT2CandidateControls {
                    stt2Controls
                }
                recognitionControls
                sectionTitle(AppUIStrings.sttSubtitleTimingSectionTitle)
                subtitleTimingControls
                statusPanel
            }
            .padding(horizontalSizeClass == .compact ? 14 : 18)
            .frame(width: popupWidth, alignment: .topLeading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 22, x: 0, y: 12)
            .padding(.horizontal, 18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.stt_recognition")
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(appUILocalization.text(key: "menu.stt", source: AppUIStrings.sttMenuTitle))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(selectedModelStatusText)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 8)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("button.stt_recognition.close")
        }
    }

    private var modelRows: some View {
        VStack(spacing: 6) {
            ForEach(WhisperRecognitionModelCatalog.primaryDescriptors, id: \.id) { descriptor in
                STTPopupRowButton(
                    title: descriptor.displayName,
                    subtitle: descriptor.gate.rawValue,
                    systemImage: descriptor.id == state.selectedModelID ? "checkmark.circle.fill" : "circle",
                    isSelected: descriptor.id == state.selectedModelID,
                    trailingText: modelRowTrailingText(for: descriptor),
                    action: {
                        onSelectModel(descriptor.id)
                    }
                )
            }
        }
    }

    private var modelFileControls: some View {
        VStack(spacing: 8) {
            if isDownloadingSelectedModel {
                let visibleProgress = min(max(state.progressFraction, 0.02), 1)
                VStack(alignment: .leading, spacing: 5) {
                    ProgressView(value: visibleProgress)
                        .progressViewStyle(.linear)
                        .tint(Color.pink)
                        .accessibilityIdentifier("progress.stt_popup_model_download")
                    Text("Download \(Int((visibleProgress * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.pink)
                }
            }
            HStack(spacing: 8) {
                STTPopupCommandButton(
                    title: "Download",
                    systemImage: "arrow.down.circle",
                    isEnabled: selectedModelCanDownload
                        && !isModelOperationBusy
                        && !state.isRecognitionRunning
                        && !state.isSelectedModelInstalled,
                    action: onDownloadModel
                )
                if state.isSelectedModelUpdateAvailable {
                    STTPopupCommandButton(
                        title: "Update",
                        systemImage: "arrow.triangle.2.circlepath",
                        isEnabled: selectedModelCanDownload
                            && !isModelOperationBusy
                            && !state.isRecognitionRunning,
                        action: onUpdateModel
                    )
                }
                STTPopupCommandButton(
                    title: "Cancel",
                    systemImage: "xmark.circle",
                    isEnabled: isDownloadingSelectedModel,
                    action: onCancelDownload
                )
                STTPopupCommandButton(
                    title: "Delete",
                    systemImage: "trash",
                    isEnabled: selectedModelCanDelete && !isModelOperationBusy && !state.isRecognitionRunning,
                    isDestructive: true,
                    action: onDeleteModel
                )
            }
        }
    }

    private var recognitionControls: some View {
        HStack(spacing: 8) {
            STTPopupCommandButton(
                title: "Start",
                systemImage: "waveform.badge.mic",
                isEnabled: canStartRecognition,
                action: {
                    onStartRecognition()
                    onDismiss()
                }
            )
            STTPopupCommandButton(
                title: "Stop",
                systemImage: "stop.circle",
                isEnabled: state.isRecognitionRunning,
                action: onStopRecognition
            )
        }
    }

    private var subtitleTimingControls: some View {
        STTPopupCommandButton(
            title: AppUIStrings.sttAlignCutsAndGapsTitle,
            systemImage: "arrow.left.and.right",
            isEnabled: canAlignCutsAndGaps && !state.phase.isBusy,
            action: {
                onAlignCutsAndGaps()
                onDismiss()
            }
        )
        .accessibilityIdentifier("button.stt_popup.align_cuts_and_gaps")
    }

    private var stt2ModelControls: some View {
        HStack(spacing: 8) {
            Text(state.isSTT2TurboInstalled ? "Turbo ready" : "Turbo not installed")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            Spacer(minLength: 6)
            STTPopupCommandButton(
                title: "Download",
                systemImage: "arrow.down.circle",
                isEnabled: !state.isSTT2TurboInstalled && !state.phase.isBusy,
                action: onDownloadSTT2TurboModel
            )
            STTPopupCommandButton(
                title: "Delete",
                systemImage: "trash",
                isEnabled: state.isSTT2TurboInstalled && !state.phase.isBusy,
                isDestructive: true,
                action: onDeleteSTT2TurboModel
            )
        }
    }

    private var stt2Controls: some View {
        VStack(alignment: .leading, spacing: 7) {
            Toggle(
                "Use STT2",
                isOn: Binding(
                    get: { state.usesSTT2Candidate },
                    set: onToggleSTT2Candidate
                )
            )
            .accessibilityIdentifier("toggle.stt_popup.use_stt2")

            Toggle(
                "Full STT2 Comparison",
                isOn: Binding(
                    get: { state.usesFullSTT2Comparison },
                    set: onToggleSTT2FullComparison
                )
            )
            .disabled(
                !state.usesSTT2Candidate
                    || UIDevice.current.userInterfaceIdiom == .phone
                    || state.phase.isBusy
            )
            .accessibilityIdentifier("toggle.stt_popup.full_stt2_comparison")
        }
        .toggleStyle(.switch)
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        .disabled(state.phase.isBusy || !state.isSTT2TurboInstalled)
    }

    private var statusPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.detailText)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
            if showsSTT2CandidateControls {
                Text(state.compactEnsembleStatusText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            if let modelVersionStatusText {
                Text(modelVersionStatusText)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if state.isRecognitionRunning {
                ProgressView(value: min(max(state.progressFraction, 0.02), 1))
                    .progressViewStyle(.linear)
                    .tint(Color.blue)
                    .accessibilityIdentifier("progress.stt_popup_recognition")
                Text("\(Int((state.progressFraction * 100).rounded()))%")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.blue)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(editorInterfaceSettings.whiteModeEnabled ? 0.05 : 0.25))
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(editorInterfaceSettings.palette.popupBorder.opacity(0.65), lineWidth: 1)
        )
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .textCase(.uppercase)
    }

    private var selectedModelStatusText: String {
        WhisperRecognitionMenuPresentation.selectedModelStatusText(
            state: state,
            descriptor: selectedDescriptor
        )
    }

    private var modelVersionStatusText: String? {
        guard let info = state.selectedModelInstallInfo else { return nil }
        let sizeSuffix = info.installedSizeText.map { " · \($0)" } ?? ""
        if info.isUpdateAvailable {
            return "Version \(info.installedVersion) · update \(info.availableVersion)\(sizeSuffix)"
        }
        return "Version \(info.installedVersion)\(sizeSuffix)"
    }

    private func modelRowTrailingText(for descriptor: WhisperRecognitionModelDescriptor) -> String? {
        WhisperRecognitionMenuPresentation.rowTrailingText(for: descriptor, state: state)
    }

    private var popupWidth: CGFloat {
        horizontalSizeClass == .compact ? 336 : 420
    }
}

private struct STTPopupRowButton: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let isSelected: Bool
    let trailingText: String?
    let action: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(isSelected ? Color.cyan : editorInterfaceSettings.palette.secondaryText)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                }
                Spacer(minLength: 8)
                if let trailingText {
                    Text(trailingText)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.cyan)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background(rowBackground)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(rowBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var rowBackground: Color {
        isSelected ? Color.cyan.opacity(0.13) : Color.white.opacity(0.035)
    }

    private var rowBorder: Color {
        isSelected ? Color.cyan.opacity(0.82) : editorInterfaceSettings.palette.popupBorder.opacity(0.55)
    }
}

private struct STTPopupCommandButton: View {
    let title: String
    let systemImage: String
    var isEnabled = true
    var isDestructive = false
    let action: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .foregroundStyle(foregroundColor)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(Color.white.opacity(isEnabled ? 0.06 : 0.025))
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(borderColor, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(title)
    }

    private var foregroundColor: Color {
        guard isEnabled else {
            return editorInterfaceSettings.palette.mutedText.opacity(0.58)
        }
        if isDestructive {
            return Color(red: 1.0, green: 0.22, blue: 0.30)
        }
        return editorInterfaceSettings.palette.primaryText
    }

    private var borderColor: Color {
        guard isEnabled else {
            return editorInterfaceSettings.palette.popupBorder.opacity(0.28)
        }
        if isDestructive {
            return Color(red: 1.0, green: 0.22, blue: 0.30).opacity(0.55)
        }
        return editorInterfaceSettings.palette.popupBorder.opacity(0.65)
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
    /// Retained for call-site compatibility. Boundary jumps are now always
    /// selection-independent and permanently use the clip-boundary yellow.
    var isClipEditTargetActive = false
    var compact = false
    var size: CGFloat? = nil
    let iconFontSize: CGFloat
    let buttonSpacing: CGFloat
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onTabTiming: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    var onSlice: () -> Void = {}
    var isSliceEnabled: Bool = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        HStack(spacing: buttonSpacing) {
            VideoTransportButton(
                title: "<<",
                symbolName: "backward.fill",
                accessibilityID: "button.video.prevCut",
                isEnabled: isVideoLoaded,
                accentColor: NLEClipStripVisualStyle.selectedClipBoxStroke,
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
                longPressAction: onStepBackwardFrame,
                action: onStepBackwardFrame
            )
            VideoTransportButton(
                title: "✂",
                symbolName: "scissors",
                accessibilityID: "button.video.slice",
                isEnabled: isSliceEnabled,
                accentColor: Color.playheadAccent(
                    for: .moving,
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                ),
                showsAccent: false,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.64,
                action: onSlice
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
                title: "I",
                symbolName: nil,
                accessibilityID: "button.video.tabTiming",
                isEnabled: isVideoLoaded,
                accentColor: Color.playheadAccent(
                    for: .moving,
                    whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                ),
                showsAccent: false,
                compact: compact,
                size: size ?? (compact ? 30 : 32),
                iconFontSize: iconFontSize,
                iconScale: 0.72,
                action: onTabTiming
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
                longPressAction: onStepForwardFrame,
                action: onStepForwardFrame
            )
            VideoTransportButton(
                title: ">>",
                symbolName: "forward.fill",
                accessibilityID: "button.video.nextCut",
                isEnabled: isVideoLoaded,
                accentColor: NLEClipStripVisualStyle.selectedClipBoxStroke,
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
    var longPressAction: (() -> Void)? = nil
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var repeatTask: Task<Void, Never>?
    @State private var suppressReleaseTap = false

    var body: some View {
        Button {
            if suppressReleaseTap {
                suppressReleaseTap = false
            } else {
                action()
            }
        } label: {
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
        .onLongPressGesture(
            minimumDuration: 0.32,
            maximumDistance: 24,
            pressing: { pressing in
                if !pressing {
                    repeatTask?.cancel()
                    repeatTask = nil
                }
            },
            perform: startFastScan
        )
        .onDisappear {
            repeatTask?.cancel()
            repeatTask = nil
        }
        .disabled(!isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
    }

    private func startFastScan() {
        guard isEnabled, let longPressAction, repeatTask == nil else { return }
        suppressReleaseTap = true
        repeatTask = Task { @MainActor in
            while !Task.isCancelled {
                longPressAction()
                try? await Task.sleep(nanoseconds: 42_000_000)
            }
        }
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

struct BottomMenuTextLabel: View {
    let title: String
    var fontSize: CGFloat = 16
    var minWidth: CGFloat = 44
    var minHeight: CGFloat = 34
    var showsPremiumBadge = false
    var progressFraction: Double? = nil
    var progressAccessibilityID: String? = nil
    var progressTint: Color = Color.cyan
    var reservesProgressSlot = false
    var showsActivityDot = false
    var activityDotColor: Color = Color.cyan

    var body: some View {
        // Progress is shown by filling the label TEXT itself left→right with the
        // progress tint (owner request), instead of a separate inline bar under
        // the label that was getting clipped by the menu row. The base text keeps
        // its inherited color; an identically-styled tinted copy is overlaid and
        // masked to the visible fill fraction, so the glyphs fill blue as the
        // work progresses.
        Text(title)
            .font(.system(size: fontSize, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .overlay(alignment: .leading) {
                if let progressFraction {
                    GeometryReader { proxy in
                        Text(title)
                            .font(.system(size: fontSize, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                            .foregroundStyle(progressTint)
                            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                            .mask(alignment: .leading) {
                                Rectangle()
                                    .frame(
                                        width: proxy.size.width
                                            * BottomMenuProgressPresentation.visibleFillFraction(progressFraction)
                                    )
                            }
                    }
                    .allowsHitTesting(false)
                    .accessibilityIdentifier(progressAccessibilityID ?? "progress.bottom_menu")
                    .accessibilityValue(
                        "\(Int((BottomMenuProgressPresentation.visibleFillFraction(progressFraction) * 100).rounded())) percent"
                    )
                    .animation(.easeInOut(duration: 0.25), value: progressFraction)
                }
            }
            .frame(minWidth: minWidth, minHeight: minHeight)
            .contentShape(Rectangle())
            .overlay(alignment: .topLeading) {
                if showsPremiumBadge {
                    PremiumCrownBadgeView(compact: true)
                        .offset(x: -3, y: -2)
                }
            }
            .overlay(alignment: .topTrailing) {
                if showsActivityDot {
                    Circle()
                        .fill(activityDotColor)
                        .frame(width: 6, height: 6)
                        .offset(x: 2, y: -1)
                }
            }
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
    var backgroundColor: Color? = nil
    var borderColor: Color? = nil
    var progressFraction: Double? = nil
    var progressAccessibilityID: String? = nil
    var progressTint: Color = Color.cyan
    let action: () -> Void

    private var isSelected: Bool {
        isEnabled && selectedMenuID == itemID
    }

    var body: some View {
        Button(action: action) {
            BottomMenuTextLabel(
                title: title,
                fontSize: compactMenuFontSize,
                minWidth: 44,
                minHeight: minHeight,
                showsPremiumBadge: showsPremiumBadge,
                progressFraction: progressFraction,
                progressAccessibilityID: progressAccessibilityID,
                progressTint: progressTint
            )
            .background {
                if let backgroundColor {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(backgroundColor)
                }
            }
            .overlay {
                if let borderColor {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(borderColor, lineWidth: 1)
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
