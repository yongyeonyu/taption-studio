/// Stable identity shared by the iPad and iPhone bottom-menu adapters.
///
/// `exit` is the historical action identity for the user-facing Home item.
/// Keeping that raw value preserves saved automation and diagnostics while the
/// catalog exposes it as the first iPad item.
public enum BottomMenuItemID: String, CaseIterable, Equatable, Hashable, Sendable {
    case openFiles
    case openVideo
    case openProject
    case stt
    case voice
    case style
    case settings
    case save
    case subtitleExport
    case fcpxml
    case luma
    case youTubeChapters
    case help
    case exit
}

/// The iPad menu order, independent of SwiftUI, localization and feature
/// execution. Screen adapters render these identities with app-owned labels
/// and closures.
public enum PadBottomMenuCatalog {
    public static let homeItemID = BottomMenuItemID.exit

    public static let leftItemIDs: [BottomMenuItemID] = [
        .exit,
        .openFiles,
        .openVideo,
        .openProject,
        .save,
        .subtitleExport
    ]

    public static let rightItemIDs: [BottomMenuItemID] = [
        .voice,
        .youTubeChapters,
        .style,
        .stt,
        .settings,
        .help
    ]

    public static func visibleRightItemIDs(
        showsVoiceMenu: Bool
    ) -> [BottomMenuItemID] {
        rightItemIDs.filter { showsVoiceMenu || $0 != .voice }
    }

    public static func visibleItemIDs(
        showsVoiceMenu: Bool
    ) -> [BottomMenuItemID] {
        leftItemIDs + visibleRightItemIDs(showsVoiceMenu: showsVoiceMenu)
    }
}

/// Stable action identity for the iPhone tab bar and More popup.
public enum PhoneTabBarActionID: String, CaseIterable, Equatable, Hashable, Sendable {
    case openFiles = "open_files"
    case openVideo = "open_video"
    case projectExport = "project_export"
    case projectImport = "project_import"
    case projectOpen = "project_open"
    case save
    case subtitleExport = "subtitle_export"
    case fcpxmlIPad = "fcpxml_ipad"
    case fcpxmlMacBook = "fcpxml_macbook"
    case fcpxmlExcludeVideo = "fcpxml_exclude_video"
    case luma
    case voice
    case youTubeChapters = "youtube_chapters"
    case style
    case stt
    case exit
    case settings
    case help
}

/// The complete iPhone action partition and its stable automation identities.
public enum PhoneTabBarCatalog {
    public static let legacyReachableActionIDs = Set(PhoneTabBarActionID.allCases)

    public static let tabActionIDs: [PhoneTabBarActionID] = [
        .openFiles,
        .voice,
        .youTubeChapters,
        .style,
        .stt
    ]

    public static let moreMenuActionIDs: [PhoneTabBarActionID] = [
        .save,
        .subtitleExport,
        .openVideo,
        .projectExport,
        .projectImport,
        .projectOpen,
        .fcpxmlIPad,
        .fcpxmlMacBook,
        .fcpxmlExcludeVideo,
        .luma,
        .exit,
        .settings,
        .help
    ]

    public static func bottomMenuItemID(
        for action: PhoneTabBarActionID
    ) -> BottomMenuItemID {
        switch action {
        case .openFiles: return .openFiles
        case .openVideo: return .openVideo
        case .projectExport, .projectImport, .projectOpen: return .openProject
        case .save: return .save
        case .subtitleExport: return .subtitleExport
        case .fcpxmlIPad, .fcpxmlMacBook, .fcpxmlExcludeVideo: return .fcpxml
        case .luma: return .luma
        case .voice: return .voice
        case .youTubeChapters: return .youTubeChapters
        case .style: return .style
        case .stt: return .stt
        case .exit: return .exit
        case .settings: return .settings
        case .help: return .help
        }
    }

    public static let moreMenuHighlightSelectionIDs: Set<BottomMenuItemID> =
        Set(moreMenuActionIDs.map { bottomMenuItemID(for: $0) })

    public static let moreButtonAccessibilityID = "button.phone.tab.more"

    public static func accessibilityID(for action: PhoneTabBarActionID) -> String {
        switch action {
        case .openFiles:
            // Stable automation identity inherited from the original File row.
            return "File"
        case .youTubeChapters:
            return "button.youtube_chapters"
        case .exit:
            return "button.exit"
        default:
            return tabActionIDs.contains(action)
                ? "button.phone.tab.\(action.rawValue)"
                : "button.phone_more_menu.\(action.rawValue)"
        }
    }
}
