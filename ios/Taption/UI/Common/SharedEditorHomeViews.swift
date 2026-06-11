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

struct CompactPhoneHomeView: View {
    let recentProjects: [RecentProjectEntry]
    let onOpenFiles: () -> Void
    let onOpenVideo: () -> Void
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
            Color(red: 0.08, green: 0.09, blue: 0.11)

            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)

            HStack(spacing: 8) {
                Image(systemName: "square.fill.and.line.vertical.and.square")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.38))

                Text("Advertisement Placeholder")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.38))

                Text("(\(presentation.adUnitID))")
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundColor(.white.opacity(0.22))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppUIStrings.homeBannerAdTitle)
        .accessibilityValue(presentation.accessibilityValue)
        .accessibilityIdentifier("panel.ad.banner")
    }
}
