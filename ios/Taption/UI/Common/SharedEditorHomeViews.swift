import SwiftUI

struct HomeRecentProjectsView: View {
    let entries: [RecentProjectEntry]
    let onOpenProject: (RecentProjectEntry) -> Void

    var body: some View {
        let visibleEntries = Array(entries.prefix(5).enumerated())

        VStack(alignment: .leading, spacing: 8) {
            Text(AppUIStrings.recentProjectsTitle)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.88))
                .lineLimit(1)

            VStack(spacing: 6) {
                ForEach(visibleEntries, id: \.element.id) { index, entry in
                    Button {
                        onOpenProject(entry)
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.cyan.opacity(0.92))
                                .frame(width: 20, height: 20)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.displayName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.92))
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Text(entry.folderDisplayName)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.48))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer(minLength: 6)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.white.opacity(0.42))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 44)
                        .background(Color.white.opacity(0.045))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.cyan.opacity(index == 0 ? 0.55 : 0.22), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppUIStrings.openRecentProjectAccessibility(entry.displayName))
                    .accessibilityIdentifier("button.recent_project.\(index)")
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.86))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.16), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.recent_projects")
    }
}

struct ProjectBrowserView: View {
    let entries: [RecentProjectEntry]
    let onOpenProject: (RecentProjectEntry) -> Void
    let onDeleteProject: (RecentProjectEntry) -> Void
    let onImportProjectFile: () -> Void
    let onDismiss: () -> Void
    @State private var metadataByEntryID: [String: ProjectBrowserEntryMetadata] = [:]

    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(AppUIStrings.projectBrowserEmptyTitle)
                                .font(.headline)
                            Text(AppUIStrings.projectBrowserEmptyDetail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                    }
                } else {
                    Section {
                        ForEach(entries) { entry in
                            let metadata = metadataByEntryID[entry.id] ?? ProjectBrowserEntryMetadataResolver.fallback(for: entry)
                            Button {
                                onOpenProject(entry)
                            } label: {
                                ProjectBrowserRowView(entry: entry, metadata: metadata)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(AppUIStrings.openManagedProjectAccessibility(entry.displayName))
                            .accessibilityHint("\(metadata.updatedAtText), \(metadata.videoInfoText), \(metadata.subtitleInfoText)")
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    onDeleteProject(entry)
                                } label: {
                                    Label(AppUIStrings.projectBrowserDeleteTitle, systemImage: "trash")
                                }
                                .accessibilityIdentifier("button.project_browser.delete")
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    onDeleteProject(entry)
                                } label: {
                                    Label(AppUIStrings.projectBrowserDeleteTitle, systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(AppUIStrings.projectBrowserTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AppUIStrings.subtitleStyleCancelTitle, action: onDismiss)
                }

                ToolbarItem(placement: .primaryAction) {
                    Button(AppUIStrings.projectBrowserImportTitle, action: onImportProjectFile)
                }
            }
        }
        .accessibilityIdentifier("sheet.project_browser")
        .task(id: entries.map(\.id)) {
            await refreshMetadata(for: entries)
        }
    }

    @MainActor
    private func refreshMetadata(for entries: [RecentProjectEntry]) async {
        let resolvedMetadata = await Task.detached(priority: .userInitiated) {
            Dictionary(
                entries.map { entry in
                    (entry.id, ProjectBrowserEntryMetadataResolver.resolve(for: entry))
                },
                uniquingKeysWith: { first, _ in first }
            )
        }.value
        metadataByEntryID = resolvedMetadata
    }
}

private struct ProjectBrowserRowView: View {
    let entry: RecentProjectEntry
    let metadata: ProjectBrowserEntryMetadata

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "doc.text.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 5) {
                Text(entry.displayName)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(entry.folderDisplayName)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                VStack(alignment: .leading, spacing: 3) {
                    metadataLine(systemImage: "calendar", text: metadata.updatedAtText)
                    metadataLine(systemImage: "video.fill", text: metadata.videoInfoText)
                    metadataLine(systemImage: "text.bubble.fill", text: metadata.subtitleInfoText)
                }
                .padding(.top, 1)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 82)
        .contentShape(Rectangle())
    }

    private func metadataLine(systemImage: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 12, height: 12)

            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .minimumScaleFactor(0.82)
        }
    }
}

struct CompactPhoneHomeView: View {
    let recentProjects: [RecentProjectEntry]
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
    let onOpenProjectFile: () -> Void
    let onHelp: () -> Void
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
            .background(Color.white.opacity(0.05))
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

struct HomeBannerAdPlaceholderView: View {
    let presentation: HomeBannerAdPresentation

    var body: some View {
        ZStack {
            Color.clear
        }
        .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppUIStrings.homeBannerAdTitle)
        .accessibilityValue(presentation.accessibilityValue)
        .accessibilityIdentifier("panel.ad.banner")
    }
}
