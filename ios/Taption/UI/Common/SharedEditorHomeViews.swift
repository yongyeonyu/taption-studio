import SwiftUI
import TaptionThemeKit

/// UXD015H-C2 copy. Keys are authored (English + Korean) in
/// `Language/screens/uxd_c2.json`; `english` is only the lookup fallback and
/// matches the authored `eng` text exactly.
private struct HomeCardCopy {
    let key: String
    let english: String

    static let compactHomeTitle = HomeCardCopy(key: "uxd.c2.home.title", english: "FINALiER")
    static let compactHomeSubtitle = HomeCardCopy(
        key: "uxd.c2.home.subtitle",
        english: "Open a video or a project to start captioning."
    )
    static let openRecentProjectLabel = HomeCardCopy(
        key: "uxd.c2.project.open_recent.label", english: "Open recent project: {name}"
    )
    static let openProjectLabel = HomeCardCopy(
        key: "uxd.c2.project.open.label", english: "Open project: {name}"
    )
    static let selectProjectLabel = HomeCardCopy(
        key: "uxd.c2.project.select.label", english: "Select project: {name}"
    )
    static let openProjectHint = HomeCardCopy(
        key: "uxd.c2.project.open.hint", english: "Opens this project in the editor."
    )
    static let openGroupHint = HomeCardCopy(
        key: "uxd.c2.project.group.hint",
        english: "Opens the group queue with all of its projects."
    )
    static let selectProjectHint = HomeCardCopy(
        key: "uxd.c2.project.select.hint", english: "Toggles whether this project is selected."
    )
    static let groupHelperLine = HomeCardCopy(
        key: "uxd.c2.project.group.helper", english: "Opens the group queue"
    )
}

private extension AppUILocalization {
    func copy(_ copy: HomeCardCopy, name: String? = nil) -> String {
        let value = text(key: copy.key, source: copy.english)
        guard let name else { return value }
        return value.replacingOccurrences(of: "{name}", with: name)
    }
}

/// S2 section-title size (shared section token).
private enum HomeSectionTitleTypography {
    static let size = TaptionTypographyMetrics.sectionTitleFontSize
}

private struct ProjectKindBadge: View {
    let isGroup: Bool
    var accent: Color? = nil
    @Environment(\.appUILocalization) private var localization
    @Environment(\.editorInterfaceSettings) private var settings

    private var resolvedAccent: Color {
        accent ?? (isGroup ? settings.palette.recentProjectGroupIcon : settings.palette.accentPrimary)
    }

    var body: some View {
        Label(localization.text(isGroup ? AppUIStrings.groupProjectTypeTitle : AppUIStrings.individualProjectTypeTitle),
              systemImage: isGroup ? "rectangle.stack" : "doc")
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
            .foregroundStyle(resolvedAccent)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, TaptionDesignMetrics.microSpacing)
            .padding(.vertical, TaptionDesignMetrics.microSpacing / 2)
            .background(settings.palette.cardBackground)
            .overlay(
                RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius)
                    .strokeBorder(resolvedAccent.opacity(0.45), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius))
            .accessibilityIdentifier("label.project_kind.\(isGroup ? "group" : "individual")")
    }
}

private struct ProjectOpenRowTouchDownHandlerKey: EnvironmentKey {
    static let defaultValue: (RecentProjectEntry, String) -> Void = { _, _ in }
}

extension EnvironmentValues {
    var projectOpenRowTouchDownHandler: (RecentProjectEntry, String) -> Void {
        get { self[ProjectOpenRowTouchDownHandlerKey.self] }
        set { self[ProjectOpenRowTouchDownHandlerKey.self] = newValue }
    }
}

/// Owner (07-29) task 2: the project browser card ran flush to the list's
/// horizontal bounds (`listRowInsets` leading/trailing 0), so the thumbnail
/// strip and the project title were clipped against the sheet edge on both
/// iPad and iPhone. The card now keeps a symmetric outer margin, and the card
/// body keeps a slightly wider inner inset, while the title's existing
/// middle-truncation continues to handle names that are still too long.
nonisolated enum ProjectBrowserCardMetrics {
    static let rowOuterHorizontalMargin: CGFloat = TaptionDesignMetrics.compactSpacing
    static let rowVerticalMargin: CGFloat = TaptionDesignMetrics.microSpacing
    static let cardHorizontalPadding: CGFloat = TaptionDesignMetrics.standardSpacing
    static let cardVerticalPadding: CGFloat = TaptionDesignMetrics.standardSpacing
}

