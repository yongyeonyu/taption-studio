import Foundation

/// Owner batch 2026-08-04 #10, Phase 1 (chrome only): the iPhone bottom bar
/// becomes a tab bar — 파일·음성·챕터·자막·자동 plus 더보기 — and the 더보기
/// popup absorbs 설정·도움말·저장 together with every action the retired
/// video-overlay hamburger carried. Every id here was reachable on phone before
/// the restructure (footer overflow menu, footer Home button and the
/// video-overlay hamburger), and each must stay reachable exactly once across
/// the tab bar + 더보기 mapping. `PhoneTabBarCatalogTests` pins that.
///
/// The later menu merge removed one id outright: 영상 분석 is no longer a menu
/// of its own, it is a set of tabs inside 자동 자막 (`stt`), so it is reachable
/// through that tab instead of through a second entry point.
nonisolated enum PhoneTabBarActionID: String, CaseIterable, Sendable {
    case openFiles = "open_files"
    case openVideo = "open_video"
    case projectExport = "project_export"
    case projectImport = "project_import"
    case projectOpen = "project_open"
    case save
    case fcpxmlIPad = "fcpxml_ipad"
    case fcpxmlMacBook = "fcpxml_macbook"
    case fcpxmlExcludeVideo = "fcpxml_exclude_video"
    case luma
    case voice
    case youTubeChapters = "youtube_chapters"
    case style
    /// The merged 자동 자막 menu; the separate `video_analysis` row was removed
    /// when 영상 분석 became tabs of this menu.
    case stt
    case exit
    case settings
    case help
}

nonisolated enum PhoneTabBarCatalog {
    /// The complete pre-restructure phone action surface. The union of the old
    /// footer overflow menu, the footer Home button and the video-overlay
    /// hamburger is exactly `PhoneTabBarActionID.allCases`; the alias exists so
    /// the 1:1 reachability test reads as the owner-approved contract.
    static let legacyReachableActionIDs = Set(PhoneTabBarActionID.allCases)

    /// Tab order is owner-fixed: 파일·음성·챕터·자막·자동 (+ 더보기). 챕터
    /// stays immediately right of 음성 (owner 07-29 placement, preserved).
    static let tabActionIDs: [PhoneTabBarActionID] = [
        .openFiles,
        .voice,
        .youTubeChapters,
        .style,
        .stt
    ]

    /// 더보기 popup rows, in presentation order. 저장·설정·도움말 plus the
    /// remaining hamburger items. 영상 분석 left this list when it merged into
    /// the 자동 자막 tab, which the tab bar already exposes.
    static let moreMenuActionIDs: [PhoneTabBarActionID] = [
        .save,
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

    /// Selection-underline identity for the shared bottom-menu button chrome.
    static func bottomMenuItemID(for action: PhoneTabBarActionID) -> BottomMenuItemID {
        switch action {
        case .openFiles: return .openFiles
        case .openVideo: return .openVideo
        case .projectExport, .projectImport, .projectOpen: return .openProject
        case .save: return .save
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

    /// Bottom-menu selection ids whose active popup lights the 더보기 tab —
    /// the actions it absorbed, mapped onto the shared selection identity.
    static let moreMenuHighlightSelectionIDs: Set<BottomMenuItemID> =
        Set(moreMenuActionIDs.map { bottomMenuItemID(for: $0) })

    static let moreButtonAccessibilityID = "button.phone.tab.more"

    /// Identifiers already targeted by automation keep their exact values
    /// across the restructure (owner constraint): the File entry keeps the
    /// legacy title-identifier of the old overflow menu button, 챕터 keeps
    /// `button.youtube_chapters`, and Home keeps `button.exit`.
    static func accessibilityID(for action: PhoneTabBarActionID) -> String {
        switch action {
        case .openFiles:
            return AppUIStrings.openFilesMenuTitle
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

/// Phase 1 toasts: on iPhone the persistent footer status log is replaced by
/// transient toasts on the EXISTING center-toast lane
/// (`EditorCanvasView.presentCenterToast`) — no second toast system. The lane
/// keeps its 1-second dwell for mode-toggle cues; status traffic borrows the
/// footer log's severity classification so failures linger and progress ticks
/// stay brief.
nonisolated enum PhoneStatusToastPresentation {
    static let progressVisibleDuration: TimeInterval = 1.6
    static let infoVisibleDuration: TimeInterval = 2.6
    static let failureVisibleDuration: TimeInterval = 6

    /// Same admission rule as the iPad footer log: idle/sample text and blank
    /// messages never earn a toast.
    static func shouldPresent(_ message: String) -> Bool {
        BottomMenuStatusPresentation.shouldEnqueue(message)
    }

    static func visibleDuration(for message: String) -> TimeInterval {
        switch BottomMenuStatusPresentation.severity(for: message) {
        case .progress:
            return progressVisibleDuration
        case .info:
            return infoVisibleDuration
        case .failure:
            return failureVisibleDuration
        }
    }
}
