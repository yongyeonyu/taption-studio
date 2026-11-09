import SwiftUI
import TaptionBottomMenuKit

/// IPHNUX1107: what the iPhone dock and top bar can run. Built by the editor
/// canvas from the closures the old tab bar and More menu already used, so
/// every tool keeps its preparation, premium gate and persistence.
struct PhoneToolDockActions {
    var perform: (PhoneToolID) -> Void
    /// Hidden tools (feature gates) are left out of the row.
    var isAvailable: (PhoneToolID) -> Bool = { _ in true }
    var isEnabled: (PhoneToolID) -> Bool = { _ in true }
    /// The source label when it depends on editor state (close video or hide clip).
    var labelOverride: (PhoneToolID) -> String? = { _ in nil }
    /// A category tinted with the accent while its work runs (Auto, Voice).
    var activeCategoryColor: (PhoneToolCategory) -> Color? = { _ in nil }
}

/// Icons and the English source of each label/hint. Icon-only on screen
/// (AGENTS.md); the label and hint are the accessibility text.
enum PhoneToolDockPresentation {
    static func icon(for category: PhoneToolCategory) -> BottomMenuIconDescriptor {
        switch category {
        case .edit: return .system("scissors")
        case .subtitle: return .system("text.alignleft")
        case .auto: return .templateAsset("BottomMenuAutoCaption")
        case .style: return .system("textformat")
        case .voice: return .system("person.wave.2")
        case .project: return .system("folder")
        }
    }

    static func label(for category: PhoneToolCategory) -> String {
        switch category {
        case .edit: return "Edit tools"
        case .subtitle: return "Subtitle tools"
        case .auto: return "Auto tools"
        case .style: return "Style tools"
        case .voice: return "Voice input"
        case .project: return "Project tools"
        }
    }

    static func icon(for tool: PhoneToolID) -> BottomMenuIconDescriptor {
        switch tool {
        case .slice: return .system("scissors")
        case .erase: return .system("eraser")
        case .pencil: return .system("pencil")
        case .tabTiming: return .system("arrow.right.to.line.compact")
        case .splitClip: return .system("square.split.2x1")
        case .trimClipStart: return .system("arrow.left.to.line")
        case .trimClipEnd: return .system("arrow.right.to.line")
        case .moveClipPrevious: return .system("arrow.left.square")
        case .moveClipNext: return .system("arrow.right.square")
        case .marker: return .system("flag")
        case .search: return .system("magnifyingglass")
        case .chapters: return .system("list.bullet.indent")
        case .autoCaption: return .templateAsset("BottomMenuAutoCaption")
        case .voiceActivity: return .system("waveform")
        case .cutAnalysis: return .system("film.stack")
        case .speakers: return .system("person.2")
        case .translation: return .system("character.book.closed")
        case .subtitleStyle: return .system("textformat")
        case .avatarPacks: return .system("person.crop.square.on.square.angled")
        case .voiceInput: return .system("person.wave.2")
        case .openFiles: return .system("doc")
        case .openVideo: return .system("film")
        case .projectOpen: return .system("folder")
        case .projectExport: return .system("arrow.up.doc")
        case .mediaManager: return .system("rectangle.stack")
        case .reviewPackage: return .system("text.bubble")
        case .fcpxmlIPad: return .system("ipad")
        case .fcpxmlMacBook: return .system("laptopcomputer")
        case .fcpxmlExcludeVideo: return .system("video.slash")
        case .luma: return .system("sun.max")
        case .closeVideo: return .system("xmark")
        case .settings: return .system("gearshape")
        case .help: return .system("questionmark.circle")
        }
    }

    static func label(for tool: PhoneToolID) -> String {
        switch tool {
        case .slice: return "Split at playhead"
        case .erase: return "Erase at playhead"
        case .pencil: return "Edit subtitle"
        case .tabTiming: return "Set subtitle boundary"
        case .splitClip: return "Split clip"
        case .trimClipStart: return "Trim clip start"
        case .trimClipEnd: return "Trim clip end"
        case .moveClipPrevious: return "Move clip earlier"
        case .moveClipNext: return "Move clip later"
        case .marker: return "Add marker"
        case .search: return "Search subtitles"
        case .chapters: return "Chapters"
        case .autoCaption: return "Auto Caption"
        case .voiceActivity: return "Voice segments"
        case .cutAnalysis: return "Cut analysis"
        case .speakers: return "Speakers"
        case .translation: return "Translation"
        case .subtitleStyle: return "Subtitle style"
        case .avatarPacks: return "Avatar packs"
        case .voiceInput: return "Voice input"
        case .openFiles: return "Open files"
        case .openVideo: return "Open video"
        case .projectOpen: return "Open project"
        case .projectExport: return "Export project"
        case .mediaManager: return "Media manager"
        case .reviewPackage: return "Review package"
        case .fcpxmlIPad: return "Final Cut for iPad"
        case .fcpxmlMacBook: return "Final Cut for Mac"
        case .fcpxmlExcludeVideo: return "Final Cut without video"
        case .luma: return "LumaFusion"
        case .closeVideo: return AppUIStrings.closeVideoButtonTitle
        case .settings: return "Settings"
        case .help: return "Help"
        }
    }