/// Owner (2026-08-05, 최근 프로젝트 카드 너비 확대): the Home recents card was
/// capped at 390 pt, which on an iPad truncated most project names into the
/// middle-ellipsis while the canvas to its right stayed empty. Only the CAP
/// moves (390 -> 520, +33%). The container fraction is deliberately unchanged,
/// so the card still can never occupy more than 46% of the editor canvas and
/// the right-hand pane keeps exactly the clearance it shipped with: every
/// width where the old rule was already fraction-bound (iPhone, 11-inch
/// portrait) renders an identical card.
///
/// `EditorCanvasView` mounts the card with this width; the row layout inside
/// (thumbnail box, spacing, insets) is untouched, so the extra width goes to
/// the project name and its two metadata lines.
nonisolated enum HomeRecentProjectsCardMetrics {
    static let maximumWidth: CGFloat = 520
    static let containerWidthFraction: CGFloat = 0.46
    static let leadingInset: CGFloat = 18

    /// Total mounted width (the leading inset is inside this box).
    static func width(forContainerWidth containerWidth: CGFloat) -> CGFloat {
        min(maximumWidth, max(0, containerWidth) * containerWidthFraction)
    }
}

struct HomeRecentProjectsView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let entries: [RecentProjectEntry]
    /// Which rendered row carries the gold highlight. Defaults to the most
    /// recent row, which is exactly the shipped appearance; the touch widget
    /// moves it on the Home state (`HomeRecentProjectTrackpadRoutingPolicy`).
    var highlightedIndex: Int = 0
    let onOpenProject: (RecentProjectEntry) -> Void
    let onRemoveMediaSession: (RecentProjectEntry) -> Void

    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        // The rendered window IS the reachable highlight range, so the
        // highlighted row is always on screen without this card scrolling.
        let visibleEntries = Array(
            entries
                .prefix(HomeRecentProjectTrackpadRoutingPolicy.visibleEntryLimit)
                .enumerated()
        )

        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Text(appUILocalization.text(AppUIStrings.recentProjectsTitle))
                .font(.system(
                    size: HomeSectionTitleTypography.size,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .lineLimit(1)

            VStack(spacing: TaptionDesignMetrics.compactSpacing) {
                ForEach(visibleEntries, id: \.element.id) { index, entry in
                    HomeRecentProjectRow(
                        entry: entry,
                        isHighlighted: index == highlightedIndex,
                        onOpenProject: onOpenProject,
                        onRemoveMediaSession: onRemoveMediaSession
                    )
                    .accessibilityIdentifier("button.recent_project.\(index)")
                    .helpCoreTutorialAnchor(HelpExampleProjectLocation.isExample(path: entry.path) ? .recentExample : nil)
                }
            }
        }
        .padding(TaptionDesignMetrics.standardSpacing)
        .background(editorInterfaceSettings.palette.panelBackground.opacity(0.92))
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
        )
        .shadow(
            color: editorInterfaceSettings.palette.floatingCardShadow,
            radius: TaptionDesignMetrics.cardShadowRadius,
            y: TaptionDesignMetrics.cardShadowOffsetY
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.recent_projects")
    }
}

/// Owner (07-29): a Home recent-project row carries exactly four things — the
/// edit-point thumbnail, the project name, the last save timestamp and the save
/// location. The clock glyph, the folder-stem line, the temporary-save line and
/// the trailing `chevron.right` disclosure ("`>`", which never meant anything on
/// a row that is itself the button) are gone.
nonisolated enum HomeRecentProjectRowMetrics {
    /// Fixed row height: the row must not resize when the async metadata or the
    /// decoded poster lands, so the placeholder and the resolved state occupy
    /// the same box.
    static let height: CGFloat = 62
    static let thumbnailSize = CGSize(width: 66, height: 38)
    static let thumbnailCornerRadius: CGFloat = TaptionDesignMetrics.controlCornerRadius
    static let cornerRadius: CGFloat = TaptionDesignMetrics.cardCornerRadius
}

