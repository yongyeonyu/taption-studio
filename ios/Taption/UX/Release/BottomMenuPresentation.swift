import CoreGraphics
import SwiftUI

enum BottomMenuItemID: String, CaseIterable, Equatable {
    case openFiles
    case openVideo
    case openProject
    case stt
    case vad
    case voice
    case style
    case settings
    case save
    case fcpxml
    case luma
    case youTubeChapters
    case help
    case exit
}

enum BottomMenuItemPresentation {
    static let selectedTextHex = "#FF0AA8"
    static let normalTextHex = "#F5F7FA"
    static let disabledTextOpacity: CGFloat = 0.30
    static let enabledTextOpacity: CGFloat = 0.96
    static let loweredTextOffsetRatio: CGFloat = 0
    static let mainMenuVerticalCenterRatio: CGFloat = 0.5
    static let exitChromePolicy = "textOnly"
    static let exitButtonRole: ButtonRole? = nil

    static func loweredTextOffsetY(forControlHeight controlHeight: CGFloat) -> CGFloat {
        max(0, controlHeight) * loweredTextOffsetRatio
    }

    static func mainMenuCenterY(forContainerHeight containerHeight: CGFloat) -> CGFloat {
        max(0, containerHeight) * mainMenuVerticalCenterRatio
    }

    static func selectedColor(whiteModeEnabled: Bool) -> Color {
        if whiteModeEnabled {
            return EditorChromePalette(isWhiteModeEnabled: true).accentPrimary
        }
        return EditorAccentThemeRuntime.currentTheme.menuSelectionAccent
    }

    static func foregroundHex(isEnabled: Bool, isSelected: Bool, isPressed: Bool = false) -> String {
        guard isEnabled else { return normalTextHex }
        return (isSelected || isPressed) ? selectedTextHex : normalTextHex
    }

    static func foregroundOpacity(isEnabled: Bool) -> CGFloat {
        isEnabled ? enabledTextOpacity : disabledTextOpacity
    }

    static func foregroundColor(
        isEnabled: Bool,
        isSelected: Bool,
        isPressed: Bool = false,
        whiteModeEnabled: Bool
    ) -> Color {
        if isSelected || isPressed {
            return selectedColor(whiteModeEnabled: whiteModeEnabled)
        }
        if whiteModeEnabled {
            return Color(red: 0.110, green: 0.145, blue: 0.214)
        }
        return SpeakerPalette.color(hex: normalTextHex)
    }
}

enum BottomMenuProgressPresentation {
    static let barHeight: CGFloat = 4
    static let minimumVisibleFillFraction: CGFloat = 0.22
    static let progressLayerZIndex: Double = 8
    static let progressUsesLayoutNeutralOverlay = true

    static func showsInlineSTTProgress(isPhone: Bool) -> Bool {
        !isPhone
    }

    static func usesSolidSTTActivityTint(
        isRecognizing: Bool,
        showsInlineProgress: Bool
    ) -> Bool {
        isRecognizing && !showsInlineProgress
    }

    static func visibleFillFraction(_ progressFraction: Double) -> CGFloat {
        guard progressFraction.isFinite else { return minimumVisibleFillFraction }
        return min(1, max(minimumVisibleFillFraction, CGFloat(progressFraction)))
    }

    /// Whether the bottom "Video Analysis" (영상 분석) indicator should read as
    /// running. VAD (speech-region) analysis is a SEPARATE mode from video / cut
    /// analysis, so a VAD run must NOT light up the video-analysis indicator —
    /// while VAD is running the video-analysis value is 0 / off
    /// (owner: "vad 분석시 영상 분석 값은 0으로"). Only an actual clip / cut
    /// analysis (a published `clipAnalysisProgress`) counts as video analysis.
    static func videoAnalysisIndicatorActive(
        isVADSpeechRegionLoading: Bool,
        clipAnalysisProgress: Double?
    ) -> Bool {
        // `isVADSpeechRegionLoading` is intentionally ignored for the truthiness:
        // it is a parameter only so callers/tests document that a VAD run maps to
        // the 0/off state and never re-enters this indicator.
        _ = isVADSpeechRegionLoading
        return clipAnalysisProgress != nil
    }
}

