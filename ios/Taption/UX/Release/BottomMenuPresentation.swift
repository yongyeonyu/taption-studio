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

nonisolated enum BottomMenuStatusPresentation {
    struct Layout: Equatable {
        let fontSize: CGFloat
        let lineHeight: CGFloat
        let lineSpacing: CGFloat
        let verticalOffsetY: CGFloat

        var stackHeight: CGFloat {
            lineHeight * CGFloat(BottomMenuStatusPresentation.maximumVisibleEntryCount)
                + lineSpacing
                    * CGFloat(BottomMenuStatusPresentation.maximumVisibleEntryCount - 1)
        }
    }

    static let maximumVisibleEntryCount = 3
    static let visibleDuration: TimeInterval = 3
    static let rapidDuplicateInterval: TimeInterval = 0.75
    static let fontSize: CGFloat = 11
    static let lineHeight: CGFloat = 14
    static let lineSpacing: CGFloat = 2
    static let standardLayout = Layout(
        fontSize: fontSize,
        lineHeight: lineHeight,
        lineSpacing: lineSpacing,
        verticalOffsetY: newestLineCenterOffsetY
    )
    /// The iPad footer is the 44pt band between the touchpad boundary and the
    /// device bottom. Three compact rows start at that top boundary, leaving
    /// the remaining space as bottom margin so the newest row never hugs the
    /// screen edge.
    static var padFooterLayout: Layout {
        let layout = Layout(
            fontSize: fontSize - 1,
            lineHeight: 11.5,
            lineSpacing: 0,
            verticalOffsetY: 0
        )
        let centeredTopMargin =
            (EditorBottomMenuLayoutMetrics.minimumPadHeight - layout.stackHeight) / 2
        return Layout(
            fontSize: layout.fontSize,
            lineHeight: layout.lineHeight,
            lineSpacing: layout.lineSpacing,
            verticalOffsetY: -centeredTopMargin
        )
    }
    static var stackHeight: CGFloat {
        lineHeight * CGFloat(maximumVisibleEntryCount)
            + lineSpacing * CGFloat(maximumVisibleEntryCount - 1)
    }
    /// The fixed three-row stack is centered as a whole, so move it upward
    /// until the newest (bottom) row occupies the visual center. Older rows
    /// then advance upward one non-overlapping slot per incoming message.
    static var newestLineCenterOffsetY: CGFloat {
        -CGFloat(maximumVisibleEntryCount - 1) * (lineHeight + lineSpacing) / 2
    }
    private static let suppressedIdleMessages = [
        "Sample iPad UI inside the red frame.",
        "iPad preview sample."
    ]

    static func shouldEnqueue(_ statusMessage: String) -> Bool {
        let trimmed = statusMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty
            && !suppressedIdleMessages.contains(trimmed)
    }
}

nonisolated struct BottomMenuStatusLogState: Equatable {
    struct Entry: Identifiable, Equatable {
        let id: UInt64
        let message: String
        let insertedAt: TimeInterval
    }

    private(set) var entries: [Entry] = []
    private var nextID: UInt64 = 0

    /// Storage stays newest-first for duplicate and expiry checks; rendering
    /// is chronological so a new entry owns the center line and pushes all
    /// existing lines upward.
    var displayEntries: [Entry] {
        Array(entries.reversed())
    }

    @discardableResult
    mutating func enqueue(
        _ message: String,
        now: TimeInterval
    ) -> UInt64? {
        prune(now: now)
        guard BottomMenuStatusPresentation.shouldEnqueue(message) else { return nil }
        if let newest = entries.first,
           newest.message == message,
           now - newest.insertedAt < BottomMenuStatusPresentation.rapidDuplicateInterval {
            return nil
        }
        nextID &+= 1
        let entry = Entry(id: nextID, message: message, insertedAt: now)
        entries.insert(entry, at: 0)
        if entries.count > BottomMenuStatusPresentation.maximumVisibleEntryCount {
            entries.removeLast(
                entries.count - BottomMenuStatusPresentation.maximumVisibleEntryCount
            )
        }
        return entry.id
    }

    mutating func remove(id: UInt64) {
        entries.removeAll { $0.id == id }
    }

    mutating func prune(now: TimeInterval) {
        entries.removeAll {
            now - $0.insertedAt >= BottomMenuStatusPresentation.visibleDuration
        }
    }
}

