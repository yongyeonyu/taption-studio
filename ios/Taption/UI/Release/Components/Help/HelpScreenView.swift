import SwiftUI
import Translation
import WebKit

enum HelpTranslationProofState: String, Equatable {
    case sourceTopics
    case inMemoryCache
    case persistedCache
    case immediateLocalizedPreview
    case translatedTaskResult
}

struct HelpTranslationDisplayPlan: Equatable {
    let displayedTopics: [HelpTopic]
    let proofState: HelpTranslationProofState
    let pendingTranslationLanguage: HelpLanguage?

    var needsTranslationTask: Bool {
        pendingTranslationLanguage != nil
    }
}

struct HelpScreenView: View {
    let topics: [HelpTopic]
    let versionLabel: String
    let language: HelpLanguage
    let onClose: () -> Void
    private let publicHelpLoader: NotionPublicHelpLoader

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTopicID: String
    @State private var selectedLanguage: HelpLanguage = .english
    @State private var sourceTopics: [HelpTopic]
    @State private var displayedTopics: [HelpTopic]
    @State private var translatedTopicCache: [HelpLanguage: [HelpTopic]]
    @State private var pendingTranslationLanguage: HelpLanguage?
    @State private var translationConfiguration: TranslationSession.Configuration?
    @State private var hasStartedRemoteReload = false

    init(
        topics: [HelpTopic] = HelpContent.topics,
        versionLabel: String = HelpContent.versionLabel,
        language: HelpLanguage = .resolved(forVoiceInputLocaleIdentifier: nil),
        isPremiumActive: Bool,
        isBetaMode: Bool = true,
        publicHelpLoader: NotionPublicHelpLoader = NotionPublicHelpLoader(),
        onClose: @escaping () -> Void
    ) {
        let filteredTopics = topics.filter { topic in
            if topic.id == "help-voice" {
                return isBetaMode
            }
            return true
        }
        self.topics = filteredTopics
        self.versionLabel = versionLabel
        self.language = language
        self.onClose = onClose
        self.publicHelpLoader = publicHelpLoader
        _selectedTopicID = State(initialValue: filteredTopics.first?.id ?? "")
        _selectedLanguage = State(initialValue: language)
        _sourceTopics = State(initialValue: filteredTopics)
        _displayedTopics = State(initialValue: language.immediateLocalizedTopics(from: filteredTopics))
        _translatedTopicCache = State(initialValue: [.korean: filteredTopics])
    }