private struct HomeRecentProjectRow: View {
    let entry: RecentProjectEntry
    /// The gold-bordered selected row. Shipped default is the most recent row;
    /// the touch widget can move it on the Home state.
    let isHighlighted: Bool
    let onOpenProject: (RecentProjectEntry) -> Void
    let onRemoveMediaSession: (RecentProjectEntry) -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.projectOpenRowTouchDownHandler) private var projectOpenRowTouchDownHandler

    /// Starts as the disk-free placeholder so the first paint costs nothing;
    /// `.task` refines it from a background task.
    @State private var metadata: HomeRecentProjectRowMetadata?

    private var resolvedMetadata: HomeRecentProjectRowMetadata {
        metadata ?? HomeRecentProjectMetadataResolver.placeholder(for: entry)
    }

    var body: some View {
        let palette = editorInterfaceSettings.palette
        let resolved = resolvedMetadata
        let projectAccent = entry.isGroupProject ? palette.recentProjectGroupIcon : palette.mutedText

        Button {
            onOpenProject(entry)
        } label: {
            HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                ProjectCardThumbnailView(
                    videoPath: resolved.videoPath,
                    photoLibraryIdentifier: resolved.photoLibraryIdentifier,
                    posterFrame: resolved.posterFrame,
                    posterImagePath: resolved.posterImagePath,
                    accent: projectAccent,
                    placeholderSystemName: entry.isGroupProject ? "rectangle.stack.fill" : "doc.text.fill",
                    size: HomeRecentProjectRowMetrics.thumbnailSize,
                    cornerRadius: HomeRecentProjectRowMetrics.thumbnailCornerRadius,
                    placeholderFill: palette.surfaceRecessed,
                    borderColor: palette.border
                )

                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        Text(entry.displayName)
                            .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ProjectKindBadge(isGroup: entry.isGroupProject, accent: projectAccent)
                    }

                    metadataLine(
                        title: AppUIStrings.projectBrowserSavedAtTitle,
                        value: resolved.savedAtDisplayText
                    )

                    if entry.isCollectionEntry {
                        // The fixed 62 pt row has room for the name and two
                        // lines; a group opens its queue, not an editor, so the
                        // second line says that instead of the package path.
                        Text(appUILocalization.copy(.groupHelperLine))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(palette.recentProjectGroupIcon)
                            .lineLimit(1)
                            .accessibilityIdentifier("text.recent_project.group_helper")
                    } else {
                        metadataLine(
                            title: AppUIStrings.projectBrowserProjectLocationTitle,
                            value: resolved.locationText
                        )
                    }
                }

                Spacer(minLength: TaptionDesignMetrics.compactSpacing)
            }
            .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .frame(height: HomeRecentProjectRowMetrics.height)
            .background(isHighlighted ? palette.selectedControlFill : Color.clear)
            .background(palette.cardBackground)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: HomeRecentProjectRowMetrics.cornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: HomeRecentProjectRowMetrics.cornerRadius,
                    style: .continuous
                )
                    .strokeBorder(
                        isHighlighted ? palette.accentPrimaryBorder : palette.cardBorder,
                        lineWidth: isHighlighted ? 2 : 1
                    )
            )
            .shadow(
                color: palette.floatingCardShadow,
                radius: TaptionDesignMetrics.cardShadowRadius,
                y: TaptionDesignMetrics.cardShadowOffsetY
            )
        }
        .buttonStyle(
            ProjectCardPressedFeedbackButtonStyle(
                cornerRadius: HomeRecentProjectRowMetrics.cornerRadius,
                tint: palette.accentPrimary.opacity(isHighlighted ? 0.95 : 0.72),
                onPressStarted: {
                    projectOpenRowTouchDownHandler(entry, "home_recent")
                }
            )
        )
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityLabel(appUILocalization.copy(.openRecentProjectLabel, name: entry.displayName))
        .accessibilityHint(appUILocalization.copy(entry.isCollectionEntry ? .openGroupHint : .openProjectHint))
        .taptionContextMenu(
            title: entry.displayName,
            systemImage: "doc",
            isEnabled: entry.sourceKind == .mediaSession
        ) {
            if entry.sourceKind == .mediaSession {
                Button(role: .destructive) { onRemoveMediaSession(entry) } label: {
                    Label(appUILocalization.text(AppUIStrings.recentProjectRemoveFromHistoryTitle), systemImage: "xmark.circle")
                }
                .accessibilityIdentifier("menu.recent_project.remove")
            }
        }
        .task(id: HomeRecentProjectMetadataResolver.cacheKey(for: entry)) {
            await loadMetadata()
        }
        // Owner (build 670): a poster committed on editor exit / app background
        // lands moments AFTER Home is already on screen, and the recent entry's
        // id (the metadata cache key) does not change without a save — so an
        // already-resolved row must be nudged to re-read the poster from disk.
        .onReceive(
            NotificationCenter.default.publisher(
                for: HomeProjectPosterStore.posterUpdatedNotification
            )
        ) { notification in
            let updatedPath = notification.userInfo?[
                HomeProjectPosterStore.projectPathUserInfoKey
            ] as? String
            guard updatedPath == entry.path else { return }
            Task { await loadMetadata(bypassCache: true) }
        }
    }

    private func metadataLine(title: String, value: String) -> some View {
        Text(
            appUILocalization.text(
                AppUIStrings.projectBrowserMetadataTemplate,
                replacements: [
                    "{value1}": appUILocalization.text(title),
                    "{value2}": value
                ]
            )
        )
        .font(.system(
            size: TaptionTypographyMetrics.metadataFontSize,
            weight: .regular
        ))
        .foregroundStyle(isHighlighted ? editorInterfaceSettings.palette.secondaryText : editorInterfaceSettings.palette.mutedText)
        .lineLimit(1)
        .truncationMode(.middle)
    }

    /// Cache peek stays on the main actor (no I/O); the sidecar read and the
    /// project-file stat run on a detached background task so the Home screen's
    /// main thread never blocks on disk for these rows.
    private func loadMetadata(bypassCache: Bool = false) async {
        if !bypassCache,
           let cached = HomeRecentProjectMetadataResolver.cachedMetadata(for: entry) {
            metadata = cached
            return
        }
        let entry = entry
        let cacheGeneration = HomeRecentProjectMetadataResolver.cacheGeneration(for: entry)
        metadata = await Task.detached(priority: .utility) {
            HomeRecentProjectMetadataResolver.resolveMetadata(
                for: entry,
                cacheGeneration: cacheGeneration
            )
        }.value
    }
}

