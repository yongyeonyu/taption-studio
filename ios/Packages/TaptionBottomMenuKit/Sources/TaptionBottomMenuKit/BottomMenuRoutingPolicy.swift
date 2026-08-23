/// App state reduced to the values needed to choose one active bottom-menu
/// identity. Popup objects, document state and view models remain app-owned.
public struct BottomMenuSelectionState: Equatable, Sendable {
    public var hasUnsavedChanges: Bool
    public var isSettingsPresented: Bool
    public var isProjectMenuPresented: Bool
    public var isSubtitleExportPresented: Bool
    public var isSubtitleStylePresented: Bool
    public var isAutoCaptionPresented: Bool
    public var isChapterListPresented: Bool
    public var isVoiceActive: Bool

    public init(
        hasUnsavedChanges: Bool,
        isSettingsPresented: Bool,
        isProjectMenuPresented: Bool,
        isSubtitleExportPresented: Bool = false,
        isSubtitleStylePresented: Bool,
        isAutoCaptionPresented: Bool,
        isChapterListPresented: Bool,
        isVoiceActive: Bool
    ) {
        self.hasUnsavedChanges = hasUnsavedChanges
        self.isSettingsPresented = isSettingsPresented
        self.isProjectMenuPresented = isProjectMenuPresented
        self.isSubtitleExportPresented = isSubtitleExportPresented
        self.isSubtitleStylePresented = isSubtitleStylePresented
        self.isAutoCaptionPresented = isAutoCaptionPresented
        self.isChapterListPresented = isChapterListPresented
        self.isVoiceActive = isVoiceActive
    }
}

public enum BottomMenuSelectionPolicy {
    public static func selectedItemID(
        for state: BottomMenuSelectionState
    ) -> BottomMenuItemID? {
        if state.isSubtitleExportPresented { return .subtitleExport }
        if state.hasUnsavedChanges { return .save }
        if state.isSettingsPresented { return .settings }
        if state.isProjectMenuPresented { return .openProject }
        if state.isSubtitleStylePresented { return .style }
        if state.isAutoCaptionPresented { return .stt }
        if state.isChapterListPresented { return .youTubeChapters }
        if state.isVoiceActive { return .voice }
        return nil
    }
}

/// Popup identity needed by the app adapter when preparing an action. This is
/// deliberately UI-free: the app maps it to its concrete popup state.
public enum BottomMenuPopupID: String, Equatable, Sendable {
    case settings
    case projectMenu
    case subtitleExport
    case subtitleStyle
    case autoCaption
    case chapterList
    case phoneMoreMenu
}

/// Cleanup route applied before a bottom-menu action executes.
public enum BottomMenuActionPreparation: Equatable, Sendable {
    case navigation
    case popup(
        BottomMenuPopupID,
        clearsActiveSubtitleSelectionMove: Bool
    )
    case direct
    case auxiliary
}

public enum BottomMenuActionPreparationPolicy {
    public static func preparation(
        for itemID: BottomMenuItemID
    ) -> BottomMenuActionPreparation {
        switch itemID {
        case .openFiles, .openVideo, .save, .fcpxml, .luma:
            return .navigation
        case .subtitleExport:
            return .popup(.subtitleExport, clearsActiveSubtitleSelectionMove: true)
        case .openProject:
            return .popup(.projectMenu, clearsActiveSubtitleSelectionMove: true)
        case .stt:
            return .popup(.autoCaption, clearsActiveSubtitleSelectionMove: true)
        case .style:
            return .popup(.subtitleStyle, clearsActiveSubtitleSelectionMove: false)
        case .settings:
            return .popup(.settings, clearsActiveSubtitleSelectionMove: true)
        case .youTubeChapters:
            return .popup(.chapterList, clearsActiveSubtitleSelectionMove: true)
        case .voice:
            return .direct
        case .help, .exit:
            return .auxiliary
        }
    }

    public static let phoneMoreMenuPreparation = BottomMenuActionPreparation.popup(
        .phoneMoreMenu,
        clearsActiveSubtitleSelectionMove: true
    )
}