    var body: some View {
        GeometryReader { proxy in
            let forceCompact = ProcessInfo.processInfo.environment["AISS_FORCE_COMPACT_HELP"] == "1"
            let compact = horizontalSizeClass == .compact || proxy.size.width < 680 || forceCompact

            VStack(spacing: 0) {
                HelpHeaderView(
                    language: selectedLanguage,
                    versionLabel: versionLabel,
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
        .onAppear {
            applyLanguage(language)
        }
        .onChange(of: language) { _, nextLanguage in
            applyLanguage(nextLanguage)
        }
        .task {
            await refreshRemoteTopicsIfNeeded()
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
                VStack(spacing: 0) {
                    HelpTopicDetailView(topic: selectedTopic)
                        .frame(maxHeight: .infinity)

                    HelpTopicNavigationControlView(
                        topics: displayedTopics,
                        selectedTopicID: $selectedTopicID,
                        language: selectedLanguage
                    )
                }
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
                VStack(spacing: 0) {
                    HelpTopicDetailView(topic: selectedTopic)
                        .frame(maxHeight: .infinity)

                    HelpTopicNavigationControlView(
                        topics: displayedTopics,
                        selectedTopicID: $selectedTopicID,
                        language: selectedLanguage
                    )
                }
            }
        }
    }

    private func applyLanguage(_ language: HelpLanguage) {
        selectedLanguage = language
        let plan = Self.translationDisplayPlan(
            for: language,
            topics: sourceTopics,
            translatedTopicCache: translatedTopicCache
        )

        displayedTopics = plan.displayedTopics
        pendingTranslationLanguage = plan.pendingTranslationLanguage

        if plan.proofState == .persistedCache {
            translatedTopicCache[language] = plan.displayedTopics
        } else if plan.proofState == .sourceTopics {
            translatedTopicCache[.korean] = sourceTopics
        }

        translationConfiguration = (plan.needsTranslationTask && language != .korean)
            ? TranslationSession.Configuration(
                source: HelpLanguage.korean.localeLanguage,
                target: language.localeLanguage
            )
            : nil
    }

    private func translateHelpTopics(with session: TranslationSession) async {
        guard let language = pendingTranslationLanguage else { return }
        let entries = HelpTranslationEntry.entries(from: sourceTopics)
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

            let plan = Self.translationTaskCompletionPlan(
                for: language,
                topics: sourceTopics,
                translatedValues: translatedValues
            )
            translatedTopicCache[language] = plan.displayedTopics
            HelpTranslationCache.store(
                plan.displayedTopics,
                for: language,
                sourceTopics: sourceTopics
            )
            if selectedLanguage == language {
                displayedTopics = plan.displayedTopics
            }
        } catch {
            let plan = Self.translationFailurePlan(for: language, topics: sourceTopics)
            if selectedLanguage == language {
                displayedTopics = plan.displayedTopics
            }
        }

        if pendingTranslationLanguage == language {
            pendingTranslationLanguage = nil
        }
    }

    @MainActor
    private func refreshRemoteTopicsIfNeeded() async {
        guard !hasStartedRemoteReload else { return }
        hasStartedRemoteReload = true

        let mergedTopics = await publicHelpLoader.loadMergedTopics(from: topics)
        guard mergedTopics != sourceTopics else { return }

        sourceTopics = mergedTopics
        translatedTopicCache = [.korean: mergedTopics]

        if !mergedTopics.contains(where: { $0.id == selectedTopicID }) {
            selectedTopicID = mergedTopics.first?.id ?? ""
        }

        applyLanguage(selectedLanguage)
    }

    static func translationDisplayPlan(
        for language: HelpLanguage,
        topics: [HelpTopic],
        translatedTopicCache: [HelpLanguage: [HelpTopic]],
        fileManager: FileManager = .default,
        cacheRootDirectory: URL? = nil
    ) -> HelpTranslationDisplayPlan {
        guard language != .korean else {
            return HelpTranslationDisplayPlan(
                displayedTopics: topics,
                proofState: .sourceTopics,
                pendingTranslationLanguage: nil
            )
        }

        if let cachedTopics = translatedTopicCache[language] {
            return HelpTranslationDisplayPlan(
                displayedTopics: cachedTopics,
                proofState: .inMemoryCache,
                pendingTranslationLanguage: nil
            )
        }

        if let persistedTopics = HelpTranslationCache.cachedTopics(
            for: language,
            sourceTopics: topics,
            fileManager: fileManager,
            rootDirectory: cacheRootDirectory
        ) {
            return HelpTranslationDisplayPlan(
                displayedTopics: persistedTopics,
                proofState: .persistedCache,
                pendingTranslationLanguage: nil
            )
        }

        return HelpTranslationDisplayPlan(
            displayedTopics: language.immediateLocalizedTopics(from: topics),
            proofState: .immediateLocalizedPreview,
            pendingTranslationLanguage: language
        )
    }

    static func translationTaskCompletionPlan(
        for language: HelpLanguage,
        topics: [HelpTopic],
        translatedValues: [String: String]
    ) -> HelpTranslationDisplayPlan {
        HelpTranslationDisplayPlan(
            displayedTopics: HelpTranslationEntry.translatedTopics(
                from: topics,
                values: translatedValues
            ),
            proofState: .translatedTaskResult,
            pendingTranslationLanguage: nil
        )
    }

    static func translationFailurePlan(
        for language: HelpLanguage,
        topics: [HelpTopic]
    ) -> HelpTranslationDisplayPlan {
        HelpTranslationDisplayPlan(
            displayedTopics: language.immediateLocalizedTopics(from: topics),
            proofState: .immediateLocalizedPreview,
            pendingTranslationLanguage: nil
        )
    }
}

private struct HelpHeaderView: View {
    let language: HelpLanguage
    let versionLabel: String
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
                VStack(alignment: .leading, spacing: 0) {
                    // Upper section: Scrollable regular help topics
                    ScrollView {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(language.topicsTitle)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(Color.white.opacity(0.48))
                                .padding(.horizontal, 12)
                                .padding(.top, 12)

                            ForEach(topics.filter { !isLegalTopic($0) }) { topic in
                                topicButton(topic)
                            }
                        }
                        .padding(.bottom, 14)
                    }

                    Spacer()

