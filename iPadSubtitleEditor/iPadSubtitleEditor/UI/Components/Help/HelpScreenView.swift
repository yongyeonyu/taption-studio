import SwiftUI

struct HelpScreenView: View {
    let topics: [HelpTopic]
    let versionLabel: String
    let onClose: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTopicID: String

    init(
        topics: [HelpTopic] = HelpContent.topics,
        versionLabel: String = HelpContent.versionLabel,
        onClose: @escaping () -> Void
    ) {
        self.topics = topics
        self.versionLabel = versionLabel
        self.onClose = onClose
        _selectedTopicID = State(initialValue: topics.first?.id ?? "")
    }

    var body: some View {
        GeometryReader { proxy in
            let forceCompact = ProcessInfo.processInfo.environment["AISS_FORCE_COMPACT_HELP"] == "1"
            let compact = horizontalSizeClass == .compact || proxy.size.width < 680 || forceCompact

            VStack(spacing: 0) {
                HelpHeaderView(versionLabel: versionLabel, onClose: onClose)

                if compact {
                    compactBody
                } else {
                    regularBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.help")
    }

    private var selectedTopic: HelpTopic? {
        topics.first(where: { $0.id == selectedTopicID }) ?? topics.first
    }

    private var regularBody: some View {
        HStack(spacing: 0) {
            HelpTopicListView(
                topics: topics,
                selectedTopicID: $selectedTopicID,
                isCompact: false
            )
            .frame(width: 260)

            DividerLine()
                .frame(width: 1)

            if let selectedTopic {
                HelpTopicDetailView(topic: selectedTopic)
            }
        }
    }

    private var compactBody: some View {
        VStack(spacing: 0) {
            HelpTopicListView(
                topics: topics,
                selectedTopicID: $selectedTopicID,
                isCompact: true
            )
            .frame(height: 58)

            DividerLine()

            if let selectedTopic {
                HelpTopicDetailView(topic: selectedTopic)
            }
        }
    }
}

private struct HelpHeaderView: View {
    let versionLabel: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(AppUIStrings.helpScreenTitle)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)

                Text(AppUIStrings.helpScreenSubtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .lineLimit(2)
            }

            Spacer(minLength: 12)

            Text("\(AppUIStrings.helpVersionTitle) \(versionLabel)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.82))
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Color.cyan.opacity(0.08))
                .overlay(Rectangle().stroke(Color.cyan.opacity(0.35), lineWidth: 1))
                .accessibilityIdentifier("label.help.version")

            Button(AppUIStrings.helpCloseTitle, action: onClose)
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Color.white.opacity(0.05))
                .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                .accessibilityIdentifier("button.help.close")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(Color(red: 0.02, green: 0.022, blue: 0.026))
        .overlay(alignment: .bottom) {
            DividerLine()
        }
    }
}

private struct HelpTopicListView: View {
    let topics: [HelpTopic]
    @Binding var selectedTopicID: String
    let isCompact: Bool

    var body: some View {
        Group {
            if isCompact {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(topics) { topic in
                            topicButton(topic)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(AppUIStrings.helpTopicsTitle)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.48))
                            .padding(.horizontal, 12)
                            .padding(.top, 12)

                        ForEach(topics) { topic in
                            topicButton(topic)
                        }
                    }
                    .padding(.bottom, 14)
                }
            }
        }
        .background(Color.black)
        .accessibilityIdentifier("panel.help.topic_list")
    }

    private func topicButton(_ topic: HelpTopic) -> some View {
        let selected = topic.id == selectedTopicID

        return Button {
            selectedTopicID = topic.id
        } label: {
            if isCompact {
                compactTopicLabel(topic, selected: selected)
            } else {
                regularTopicLabel(topic, selected: selected)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, isCompact ? 0 : 10)
        .accessibilityIdentifier("button.help.topic.\(topic.id)")
    }

    private func compactTopicLabel(_ topic: HelpTopic, selected: Bool) -> some View {
        topicTitle(topic, selected: selected, size: 13)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(topicBackground(selected: selected))
            .overlay(topicBorder(selected: selected))
    }

    private func regularTopicLabel(_ topic: HelpTopic, selected: Bool) -> some View {
        topicTitle(topic, selected: selected, size: 14)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .leading)
            .background(topicBackground(selected: selected))
            .overlay(topicBorder(selected: selected))
    }

    private func topicTitle(_ topic: HelpTopic, selected: Bool, size: CGFloat) -> some View {
        Text(topic.title)
            .font(.system(size: size, weight: selected ? .bold : .semibold))
            .foregroundStyle(selected ? Color.cyan : Color.white.opacity(0.76))
            .lineLimit(1)
    }

    private func topicBackground(selected: Bool) -> some View {
        Rectangle()
            .fill(selected ? Color.cyan.opacity(0.12) : Color.white.opacity(0.025))
    }

    private func topicBorder(selected: Bool) -> some View {
        Rectangle()
            .stroke(selected ? Color.cyan.opacity(0.78) : Color.white.opacity(0.10), lineWidth: 1)
    }
}

private struct HelpTopicDetailView: View {
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(topic.title)
                        .font(.system(size: 25, weight: .bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(2)

                    Text(topic.summary)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(topic.sections) { section in
                    HelpSectionView(section: section)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(red: 0.008, green: 0.01, blue: 0.012))
        .accessibilityIdentifier("panel.help.topic_detail")
    }
}

private struct HelpSectionView: View {
    let section: HelpSection

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(section.title)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.9))

            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(section.items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.cyan.opacity(0.8))
                            .frame(width: 18, alignment: .trailing)

                        Text(item)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.035))
        .overlay(Rectangle().stroke(Color.white.opacity(0.13), lineWidth: 1))
    }
}