struct ProjectBrowserView: View {
    let entries: [RecentProjectEntry]
    let onOpenProject: (RecentProjectEntry) -> Void
    let onOpenProjectFromFiles: () -> Void
    /// The empty state's one way in: the sample tutorial (HLPLND1103).
    var onStartTutorial: (() -> Void)? = nil
    let onDeleteProject: (RecentProjectEntry, ProjectOperationTrace) -> Void
    var onDeleteProjects: ([RecentProjectEntry], ProjectOperationTrace) -> Void = { _, _ in }
    var isDeletingProjects = false
    // Owner V1: card long-press context menu — rename / duplicate / delete.
    var onEditProject: (RecentProjectEntry, String, String) -> Void = { _, _, _ in }
    var onDuplicateProject: (RecentProjectEntry) -> Void = { _ in }

    @Environment(\.projectOpenRowTouchDownHandler) private var projectOpenRowTouchDownHandler
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var editEntry: RecentProjectEntry?
    @State private var editTitle = ""
    @State private var editMemo = ""

    private func applyEdit() {
        let _ = logKeyboardLifecycleFunction()
        if let entry = editEntry {
            let trimmed = editTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            onEditProject(entry, trimmed, String(editMemo.prefix(500)))
        }
        editEntry = nil
    }
    @State private var pendingDeletionTrace: ProjectOperationTrace?
    @State private var pendingDeletionEntries: [RecentProjectEntry] = []
    @State private var isSelectingProjects = false
    @State private var selectedProjectIDs: Set<String> = []

    private func beginDeletion(_ targets: [RecentProjectEntry], source: String) {
        let trace = ProjectOperationTrace("project_delete", fields: [
            "source": .string(source), "requested_count": .int(targets.count),
            "group_count": .int(targets.filter(\.isGroupProject).count)
        ])
        trace.log("confirmation", "requested")
        pendingDeletionTrace = trace
        pendingDeletionEntries = targets
    }

    private func cancelDeletion() {
        pendingDeletionTrace?.log("confirmation", "cancelled")
        pendingDeletionTrace = nil
        pendingDeletionEntries = []
    }