                    // Lower section: Sticky bottom for legal documents
                    DividerLine()
                        .frame(height: 1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)

                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(topics.filter { isLegalTopic($0) }) { topic in
                            topicButton(topic)
                        }
                    }
                    .padding(.bottom, 18)
                }
            }
        }
        .background(Color.black)
        .accessibilityIdentifier("panel.help.topic_list")
    }

    private func isLegalTopic(_ topic: HelpTopic) -> Bool {
        topic.id == "help-privacy-policy" || topic.id == "help-open-source-licenses"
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

    private static func isLegalTopicID(_ topicID: String) -> Bool {
        topicID == "help-privacy-policy" || topicID == "help-open-source-licenses"
    }

    static func entries(from topics: [HelpTopic]) -> [HelpTranslationEntry] {
        topics.filter { !isLegalTopicID($0.id) }.flatMap { topic in
            [
                HelpTranslationEntry(id: topicTitleID(topic), text: topic.title),
                HelpTranslationEntry(id: topicSummaryID(topic), text: topic.summary)
            ] + topic.slides.map { slide in
                HelpTranslationEntry(id: slideDescriptionID(slide), text: slide.description)
            }
        }
    }

    static func translatedTopics(
        from topics: [HelpTopic],
        values: [String: String]
    ) -> [HelpTopic] {
        topics.map { topic in
            if isLegalTopicID(topic.id) {
                return topic
            }
            return HelpTopic(
                id: topic.id,
                title: values[topicTitleID(topic)] ?? topic.title,
                summary: values[topicSummaryID(topic)] ?? topic.summary,
                slides: topic.slides.map { slide in
                    HelpSlide(
                        id: slide.id,
                        imageName: slide.imageName,
                        description: values[slideDescriptionID(slide)] ?? slide.description
                    )
                },
                notionPageURL: topic.notionPageURL
            )
        }
    }

    private static func topicTitleID(_ topic: HelpTopic) -> String {
        "topic.\(topic.id).title"
    }

    private static func topicSummaryID(_ topic: HelpTopic) -> String {
        "topic.\(topic.id).summary"
    }

    private static func slideDescriptionID(_ slide: HelpSlide) -> String {
        "slide.\(slide.id).description"
    }
}

private struct HelpTopicDetailView: View {
    let topic: HelpTopic

    var body: some View {
        Group {
            if let urlString = publicNotionPageURL,
               let url = URL(string: urlString) {
                WebView(url: url)
                    .background(Color.black)
            } else {
                localSlidesView
            }
        }
        .accessibilityIdentifier("panel.help.topic_detail")
    }

    private var publicNotionPageURL: String? {
        NotionPublicHelpLoader.publicPageURLString(from: topic.notionPageURL)
    }

    private var localSlidesView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Topic Summary Section
                VStack(alignment: .leading, spacing: 6) {
                    Text(topic.summary)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.72))
                        .lineSpacing(4)
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 10)

                // Slide Cards
                ForEach(topic.slides) { slide in
                    VStack(alignment: .leading, spacing: 0) {
                        if let imgName = slide.imageName, !imgName.isEmpty {
                            // Image Card Layout
                            Image(imgName)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: .infinity)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                )
                                .padding(.bottom, 14)

                            Text(slide.description)
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(Color.white.opacity(0.9))
                                .lineSpacing(5)
                                .padding(.horizontal, 4)
                        } else {
                            // Text-Only Gradient Card Layout (e.g. Shortcuts, Privacy, License)
                            VStack(alignment: .leading, spacing: 10) {
                                Text(slide.description)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.92))
                                    .lineSpacing(5)
                            }
                            .padding(.all, 18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color.cyan.opacity(0.07),
                                                Color.white.opacity(0.01)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal, 24)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("help.slide.\(slide.id)")
                }
            }
            .padding(.bottom, 30)
        }
        .background(Color.black)
    }
}

struct WebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        let request = URLRequest(url: url)
        uiView.load(request)
    }
}

private struct HelpTopicNavigationControlView: View {
    let topics: [HelpTopic]
    @Binding var selectedTopicID: String
    let language: HelpLanguage

    private var currentIndex: Int? {
        topics.firstIndex(where: { $0.id == selectedTopicID })
    }

    var body: some View {
        HStack {
            // Previous button
            Button {
                if let currentIndex, currentIndex > 0 {
                    selectedTopicID = topics[currentIndex - 1].id
                }
            } label: {
                HStack(spacing: 6) {
                    Text("<-")
                    Text(language.id == "ko" ? "이전" : "Prev")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(currentIndex == 0 ? Color.white.opacity(0.25) : Color.cyan)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Color.white.opacity(0.04))
                .overlay(
                    Rectangle()
                        .stroke(currentIndex == 0 ? Color.white.opacity(0.1) : Color.cyan.opacity(0.35), lineWidth: 1)
                )
            }
            .disabled(currentIndex == 0)
            .accessibilityIdentifier("button.help.navigate.prev")

            Spacer()

            // Next button
            Button {
                if let currentIndex, currentIndex + 1 < topics.count {
                    selectedTopicID = topics[currentIndex + 1].id
                }
            } label: {
                HStack(spacing: 6) {
                    Text(language.id == "ko" ? "다음" : "Next")
                    Text("->")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(currentIndex == (topics.count - 1) ? Color.white.opacity(0.25) : Color.cyan)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Color.white.opacity(0.04))
                .overlay(
                    Rectangle()
                        .stroke(currentIndex == (topics.count - 1) ? Color.white.opacity(0.1) : Color.cyan.opacity(0.35), lineWidth: 1)
                )
            }
            .disabled(currentIndex == (topics.count - 1))
            .accessibilityIdentifier("button.help.navigate.next")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Color(red: 0.02, green: 0.022, blue: 0.026))
        .overlay(alignment: .top) {
            DividerLine()
        }
    }
}
