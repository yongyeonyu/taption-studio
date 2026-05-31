import SwiftUI
import Translation

struct HelpScreenView: View {
    let topics: [HelpTopic]
    let versionLabel: String
    let onClose: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTopicID: String
    @State private var selectedLanguage: HelpLanguage = .english
    @State private var displayedTopics: [HelpTopic]
    @State private var translatedTopicCache: [HelpLanguage: [HelpTopic]]
    @State private var pendingTranslationLanguage: HelpLanguage?
    @State private var translationConfiguration: TranslationSession.Configuration?
    @State private var isTranslatingHelp = false
    @State private var didTranslationFallback = false

    init(
        topics: [HelpTopic] = HelpContent.topics,
        versionLabel: String = HelpContent.versionLabel,
        onClose: @escaping () -> Void
    ) {
        self.topics = topics
        self.versionLabel = versionLabel
        self.onClose = onClose
        _selectedTopicID = State(initialValue: topics.first?.id ?? "")
        _displayedTopics = State(initialValue: topics)
        _translatedTopicCache = State(initialValue: [.english: topics])
    }

    var body: some View {
        GeometryReader { proxy in
            let forceCompact = ProcessInfo.processInfo.environment["AISS_FORCE_COMPACT_HELP"] == "1"
            let compact = horizontalSizeClass == .compact || proxy.size.width < 680 || forceCompact

            VStack(spacing: 0) {
                HelpHeaderView(
                    language: selectedLanguage,
                    versionLabel: versionLabel,
                    isTranslatingHelp: isTranslatingHelp,
                    didTranslationFallback: didTranslationFallback,
                    onSelectLanguage: selectLanguage(_:),
                    onClose: onClose
                )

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
        .translationTask(translationConfiguration) { session in
            await translateHelpTopics(with: session)
        }
    }

    private var selectedTopic: HelpTopic? {
        displayedTopics.first(where: { $0.id == selectedTopicID }) ?? displayedTopics.first
    }

    private var regularBody: some View {
        HStack(spacing: 0) {
            HelpTopicListView(
                topics: displayedTopics,
                language: selectedLanguage,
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
                topics: displayedTopics,
                language: selectedLanguage,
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

    private func selectLanguage(_ language: HelpLanguage) {
        selectedLanguage = language
        didTranslationFallback = false

        guard language.needsTranslation else {
            pendingTranslationLanguage = nil
            translationConfiguration = nil
            isTranslatingHelp = false
            displayedTopics = topics
            translatedTopicCache[.english] = topics
            return
        }

        if let cachedTopics = translatedTopicCache[language] {
            pendingTranslationLanguage = nil
            translationConfiguration = nil
            displayedTopics = cachedTopics
            isTranslatingHelp = false
            return
        }

        isTranslatingHelp = true
        pendingTranslationLanguage = language
        displayedTopics = topics
        translationConfiguration = TranslationSession.Configuration(
            source: HelpLanguage.english.localeLanguage,
            target: language.localeLanguage
        )
    }

    private func translateHelpTopics(with session: TranslationSession) async {
        guard let language = pendingTranslationLanguage else { return }
        let entries = HelpTranslationEntry.entries(from: topics)
        var translatedValues: [String: String] = [:]

        do {
            let requests = entries.map {
                TranslationSession.Request(
                    sourceText: $0.text,
                    clientIdentifier: $0.id
                )
            }
            let responses = try await session.translations(from: requests)
            for response in responses {
                guard let identifier = response.clientIdentifier else { continue }
                translatedValues[identifier] = response.targetText
            }

            let translatedTopics = HelpTranslationEntry.translatedTopics(
                from: topics,
                values: translatedValues
            )
            translatedTopicCache[language] = translatedTopics
            if selectedLanguage == language {
                displayedTopics = translatedTopics
            }
            didTranslationFallback = false
        } catch {
            didTranslationFallback = true
            if selectedLanguage == language {
                displayedTopics = topics
            }
        }

        if selectedLanguage == language {
            isTranslatingHelp = false
        }
        if pendingTranslationLanguage == language {
            pendingTranslationLanguage = nil
        }
    }
}

private struct HelpHeaderView: View {
    let language: HelpLanguage
    let versionLabel: String
    let isTranslatingHelp: Bool
    let didTranslationFallback: Bool
    let onSelectLanguage: (HelpLanguage) -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(language.helpScreenTitle)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)

                Text(language.helpScreenSubtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.62))
                    .lineLimit(2)
            }

            Spacer(minLength: 12)

            HelpLanguageMenuView(
                selectedLanguage: language,
                isTranslatingHelp: isTranslatingHelp,
                didTranslationFallback: didTranslationFallback,
                onSelectLanguage: onSelectLanguage
            )

            Text("\(language.versionTitle) \(versionLabel)")
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.82))
                .padding(.horizontal, 10)
                .frame(height: 30)
                .background(Color.cyan.opacity(0.08))
                .overlay(Rectangle().stroke(Color.cyan.opacity(0.35), lineWidth: 1))
                .accessibilityIdentifier("label.help.version")