    static func icon(for action: PhoneTopBarActionID) -> String {
        switch action {
        case .home: return "house"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .save: return "square.and.arrow.down"
        case .export: return "square.and.arrow.up"
        }
    }

    static func label(for action: PhoneTopBarActionID) -> String {
        switch action {
        case .home: return "Home"
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .save: return "Save"
        case .export: return "Export"
        }
    }

    static let openCategoryHint = "Shows this category's tools."
    static let backLabel = "Back to categories"
}

/// IPHNUX1107: the iPhone bottom dock. Six category icons; a category opens
/// its tools in the same row with a back button, like VLLO / CapCut. A
/// one-tool category (Voice) runs its tool directly.
struct PhoneToolDockRow: View {
    let actions: PhoneToolDockActions
    var showsVoiceCategory = true
    var itemHeight: CGFloat = TaptionControlMetrics.minimumTouchTargetHeight

    @ObservedObject private var store = PhoneToolDockStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var visibleCategories: [PhoneToolCategory] {
        PhoneToolCatalog.categories.filter { category in
            if category == .voice, !showsVoiceCategory { return false }
            return PhoneToolCatalog.tools(for: category).contains(where: actions.isAvailable)
        }
    }

    var body: some View {
        Group {
            if let category = store.openCategory, visibleCategories.contains(category) {
                toolRow(category)
            } else {
                categoryRow
            }
        }
        .animation(.easeOut(duration: 0.16), value: store.openCategory)
    }

    private var categoryRow: some View {
        HStack(spacing: 0) {
            ForEach(visibleCategories, id: \.rawValue) { category in
                Button {
                    if let tool = PhoneToolCatalog.directTool(for: category) {
                        actions.perform(tool)
                    } else {
                        store.open(category)
                    }
                } label: {
                    BottomMenuTextLabel(
                        title: text(PhoneToolDockPresentation.label(for: category)),
                        iconDescriptor: PhoneToolDockPresentation.icon(for: category),
                        minWidth: 44,
                        minHeight: itemHeight
                    )
                    .foregroundStyle(actions.activeCategoryColor(category) ?? idleColor)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .disabled(PhoneToolCatalog.directTool(for: category).map { !actions.isEnabled($0) } ?? false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text(PhoneToolDockPresentation.label(for: category)))
                .accessibilityHint(
                    PhoneToolCatalog.directTool(for: category) == nil
                        ? text(PhoneToolDockPresentation.openCategoryHint)
                        : ""
                )
                .accessibilityIdentifier(PhoneToolCatalog.accessibilityID(for: category))
                .modifier(PhoneDockTutorialAnchor(category: category))
            }
        }
        .transition(.opacity)
    }

    private func toolRow(_ category: PhoneToolCategory) -> some View {
        HStack(spacing: 0) {
            Button {
                store.close()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 44, height: itemHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(idleColor)
            .accessibilityLabel(text(PhoneToolDockPresentation.backLabel))
            .accessibilityIdentifier(PhoneToolCatalog.backButtonAccessibilityID)

            Rectangle()
                .fill(palette.border)
                .frame(width: 1, height: itemHeight * 0.6)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(PhoneToolCatalog.tools(for: category).filter(actions.isAvailable), id: \.rawValue) { tool in
                        toolButton(tool)
                    }
                }
                .padding(.horizontal, 6)
            }
        }
        .transition(.opacity)
    }

    private func toolButton(_ tool: PhoneToolID) -> some View {
        let enabled = actions.isEnabled(tool)
        let label = text(actions.labelOverride(tool) ?? PhoneToolDockPresentation.label(for: tool))
        return Button {
            actions.perform(tool)
        } label: {
            BottomMenuTextLabel(
                title: label,
                iconDescriptor: PhoneToolDockPresentation.icon(for: tool),
                minWidth: 48,
                minHeight: itemHeight
            )
            .foregroundStyle(idleColor.opacity(BottomMenuItemPresentation.foregroundOpacity(isEnabled: enabled)))
            .frame(width: 52)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityIdentifier(PhoneToolCatalog.accessibilityID(for: tool))
    }

    private var idleColor: Color {
        BottomMenuItemPresentation.foregroundColor(
            isSelected: false,
            whiteModeEnabled: palette.usesLightControlAppearance
        )
    }

    private func text(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

/// The Auto category keeps the Help tour's Auto Caption anchor the old tab had.
private struct PhoneDockTutorialAnchor: ViewModifier {
    let category: PhoneToolCategory

    func body(content: Content) -> some View {
        if category == .auto {
            content.helpCoreTutorialAnchor(.autoCaption)
        } else {
            content
        }
    }
}
