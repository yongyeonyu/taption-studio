import SwiftUI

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
    static let rowOuterHorizontalMargin: CGFloat = 8
    static let rowVerticalMargin: CGFloat = 4
    static let cardHorizontalPadding: CGFloat = 14
    static let cardVerticalPadding: CGFloat = 10
}

struct HomeRecentProjectsView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let entries: [RecentProjectEntry]
    let onOpenProject: (RecentProjectEntry) -> Void

    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let visibleEntries = Array(entries.prefix(5).enumerated())

        VStack(alignment: .leading, spacing: 8) {
            Text(appUILocalization.text(AppUIStrings.recentProjectsTitle))
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.88))
                .lineLimit(1)

            VStack(spacing: 6) {
                ForEach(visibleEntries, id: \.element.id) { index, entry in
                    HomeRecentProjectRow(
                        entry: entry,
                        isMostRecent: index == 0,
                        onOpenProject: onOpenProject
                    )
                    .accessibilityIdentifier("button.recent_project.\(index)")
                }
            }
        }
        .padding(12)
        .background(editorInterfaceSettings.palette.panelBackground.opacity(0.86))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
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
    static let thumbnailCornerRadius: CGFloat = 4
    static let cornerRadius: CGFloat = 6
}

private struct HomeRecentProjectRow: View {
    let entry: RecentProjectEntry
    let isMostRecent: Bool
    let onOpenProject: (RecentProjectEntry) -> Void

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

        Button {
            onOpenProject(entry)
        } label: {
            HStack(spacing: 10) {
                ProjectCardThumbnailView(
                    videoPath: resolved.videoPath,
                    photoLibraryIdentifier: resolved.photoLibraryIdentifier,
                    posterFrame: resolved.posterFrame,
                    posterImagePath: resolved.posterImagePath,
                    accent: palette.accentPrimary,
                    size: HomeRecentProjectRowMetrics.thumbnailSize,
                    cornerRadius: HomeRecentProjectRowMetrics.thumbnailCornerRadius,
                    placeholderFill: palette.surfaceRecessed,
                    borderColor: palette.border
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.primaryText.opacity(0.92))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    metadataLine(
                        title: AppUIStrings.projectBrowserSavedAtTitle,
                        value: resolved.savedAtDisplayText
                    )

                    metadataLine(
                        title: AppUIStrings.projectBrowserProjectLocationTitle,
                        value: resolved.locationText
                    )
                }

                Spacer(minLength: 6)
            }
            .padding(.horizontal, 10)
            .frame(height: HomeRecentProjectRowMetrics.height)
            .background(palette.toolbarBackground)
            .overlay(
                RoundedRectangle(cornerRadius: HomeRecentProjectRowMetrics.cornerRadius)
                    .stroke(
                        palette.accentPrimary.opacity(isMostRecent ? 0.55 : 0.22),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(
            ProjectCardPressedFeedbackButtonStyle(
                cornerRadius: HomeRecentProjectRowMetrics.cornerRadius,
                tint: palette.accentPrimary.opacity(isMostRecent ? 0.95 : 0.72),
                onPressStarted: {
                    projectOpenRowTouchDownHandler(entry, "home_recent")
                }
            )
        )
        .accessibilityLabel(AppUIStrings.openRecentProjectAccessibility(entry.displayName))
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
        .font(.system(size: 9, weight: .medium, design: .monospaced))
        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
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
        metadata = await Task.detached(priority: .utility) {
            HomeRecentProjectMetadataResolver.resolveMetadata(for: entry)
        }.value
    }
}

struct ProjectBrowserView: View {
    let entries: [RecentProjectEntry]
    let onOpenProject: (RecentProjectEntry) -> Void
    let onDeleteProject: (RecentProjectEntry) -> Void
    // Owner V1: card long-press context menu — rename / duplicate / delete.
    var onRenameProject: (RecentProjectEntry, String) -> Void = { _, _ in }
    var onDuplicateProject: (RecentProjectEntry) -> Void = { _ in }

    @Environment(\.projectOpenRowTouchDownHandler) private var projectOpenRowTouchDownHandler
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var renameEntry: RecentProjectEntry?
    @State private var renameText: String = ""

