/// IPHNUX1107 (owner 2026-11-07): the iPhone portrait editor is organised like
/// a commercial mobile editor (VLLO / CapCut). A top bar carries the document
/// actions; the bottom dock shows six tool categories, and a category opens its
/// tools in place of the category row. Identity and order live here; the app
/// adapter owns icons, copy, gates and the closures that run each tool.

/// Document actions on the iPhone top bar.
public enum PhoneTopBarActionID: String, CaseIterable, Equatable, Hashable, Sendable {
    case home
    case undo
    case redo
    case save
    case export
}

/// The bottom dock's categories, in display order.
public enum PhoneToolCategory: String, CaseIterable, Equatable, Hashable, Sendable {
    case edit
    case subtitle
    case auto
    case style
    case voice
    case project
}

/// Every tool a category opens. Raw values are stable automation identities.
public enum PhoneToolID: String, CaseIterable, Equatable, Hashable, Sendable {
    // Edit
    case slice
    case erase
    case pencil
    case tabTiming = "tab_timing"
    case splitClip = "split_clip"
    case trimClipStart = "trim_clip_start"
    case trimClipEnd = "trim_clip_end"
    case moveClipPrevious = "move_clip_previous"
    case moveClipNext = "move_clip_next"
    case marker
    // Subtitle
    case search
    case chapters
    // Auto
    case autoCaption = "auto_caption"
    case voiceActivity = "voice_activity"
    case cutAnalysis = "cut_analysis"
    case speakers
    case translation
    // Style
    case subtitleStyle = "subtitle_style"
    case avatarPacks = "avatar_packs"
    // Voice
    case voiceInput = "voice_input"
    // Project
    case openFiles = "open_files"
    case openVideo = "open_video"
    case projectOpen = "project_open"
    case projectExport = "project_export"
    case mediaManager = "media_manager"
    case reviewPackage = "review_package"
    case fcpxmlIPad = "fcpxml_ipad"
    case fcpxmlMacBook = "fcpxml_macbook"
    case fcpxmlExcludeVideo = "fcpxml_exclude_video"
    case luma
    case closeVideo = "close_video"
    case settings
    case help
}

public enum PhoneToolCatalog {
    public static let categories: [PhoneToolCategory] = PhoneToolCategory.allCases

    public static func tools(for category: PhoneToolCategory) -> [PhoneToolID] {
        switch category {
        case .edit:
            return [.slice, .erase, .pencil, .tabTiming, .splitClip, .trimClipStart,
                    .trimClipEnd, .moveClipPrevious, .moveClipNext, .marker]
        case .subtitle:
            return [.search, .chapters]
        case .auto:
            return [.autoCaption, .voiceActivity, .cutAnalysis, .speakers, .translation]
        case .style:
            return [.subtitleStyle, .avatarPacks]
        case .voice:
            return [.voiceInput]
        case .project:
            return [.openFiles, .openVideo, .projectOpen, .projectExport, .mediaManager,
                    .reviewPackage, .fcpxmlIPad, .fcpxmlMacBook, .fcpxmlExcludeVideo,
                    .luma, .closeVideo, .settings, .help]
        }
    }

    public static func category(of tool: PhoneToolID) -> PhoneToolCategory {
        categories.first { tools(for: $0).contains(tool) }!
    }

    /// A category with one tool runs it directly instead of opening a tool row.
    public static func directTool(for category: PhoneToolCategory) -> PhoneToolID? {
        let tools = tools(for: category)
        return tools.count == 1 ? tools[0] : nil
    }

    public static func accessibilityID(for category: PhoneToolCategory) -> String {
        "button.phone.dock.\(category.rawValue)"
    }

    public static func accessibilityID(for tool: PhoneToolID) -> String {
        "button.phone.tool.\(tool.rawValue)"
    }

    public static func accessibilityID(for action: PhoneTopBarActionID) -> String {
        "button.phone.top.\(action.rawValue)"
    }

    public static let backButtonAccessibilityID = "button.phone.dock.back"

    /// Where each legacy tab-bar / More action lives now. `projectImport` was
    /// never shown on iPhone (filtered out of More), so it has no new home.
    public enum Destination: Equatable, Sendable {
        case topBar(PhoneTopBarActionID)
        case tool(PhoneToolID)
        case notShipped
    }

    public static func destination(for legacy: PhoneTabBarActionID) -> Destination {
        switch legacy {
        case .openFiles: return .tool(.openFiles)
        case .openVideo: return .tool(.openVideo)
        case .projectExport: return .tool(.projectExport)
        case .projectImport: return .notShipped
        case .projectOpen: return .tool(.projectOpen)
        case .save: return .topBar(.save)
        case .subtitleExport: return .topBar(.export)
        case .fcpxmlIPad: return .tool(.fcpxmlIPad)
        case .fcpxmlMacBook: return .tool(.fcpxmlMacBook)
        case .fcpxmlExcludeVideo: return .tool(.fcpxmlExcludeVideo)
        case .luma: return .tool(.luma)
        case .voice: return .tool(.voiceInput)
        case .youTubeChapters: return .tool(.chapters)
        case .style: return .tool(.subtitleStyle)
        case .stt: return .tool(.autoCaption)
        case .exit: return .topBar(.home)
        case .settings: return .tool(.settings)
        case .help: return .tool(.help)
        }
    }
}