extension Notification.Name {
    static let taptionEditorStatusEvent = Notification.Name("TaptionEditorStatusEvent")
}

enum EditorStatusEventCenter {
    static let messageKey = "message"

    @MainActor
    static func post(_ message: String) {
        NotificationCenter.default.post(
            name: .taptionEditorStatusEvent,
            object: nil,
            userInfo: [messageKey: message]
        )
    }
}

enum BottomMenuSavePresentation {
    static let dirtyTextHex = "#FF3B30"

    static func dirtyColor() -> Color {
        SpeakerPalette.color(hex: dirtyTextHex)
    }
}

enum WhisperRecognitionMenuPresentation {
    static func isSystemManagedModel(_ modelID: WhisperRecognitionModelID) -> Bool {
        modelID == .appleSpeechTranscriber
    }

    static func isModelSelectable(
        _ modelID: WhisperRecognitionModelID,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> Bool {
        guard isSystemManagedModel(modelID) else { return true }
        return appleSpeechStatus.isEnabled
    }

    static func isModelReady(
        _ modelID: WhisperRecognitionModelID,
        state: WhisperRecognitionMenuState,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> Bool {
        if isSystemManagedModel(modelID) {
            return appleSpeechStatus.isEnabled
        }
        return state.installedModelIDs.contains(modelID)
    }

    static func canDownloadModel(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
    }

    static func canDeleteModel(_ modelID: WhisperRecognitionModelID) -> Bool {
        !isSystemManagedModel(modelID)
            && WhisperRecognitionModelCatalog.descriptor(for: modelID) != nil
    }

    static func canStartRecognition(
        _ state: WhisperRecognitionMenuState,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> Bool {
        (isModelReady(
            state.selectedModelID,
            state: state,
            appleSpeechStatus: appleSpeechStatus
        ) || canDownloadModel(state.selectedModelID))
            && !state.phase.isBusy
    }

    static func selectedModelStatusText(
        state: WhisperRecognitionMenuState,
        descriptor: WhisperRecognitionModelDescriptor?
    ) -> String {
        let name = descriptor?.displayName ?? state.selectedModelID.rawValue
        if isSystemManagedModel(state.selectedModelID) {
            switch AppleSpeechTranscriberModelAvailability.currentStatus {
            case .available:
                return "\(name) · available"
            case .requiresIOS26:
                return "\(name) · requires iOS 26"
            case .frameworkUnavailable:
                return "\(name) · unavailable"
            }
        }
        if isModelReady(state.selectedModelID, state: state) {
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
        if isSystemManagedModel(descriptor.id) {
            switch AppleSpeechTranscriberModelAvailability.currentStatus {
            case .available:
                return "\(descriptor.displayName) · available"
            case .requiresIOS26:
                return "\(descriptor.displayName) · requires iOS 26"
            case .frameworkUnavailable:
                return "\(descriptor.displayName) · unavailable"
            }
        }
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
        if isSystemManagedModel(descriptor.id) {
            switch AppleSpeechTranscriberModelAvailability.currentStatus {
            case .available:
                return "Available"
            case .requiresIOS26:
                return "Requires iOS 26"
            case .frameworkUnavailable:
                return "Unavailable"
            }
        }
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
    static func startTap(
        state: WhisperRecognitionMenuState,
        appleSpeechStatus: AppleSpeechTranscriberModelAvailabilityStatus =
            AppleSpeechTranscriberModelAvailability.currentStatus
    ) -> STTRecognitionPopupTapAction {
        WhisperRecognitionMenuPresentation.isModelReady(
            state.selectedModelID,
            state: state,
            appleSpeechStatus: appleSpeechStatus
        ) ? .startRecognition : .promptSTT1Download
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