    private func applyRename() {
        let _ = logKeyboardLifecycleFunction()
        if let entry = renameEntry {
            let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, trimmed != entry.displayName {
                onRenameProject(entry, trimmed)
            }
        }
        renameEntry = nil
    }
    @State private var deleteConfirmationEntry: RecentProjectEntry?

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        VStack(alignment: .leading, spacing: 14) {
            header

            if entries.isEmpty {
                emptyState
            } else {
                entryList
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(editorInterfaceSettings.palette.popupBackground)
        .overlay(
            Rectangle()
                .stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet.project_browser")
        .alert(
            uiText(AppUIStrings.projectCardRenameAlertTitle),
            isPresented: Binding(
                get: { renameEntry != nil },
                set: { if !$0 { renameEntry = nil } }
            )
        ) {
            TextField(uiText(AppUIStrings.projectCardRenameAlertPlaceholder), text: $renameText)
                .accessibilityIdentifier("field.project.rename")
                // The software keyboard's return only dismisses an alert
                // TextField; without onSubmit the rename never ran (owner bug).
                .submitLabel(.done)
                .onSubmit(applyRename)
            Button(uiText(AppUIStrings.projectCardRenameConfirmTitle), action: applyRename)
            .accessibilityIdentifier("button.project.rename_confirm")
            Button(uiText(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                renameEntry = nil
            }
        }
        .confirmationDialog(
            uiText(AppUIStrings.projectCardDeleteConfirmTitle),
            isPresented: Binding(
                get: { deleteConfirmationEntry != nil },
                set: { if !$0 { deleteConfirmationEntry = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(uiText(AppUIStrings.projectBrowserDeleteTitle), role: .destructive) {
                if let entry = deleteConfirmationEntry {
                    onDeleteProject(entry)
                }
                deleteConfirmationEntry = nil
            }
            .accessibilityIdentifier("button.project.delete_confirm")
            Button(uiText(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                deleteConfirmationEntry = nil
            }
        } message: {
            Text(uiText(AppUIStrings.projectCardDeleteConfirmMessage))
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                .frame(width: 32, height: 32)

            Text(uiText(AppUIStrings.projectBrowserTitle))
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .lineLimit(1)

            Spacer(minLength: 8)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(uiText(AppUIStrings.projectBrowserEmptyTitle))
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Text(uiText(AppUIStrings.projectBrowserEmptyDetail))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(editorInterfaceSettings.palette.toolbarBackground)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var entryList: some View {
        List {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                Button {
                    onOpenProject(entry)
                } label: {
                    entryRowLabel(entry)
                }
                .buttonStyle(
                    ProjectCardPressedFeedbackButtonStyle(
                        cornerRadius: 8,
                        tint: editorInterfaceSettings.palette.accentPrimary,
                        onPressStarted: {
                            projectOpenRowTouchDownHandler(entry, "project_browser")
                        }
                    )
                )
                .accessibilityLabel(AppUIStrings.openManagedProjectAccessibility(entry.displayName))
                .accessibilityIdentifier("button.project_browser.\(index)")
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(
                    top: ProjectBrowserCardMetrics.rowVerticalMargin,
                    leading: ProjectBrowserCardMetrics.rowOuterHorizontalMargin,
                    bottom: ProjectBrowserCardMetrics.rowVerticalMargin,
                    trailing: ProjectBrowserCardMetrics.rowOuterHorizontalMargin
                ))
                .listRowSeparator(.hidden)
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        onDeleteProject(entry)
                    } label: {
                        Label(uiText(AppUIStrings.projectBrowserDeleteTitle), systemImage: "trash.fill")
                    }
                    .tint(.red)
                }
                .contextMenu {
                    Button {
                        renameText = entry.displayName
                        renameEntry = entry
                    } label: {
                        Label(uiText(AppUIStrings.projectCardRenameTitle), systemImage: "pencil")
                    }
                    .accessibilityIdentifier("menu.project.rename")
                    Button {
                        onDuplicateProject(entry)
                    } label: {
                        Label(uiText(AppUIStrings.projectCardDuplicateTitle), systemImage: "doc.on.doc")
                    }
                    .accessibilityIdentifier("menu.project.duplicate")
                    Divider()
                    Button(role: .destructive) {
                        deleteConfirmationEntry = entry
                    } label: {
                        Label(uiText(AppUIStrings.projectBrowserDeleteTitle), systemImage: "trash")
                    }
                    .accessibilityIdentifier("menu.project.delete")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(
            editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear)
        )
    }

    private func entryRowLabel(_ entry: RecentProjectEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ProjectCardThumbnailStripView(
                videoPath: entry.videoPath,
                photoLibraryIdentifier: entry.photoLibraryVideoIdentifier,
                accent: editorInterfaceSettings.palette.accentPrimary
            )

            Text(entry.displayName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)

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

            if let temporarySaveText = entry.lastTemporarySaveDisplayText {
                Text(AppUIStrings.recentProjectTemporarySaveDetail(temporarySaveText))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, ProjectBrowserCardMetrics.cardHorizontalPadding)
        .padding(.vertical, ProjectBrowserCardMetrics.cardVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(editorInterfaceSettings.palette.toolbarBackground)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.22), lineWidth: 1)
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
        .font(.system(size: 10, weight: .medium, design: .monospaced))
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

    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.05, blue: 0.07),
                    Color(red: 0.02, green: 0.02, blue: 0.03)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(AppUIStrings.editorTitle)
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.96))

                        Text(uiText(AppUIStrings.helpScreenSubtitle))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.64))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 12) {
                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openFilesMenuTitle),
                            systemImage: "folder.fill",
                            accent: Color(red: 0.06, green: 0.62, blue: 0.95),
                            action: onOpenFiles
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openVideoMenuTitle),
                            systemImage: "photo.on.rectangle.angled",
                            accent: Color(red: 0.08, green: 0.76, blue: 0.47),
                            action: onOpenVideo
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.openProjectMenuTitle),
                            systemImage: "doc.text.fill",
                            accent: Color(red: 0.72, green: 0.46, blue: 0.95),
                            action: onOpenProjectFile
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.helpMenuTitle),
                            systemImage: "questionmark.circle.fill",
                            accent: Color(red: 0.95, green: 0.58, blue: 0.18),
                            action: onHelp
                        )

                        compactHomeActionButton(
                            title: uiText(AppUIStrings.exitMenuTitle),
                            systemImage: "xmark.circle.fill",
                            accent: Color.white.opacity(0.72),
                            background: Color.white.opacity(0.05),
                            action: onExit
                        )
                    }

                    if !recentProjects.isEmpty {
                        HomeRecentProjectsView(
                            entries: recentProjects,
                            onOpenProject: onOpenProject
                        )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 24)
            }
        }
        .accessibilityIdentifier("view.compact_phone_home")
    }

    private func compactHomeActionButton(
        title: String,
        systemImage: String,
        accent: Color,
        background: Color = Color.white.opacity(0.05),
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 30, height: 30)

                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))

                Spacer(minLength: 10)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.36))
            }
            .padding(.horizontal, 16)
            .frame(height: 60)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(accent.opacity(0.5), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