    private var selectedEntries: [RecentProjectEntry] {
        ProjectBrowserSelectionPolicy.deletionEntries(entries.filter { selectedProjectIDs.contains($0.id) })
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            header

            if isSelectingProjects { selectionCommands }

            VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                Text(uiText(AppUIStrings.projectBrowserSupportedFormatsDetail))
                    .taptionPopupTextStyle(
                        .metadata,
                        palette: editorInterfaceSettings.palette
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("text.project_browser.supported_formats")

                TaptionPopupCommandRow(
                    title: uiText(AppUIStrings.projectBrowserImportTitle),
                    systemImage: "folder",
                    action: onOpenProjectFromFiles
                )
                .accessibilityIdentifier("button.project_browser.open_files")
                .disabled(isSelectingProjects || isDeletingProjects)
            }

            if entries.isEmpty {
                emptyState
            } else {
                entryList
            }
        }
        .padding(TaptionDesignMetrics.roomySpacing)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet.project_browser")
        .disabled(isDeletingProjects)
        .onChange(of: entries.map(\.id)) { _, ids in
            selectedProjectIDs.formIntersection(ids)
            if ids.isEmpty { isSelectingProjects = false }
        }
        .overlay { projectEditorOverlay }
        .taptionConfirmationMenu(
            uiText(pendingDeletionEntries.count > 1
                ? AppUIStrings.projectsDeleteConfirmTitle(count: pendingDeletionEntries.count)
                : AppUIStrings.projectCardDeleteConfirmTitle),
            isPresented: Binding(
                get: { !pendingDeletionEntries.isEmpty },
                set: { if !$0 { cancelDeletion() } }
            ),
            titleVisibility: .visible,
            identifier: "project_delete_confirmation"
        ) {
            Button(uiText(AppUIStrings.projectBrowserDeleteTitle), role: .destructive) {
                guard let trace = pendingDeletionTrace else { return }
                let targets = pendingDeletionEntries
                trace.log("confirmation", "confirmed", fields: ["requested_count": .int(targets.count)])
                // Consume before the presentation binding is cleared on close.
                pendingDeletionTrace = nil
                pendingDeletionEntries = []
                if isSelectingProjects {
                    onDeleteProjects(targets, trace)
                } else if let entry = targets.first {
                    onDeleteProject(entry, trace)
                }
            }
            .accessibilityIdentifier("button.project.delete_confirm")
            Button(uiText(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                cancelDeletion()
            }
            .accessibilityIdentifier("button.project.delete_cancel")
        } message: {
            Text(uiText(AppUIStrings.projectCardDeleteConfirmMessage))
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: TaptionDesignMetrics.standardSpacing) {
            Image(systemName: "folder.fill")
                .font(.system(
                    size: TaptionTypographyMetrics.standardIconSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                .frame(width: 32, height: 32)

            Text(uiText(AppUIStrings.projectMenuOpen))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .lineLimit(1)

            Spacer(minLength: TaptionDesignMetrics.compactSpacing)

            if !entries.isEmpty {
                Button {
                    isSelectingProjects.toggle()
                    selectedProjectIDs = []
                } label: {
                    Text(uiText(isSelectingProjects ? AppUIStrings.projectSelectionDoneTitle
                        : AppUIStrings.projectSelectionTitle))
                        .font(.system(size: TaptionTypographyMetrics.buttonFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                }
                .accessibilityIdentifier("button.project_browser.select")
            }
        }
    }

    private var selectionCommands: some View {
        HStack {
            Button {
                selectedProjectIDs = selectedProjectIDs.count == entries.count ? [] : Set(entries.map(\.id))
            } label: {
                Text(uiText(selectedProjectIDs.count == entries.count
                    ? AppUIStrings.projectDeselectAllTitle : AppUIStrings.projectSelectAllTitle))
                    .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            }
            .accessibilityIdentifier("button.project_browser.select_all")
            Spacer()
            Button(role: .destructive) { beginDeletion(selectedEntries, source: "selection") } label: {
                Label(uiText(AppUIStrings.projectsDeleteSelectedTitle(count: selectedEntries.count)), systemImage: "trash")
                    .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                    .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            }
            .disabled(selectedEntries.isEmpty)
            .accessibilityIdentifier("button.project_browser.delete_selected")
        }
        .font(.system(size: TaptionTypographyMetrics.buttonFontSize, weight: .semibold))
        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            emptyStateMessage
            if let onStartTutorial {
                TaptionPopupCommandRow(
                    title: appUILocalization.text(key: "help.practice.start", source: ""),
                    systemImage: "hand.draw",
                    action: onStartTutorial
                )
                .accessibilityIdentifier("button.project_browser.start_tutorial")
                .disabled(isSelectingProjects || isDeletingProjects)
            }
        }
    }

    private var emptyStateMessage: some View {
        HStack(alignment: .center, spacing: TaptionDesignMetrics.standardSpacing) {
            Image(systemName: "tray")
                .font(.system(
                    size: TaptionTypographyMetrics.standardIconSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                Text(uiText(AppUIStrings.projectBrowserEmptyTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.panelTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(uiText(AppUIStrings.projectBrowserEmptyDetail))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        // UXD015H P6: the empty state sits in the sheet's own content column.
        // The former 16 pt card inset plus tinted tile pushed it ~24 pt right of
        // the title and made the icon read as a button.
        .padding(.vertical, TaptionDesignMetrics.standardSpacing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("panel.project_browser.empty_state")
    }

    private var entryList: some View {
        List {
            ForEach([true, false], id: \.self) { isGroup in
                let sectionEntries = Array(entries.enumerated()).filter { $0.element.isGroupProject == isGroup }
                if !sectionEntries.isEmpty {
                    Section {
                        ForEach(sectionEntries, id: \.element.id) { index, entry in
                            projectEntryButton(entry, index: index)
                        }
                    } header: {
                        Text(uiText(isGroup ? AppUIStrings.groupProjectsTitle : AppUIStrings.individualProjectsTitle))
                            .font(.system(size: HomeSectionTitleTypography.size, weight: .semibold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(
            editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
        )
    }

    private func projectEntryButton(_ entry: RecentProjectEntry, index: Int) -> some View {
        Button {
            if isSelectingProjects {
                if !selectedProjectIDs.insert(entry.id).inserted { selectedProjectIDs.remove(entry.id) }
            } else {
                onOpenProject(entry)
            }
        } label: {
            HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                if isSelectingProjects {
                    Image(systemName: selectedProjectIDs.contains(entry.id) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                        .font(.system(size: TaptionTypographyMetrics.standardIconSize))
                        .frame(minWidth: TaptionControlMetrics.minimumTouchTargetHeight)
                }
                entryRowLabel(entry)
            }
        }
        .buttonStyle(ProjectCardPressedFeedbackButtonStyle(
            cornerRadius: TaptionDesignMetrics.cardCornerRadius,
            tint: editorInterfaceSettings.palette.accentPrimary,
            onPressStarted: {
                if !isSelectingProjects { projectOpenRowTouchDownHandler(entry, "project_browser") }
            }
        ))
        .accessibilityLabel(isSelectingProjects
            ? appUILocalization.copy(.selectProjectLabel, name: entry.displayName)
            : appUILocalization.copy(.openProjectLabel, name: entry.displayName))
        .accessibilityHint(appUILocalization.copy(
            isSelectingProjects ? .selectProjectHint
                : (entry.isCollectionEntry ? .openGroupHint : .openProjectHint)
        ))
        .accessibilityAddTraits(selectedProjectIDs.contains(entry.id) ? .isSelected : [])
        .accessibilityIdentifier("button.project_browser.\(index)")
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(
            top: ProjectBrowserCardMetrics.rowVerticalMargin,
            leading: ProjectBrowserCardMetrics.rowOuterHorizontalMargin,
            bottom: ProjectBrowserCardMetrics.rowVerticalMargin,
            trailing: ProjectBrowserCardMetrics.rowOuterHorizontalMargin
        ))
        .listRowSeparator(.hidden)
        // UXD015H C5: the destructive action sits on the trailing edge (the
        // platform convention); the non-destructive edit is on the leading edge.
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if !isSelectingProjects && !entry.isCollectionEntry {
                Button { beginEditing(entry) } label: {
                    Label(uiText(AppUIStrings.projectCardEditTitle), systemImage: "pencil")
                }
                .tint(editorInterfaceSettings.palette.accentPrimary)
                .accessibilityIdentifier("button.project.edit")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isSelectingProjects {
                Button(role: .destructive) { beginDeletion([entry], source: "swipe") } label: {
                    Label(uiText(AppUIStrings.projectBrowserDeleteTitle), systemImage: "trash.fill")
                }
                .tint(editorInterfaceSettings.palette.destructiveAccent)
                .accessibilityIdentifier("button.project.delete")
            }
        }
        .taptionContextMenu(
            title: entry.displayName,
            systemImage: "folder",
            isEnabled: !isSelectingProjects,
            identifier: "project_actions"
        ) {
            if !isSelectingProjects {
            if !entry.isCollectionEntry {
                Button { beginEditing(entry) } label: {
                    Label(uiText(AppUIStrings.projectCardEditTitle), systemImage: "pencil")
                }
                .accessibilityIdentifier("menu.project.edit")
                Button { onDuplicateProject(entry) } label: {
                    Label(uiText(AppUIStrings.projectCardDuplicateTitle), systemImage: "doc.on.doc")
                }
                .accessibilityIdentifier("menu.project.duplicate")
                Divider()
            }
            Button(role: .destructive) { beginDeletion([entry], source: "context_menu") } label: {
                Label(uiText(AppUIStrings.projectBrowserDeleteTitle), systemImage: "trash")
            }
            .accessibilityIdentifier("menu.project.delete")
            }
        }
    }

    private func entryRowLabel(_ entry: RecentProjectEntry) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            ProjectCardThumbnailStripView(
                videoPath: entry.videoPath,
                photoLibraryIdentifier: entry.photoLibraryVideoIdentifier,
                accent: editorInterfaceSettings.palette.accentPrimary
            )

            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                Text(entry.displayName)
                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ProjectKindBadge(isGroup: entry.isGroupProject)
            }

            if entry.isCollectionEntry {
                Text(appUILocalization.copy(.groupHelperLine))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.recentProjectGroupIcon)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.project_browser.group_helper")
            }

            metadataLine(
                title: AppUIStrings.projectBrowserSavedAtTitle,
                value: entry.lastSavedDisplayText
            )
            metadataLine(
                title: AppUIStrings.projectBrowserProjectLocationTitle,
                value: entry.path
            )
            metadataLine(
                title: AppUIStrings.projectBrowserVideoLocationTitle,
                value: videoLocationText(for: entry)
            )

            if let memo = entry.memo, !memo.isEmpty {
                Text(memo)
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(
                        "\(uiText(AppUIStrings.projectCardMemoTitle)): \(memo)"
                    )
            }

            if let temporarySaveText = entry.lastTemporarySaveDisplayText {
                Text(AppUIStrings.recentProjectTemporarySaveDetail(temporarySaveText))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, ProjectBrowserCardMetrics.cardHorizontalPadding)
        .padding(.vertical, ProjectBrowserCardMetrics.cardVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(editorInterfaceSettings.palette.cardBackground)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
                .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
        )
        .shadow(
            color: editorInterfaceSettings.palette.floatingCardShadow,
            radius: TaptionDesignMetrics.cardShadowRadius,
            y: TaptionDesignMetrics.cardShadowOffsetY
        )
    }

    private func metadataLine(title: String, value: String) -> some View {
        Text(
            appUILocalization.text(
                AppUIStrings.projectBrowserMetadataTemplate,
                replacements: [
                    "{value1}": uiText(title),
                    "{value2}": value
                ]
            )
        )
        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
        .font(.system(
            size: TaptionTypographyMetrics.metadataFontSize,
            weight: .regular
        ))
        .lineLimit(1)
        .truncationMode(.middle)
    }

    private func videoLocationText(for entry: RecentProjectEntry) -> String {
        if let videoPath = entry.videoPath, !videoPath.isEmpty {
            return videoPath
        }
        if entry.photoLibraryVideoIdentifier?.isEmpty == false {
            return uiText(AppUIStrings.projectBrowserPhotosLocation)
        }
        return uiText(AppUIStrings.projectBrowserUnavailableLocation)
    }

    private func beginEditing(_ entry: RecentProjectEntry) {
        editTitle = entry.displayName
        editMemo = entry.memo ?? ""
        editEntry = entry
    }

    private var isEditTitleEmpty: Bool {
        editTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var projectEditorOverlay: some View {
        if editEntry != nil {
            ZStack {
                editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()
                    .onTapGesture { editEntry = nil }

                VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                    Text(uiText(AppUIStrings.projectCardEditTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    TextField(
                        uiText(AppUIStrings.projectCardRenameAlertPlaceholder),
                        text: $editTitle
                    )
                    .textFieldStyle(.plain)
                    .font(TaptionPopupTextRole.body.font)
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .taptionTextFieldChrome(palette: editorInterfaceSettings.palette)
                    .accessibilityIdentifier("field.project.title")
                    Text(uiText(AppUIStrings.projectCardMemoTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.panelTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    TextEditor(text: $editMemo)
                        .frame(height: 120)
                        .scrollContentBackground(.hidden)
                        .padding(TaptionDesignMetrics.compactSpacing)
                        .font(TaptionPopupTextRole.body.font)
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .background(editorInterfaceSettings.palette.controlIslandBackground)
                        .taptionSoftControlChrome(
                            border: editorInterfaceSettings.palette.chromeOutline(0.16)
                        )
                        .onChange(of: editMemo) { _, value in
                            if value.count > 500 { editMemo = String(value.prefix(500)) }
                        }
                        .accessibilityIdentifier("field.project.memo")
                    HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                        Spacer()
                        SettingsPopupFooterActionButton(
                            title: uiText(AppUIStrings.subtitleStyleCancelTitle),
                            accessibilityID: "button.project.edit_cancel",
                            isProminent: false
                        ) {
                            editEntry = nil
                        }
                        SettingsPopupFooterActionButton(
                            title: uiText(AppUIStrings.settingsSaveTitle),
                            accessibilityID: "button.project.edit_save",
                            isProminent: true,
                            action: applyEdit
                        )
                        .disabled(isEditTitleEmpty)
                        .taptionDisabledAppearance(isEditTitleEmpty)
                    }
                }
                .padding(TaptionPopupMetrics.contentPadding)
                .frame(maxWidth: TaptionPopupMetrics.standardCardWidth)
                .padding(.horizontal, TaptionPopupMetrics.contentPadding)
                .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                .onTapGesture {}
            }
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

private struct ProjectCardPressedFeedbackButtonStyle: ButtonStyle {
    let cornerRadius: CGFloat
    let tint: Color
    let onPressStarted: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.12 : 0))
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(tint.opacity(configuration.isPressed ? 0.45 : 0), lineWidth: 1)
            }
            .onChange(of: configuration.isPressed) { _, isPressed in
                if isPressed {
                    onPressStarted()
                }
            }
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct CompactPhoneHomeView: View {
    let recentProjects: [RecentProjectEntry]
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    let onHelp: () -> Void
    let onExit: () -> Void
    let onOpenProject: (RecentProjectEntry) -> Void
    let onRemoveMediaSession: (RecentProjectEntry) -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            editorInterfaceSettings.palette.appBackground
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardPadding) {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                        Text(appUILocalization.copy(.compactHomeTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.screenTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                        Text(appUILocalization.copy(.compactHomeSubtitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .regular
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: TaptionDesignMetrics.standardSpacing) {
                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openFilesMenuTitle),
                            systemImage: "folder.fill",
                            accent: editorInterfaceSettings.palette.infoAccentColor,
                            action: onOpenFiles
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openVideoMenuTitle),
                            systemImage: "photo.on.rectangle.angled",
                            accent: editorInterfaceSettings.palette.accentSecondary,
                            action: onOpenVideo
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openProjectMenuTitle),
                            systemImage: "doc.text.fill",
                            accent: editorInterfaceSettings.palette.accentPrimary,
                            action: onOpenProjectFile
                        )
                        .helpCoreTutorialAnchor(.openProject)

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.helpMenuTitle),
                            systemImage: "questionmark.circle.fill",
                            accent: editorInterfaceSettings.palette.accentWarning,
                            action: onHelp
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.exitMenuTitle),
                            systemImage: "xmark.circle.fill",
                            accent: editorInterfaceSettings.palette.secondaryText,
                            showsDisclosure: false,
                            action: onExit
                        )
                    }

                    if !recentProjects.isEmpty {
                        HomeRecentProjectsView(
                            entries: recentProjects,
                            onOpenProject: onOpenProject,
                            onRemoveMediaSession: onRemoveMediaSession
                        )
                    }
                }
                .padding(.horizontal, TaptionDesignMetrics.standardPadding)
                .padding(.vertical, TaptionDesignMetrics.largeSpacing)
            }
        }
        .accessibilityIdentifier("view.compact_phone_home")
    }

    private func compactHomeActionButton(
        title: String,
        systemImage: String,
        accent: Color,
        background: Color? = nil,
        showsDisclosure: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: TaptionDesignMetrics.standardSpacing) {
                Image(systemName: systemImage)
                    .font(.system(
                        size: TaptionTypographyMetrics.standardIconSize,
                        weight: .medium
                    ))
                    .foregroundStyle(accent)
                    .frame(width: 32, height: 32)

                Text(title)
                    .font(.system(
                        size: TaptionTypographyMetrics.bodyFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                Spacer(minLength: TaptionDesignMetrics.compactSpacing)

                // Navigation rows end in a chevron; an immediate action (Exit)
                // does not, so the two never look alike.
                if showsDisclosure {
                    Image(systemName: "chevron.right")
                        .font(.system(
                            size: TaptionTypographyMetrics.standardIconSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, TaptionDesignMetrics.standardPadding)
            .frame(height: 60)
            .background(background ?? editorInterfaceSettings.palette.cardBackground)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
                    .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
            )
            .shadow(
                color: editorInterfaceSettings.palette.floatingCardShadow,
                radius: TaptionDesignMetrics.cardShadowRadius,
                y: TaptionDesignMetrics.cardShadowOffsetY
            )
        }
        .buttonStyle(.plain)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