            Button(language.closeTitle, action: onClose)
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

private struct HelpLanguageMenuView: View {
    let selectedLanguage: HelpLanguage
    let isTranslatingHelp: Bool
    let didTranslationFallback: Bool
    let onSelectLanguage: (HelpLanguage) -> Void

    var body: some View {
        Menu {
            ForEach(HelpLanguage.allCases) { language in
                Button {
                    onSelectLanguage(language)
                } label: {
                    if language == selectedLanguage {
                        Label(language.menuTitle, systemImage: "checkmark")
                    } else {
                        Text(language.menuTitle)
                    }
                }
                .accessibilityIdentifier("button.help.language.\(language.id)")
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "globe")
                    .font(.system(size: 16, weight: .bold))

                Text(selectedLanguage.shortLabel)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .lineLimit(1)

                if isTranslatingHelp {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .controlSize(.mini)
                        .tint(Color.cyan)
                } else if didTranslationFallback {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 11, weight: .bold))
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Color.white.opacity(0.05))
            .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
        }
        .menuStyle(.button)
        .accessibilityLabel("Help language")
        .accessibilityValue(
            didTranslationFallback
                ? selectedLanguage.translationFallbackTitle
                : selectedLanguage.menuTitle
        )
        .accessibilityIdentifier("button.help.language.globe")
    }
}

private struct HelpTopicListView: View {
    let topics: [HelpTopic]
    let language: HelpLanguage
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
                        Text(language.topicsTitle)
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

private struct HelpTranslationEntry {
    let id: String
    let text: String

    static func entries(from topics: [HelpTopic]) -> [HelpTranslationEntry] {
        topics.flatMap { topic in
            [
                HelpTranslationEntry(id: topicTitleID(topic), text: topic.title),
                HelpTranslationEntry(id: topicSummaryID(topic), text: topic.summary)
            ] + topic.sections.flatMap { section in
                [
                    HelpTranslationEntry(id: sectionTitleID(section), text: section.title)
                ] + section.items.enumerated().map { index, item in
                    HelpTranslationEntry(
                        id: sectionItemID(section, index: index),
                        text: item
                    )
                }
            }
        }
    }

    static func translatedTopics(
        from topics: [HelpTopic],
        values: [String: String]
    ) -> [HelpTopic] {
        topics.map { topic in
            HelpTopic(
                id: topic.id,
                title: values[topicTitleID(topic)] ?? topic.title,
                summary: values[topicSummaryID(topic)] ?? topic.summary,
                sections: topic.sections.map { section in
                    HelpSection(
                        id: section.id,
                        title: values[sectionTitleID(section)] ?? section.title,
                        items: section.items.enumerated().map { index, item in
                            values[sectionItemID(section, index: index)] ?? item
                        }
                    )
                }
            )
        }
    }

    private static func topicTitleID(_ topic: HelpTopic) -> String {
        "topic.\(topic.id).title"
    }

    private static func topicSummaryID(_ topic: HelpTopic) -> String {
        "topic.\(topic.id).summary"
    }

    private static func sectionTitleID(_ section: HelpSection) -> String {
        "section.\(section.id).title"
    }

    private static func sectionItemID(_ section: HelpSection, index: Int) -> String {
        "section.\(section.id).item.\(index)"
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