enum BottomMenuStatusPresentation {
    static func showsProjectSaveFeedback(_ statusMessage: String) -> Bool {
        statusMessage == AppUIStrings.localProjectSavingMessage
            || statusMessage.hasPrefix(AppUIStrings.localProjectSavedMessage(""))
            || statusMessage.hasPrefix(AppUIStrings.localProjectSaveFailed(""))
    }
}

enum BottomMenuSavePresentation {
    static let dirtyTextHex = "#FF3B30"

    static func dirtyColor() -> Color {
        SpeakerPalette.color(hex: dirtyTextHex)
    }
}

enum WhisperRecognitionMenuPresentation {
    static func canDownloadModel(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
    }

    static func canStartRecognition(_ state: WhisperRecognitionMenuState) -> Bool {
        (state.isSelectedModelInstalled || canDownloadModel(state.selectedModelID))
            && !state.phase.isBusy
    }

    static func selectedModelStatusText(
        state: WhisperRecognitionMenuState,
        descriptor: WhisperRecognitionModelDescriptor?
    ) -> String {
        let name = descriptor?.displayName ?? state.selectedModelID.rawValue
        if state.isSelectedModelInstalled {
            return "\(name) · downloaded"
        }
        if state.phase == .downloading {
            return "\(name) · downloading"
        }
        if !canDownloadModel(state.selectedModelID) {
            return "\(name) · unavailable"
        }
        return "\(name) · not downloaded"
    }

    static func modelTitle(
        for descriptor: WhisperRecognitionModelDescriptor,
        state: WhisperRecognitionMenuState
    ) -> String {
        if state.modelInstallInfosByID[descriptor.id]?.isUpdateAvailable == true {
            return "\(descriptor.displayName) · update"
        }
        if state.installedModelIDs.contains(descriptor.id) {
            return "\(descriptor.displayName) · downloaded"
        }
        guard canDownloadModel(descriptor.id) else {
            return "\(descriptor.displayName) · unavailable"
        }
        return descriptor.displayName
    }

    static func rowTrailingText(
        for descriptor: WhisperRecognitionModelDescriptor,
        state: WhisperRecognitionMenuState
    ) -> String? {
        if state.modelInstallInfosByID[descriptor.id]?.isUpdateAvailable == true {
            return "Update"
        }
        if state.installedModelIDs.contains(descriptor.id) {
            return "Downloaded"
        }
        if !canDownloadModel(descriptor.id) {
            return "Unavailable"
        }
        return nil
    }
}

nonisolated enum STTRecognitionPopupTapAction: Equatable {
    case startRecognition
    case setSTT2(Bool)
    case promptSTT1Download
    case promptSTT2Download
}

enum STTRecognitionPopupModelRowAction: String, Equatable, Sendable {
    case download
    case update
    case cancel
    case delete
}

enum STTRecognitionPopupInteractionPolicy {
    static func startTap(state: WhisperRecognitionMenuState) -> STTRecognitionPopupTapAction {
        state.isSelectedModelInstalled ? .startRecognition : .promptSTT1Download
    }

    static func stt2Tap(enabled: Bool, state: WhisperRecognitionMenuState) -> STTRecognitionPopupTapAction {
        enabled && !state.isSTT2TurboInstalled ? .promptSTT2Download : .setSTT2(enabled)
    }

    static func modelRowActions(
        isInstalled: Bool,
        isDownloading: Bool,
        hasUpdate: Bool
    ) -> [STTRecognitionPopupModelRowAction] {
        if isDownloading { return [.cancel] }
        if hasUpdate { return [.update, .delete] }
        if isInstalled { return [.delete] }
        return [.download]
    }
}
