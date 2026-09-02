import SwiftUI
import Translation
import UIKit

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
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let versionLabel: String
    let language: HelpLanguage
    let onClose: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTopicID: String
    @State private var selectedLanguage: HelpLanguage = .english
    @State private var sourceTopics: [HelpTopic]
    @State private var displayedTopics: [HelpTopic]
    @State private var translatedTopicCache: [HelpLanguage: [HelpTopic]]
    @State private var pendingTranslationLanguage: HelpLanguage?
    @State private var translationConfiguration: TranslationSession.Configuration?
    @State private var isKeyboardShortcutsPresented = false
    @State private var isVersionDetailsPresented = false

    init(
        topics: [HelpTopic] = HelpContent.topics,
        versionLabel: String = HelpContent.versionLabel,
        language: HelpLanguage = .resolved(forVoiceInputLocaleIdentifier: nil),
        isBetaMode: Bool = true,
        onClose: @escaping () -> Void
    ) {
        let filteredTopics = ContextHelpTopicPolicy.mainScreenTopics(topics)
            .filter { topic in
                if topic.id == "help-voice" {
                    return isBetaMode
                }
                return true
            }
        self.versionLabel = versionLabel
        self.language = language
        self.onClose = onClose
        _selectedTopicID = State(initialValue: filteredTopics.first?.id ?? "")
        _selectedLanguage = State(initialValue: language)
        _sourceTopics = State(initialValue: filteredTopics)
        _displayedTopics = State(initialValue: language.immediateLocalizedTopics(from: filteredTopics))
        _translatedTopicCache = State(initialValue: [.english: filteredTopics])
    }

    var body: some View {
        GeometryReader { proxy in
            let forceCompact = ProcessInfo.processInfo.environment["AISS_FORCE_COMPACT_HELP"] == "1"
            let compact = horizontalSizeClass == .compact || proxy.size.width < 680 || forceCompact

            VStack(spacing: 0) {
                HelpHeaderView(
                    versionLabel: versionLabel,
                    onShowVersions: {
                        isKeyboardShortcutsPresented = false
                        isVersionDetailsPresented = true
                    },
                    onClose: onClose
                )

                if compact {
                    compactBody
                } else {
                    regularBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(editorInterfaceSettings.palette.appBackground)
            .contentShape(Rectangle())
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
        .overlay {
            if isKeyboardShortcutsPresented {
                KeyboardShortcutsHelpView {
                    isKeyboardShortcutsPresented = false
                }
                .transition(.opacity)
                .zIndex(1)
            }
            if isVersionDetailsPresented {
                HelpVersionDetailsView(groups: HelpVersionCatalog.groups) {
                    isVersionDetailsPresented = false
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
    }

    private var selectedTopic: HelpTopic? {
        displayedTopics.first(where: { $0.id == selectedTopicID }) ?? displayedTopics.first
    }

    private var regularBody: some View {
        HStack(spacing: 0) {
            HelpTopicListView(
                topics: displayedTopics,
                selectedTopicID: $selectedTopicID,
                isCompact: false,
                onShowKeyboardShortcuts: {
                    isKeyboardShortcutsPresented = true
                }
            )
            .frame(width: 260)

            DividerLine()
                .frame(width: 1)

            if let selectedTopic {
                VStack(spacing: 0) {
                    detailView(for: selectedTopic)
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
                selectedTopicID: $selectedTopicID,
                isCompact: true,
                onShowKeyboardShortcuts: {
                    isKeyboardShortcutsPresented = true
                }
            )
            .frame(height: 52)

            DividerLine()

            if let selectedTopic {
                VStack(spacing: 0) {
                    detailView(for: selectedTopic)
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
            translatedTopicCache[.english] = sourceTopics
        }

        translationConfiguration = (plan.needsTranslationTask && language.needsTranslation)
            ? TranslationSession.Configuration(
                source: HelpLanguage.english.localeLanguage,
                target: language.localeLanguage
            )
            : nil
    }

    @ViewBuilder
    private func detailView(for topic: HelpTopic) -> some View {
        switch topic.id {
        case "help-open-source-licenses":
            HelpOpenSourceNoticesView(topic: topic)
        case "help-privacy-policy":
            HelpPrivacyPolicyView(topic: topic)
        default:
            HelpTopicDetailView(topic: topic)
        }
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

    static func translationDisplayPlan(
        for language: HelpLanguage,
        topics: [HelpTopic],
        translatedTopicCache: [HelpLanguage: [HelpTopic]],
        fileManager: FileManager = .default,
        cacheRootDirectory: URL? = nil
    ) -> HelpTranslationDisplayPlan {
        guard language != .english else {
            return HelpTranslationDisplayPlan(
                displayedTopics: topics,
                proofState: .sourceTopics,
                pendingTranslationLanguage: nil
            )
        }

        if language == .korean {
            return HelpTranslationDisplayPlan(
                displayedTopics: language.immediateLocalizedTopics(from: topics),
                proofState: .immediateLocalizedPreview,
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

    /// Pure, device-independent policy deciding whether a help slide should
    /// render an illustrative screenshot, and under which asset name.
    ///
    /// Returns the trimmed `imageName` **only** when the slide declares a
    /// non-empty name *and* the asset is actually present in the bundle
    /// (`assetExists` is `true`). Otherwise returns `nil` so the caller shows the
    /// text-only card instead. This is the missing-asset guard: a slide can carry
    /// a stable `imageName` long before its screenshot is captured, and until that
    /// PNG lands the Help renders exactly as it does today — no broken image box,
    /// no layout jump.
    static func resolvedSlideImageName(
        for slide: HelpSlide,
        assetExists: (String) -> Bool
    ) -> String? {
        guard let rawName = slide.imageName else { return nil }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, assetExists(name) else { return nil }
        return name
    }
}

private struct HelpHeaderView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    let versionLabel: String
    let onShowVersions: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(appUILocalization.text(AppUIStrings.helpScreenTitle))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(1)

                Text(appUILocalization.text(AppUIStrings.helpScreenSubtitle))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
                    .lineLimit(2)
            }

            Spacer(minLength: 12)

            Button(action: onShowVersions) {
                Text("\(appUILocalization.text(AppUIStrings.helpVersionTitle)) \(versionLabel)")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.82))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(editorInterfaceSettings.palette.accentPrimary.opacity(0.08))
                    .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            // Keep the stable identifier used by the device Help smoke test.
            .accessibilityIdentifier("label.help.version")

            Button(appUILocalization.text(AppUIStrings.helpCloseTitle), action: onClose)
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(editorInterfaceSettings.palette.chromeWash(0.05))
                .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeInk(0.22), lineWidth: 1))
                .accessibilityIdentifier("button.help.close")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(editorInterfaceSettings.palette.appBackground)
        .overlay(alignment: .bottom) {
            DividerLine()
        }
    }
}

private struct HelpVersionDetailsView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let groups: [HelpVersionGroup]
    let onDismiss: () -> Void

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private var versionRowLeadingInset: CGFloat {
        TaptionDesignMetrics.standardPadding + TaptionDesignMetrics.compactSpacing
    }

    var body: some View {
        ZStack {
            palette.overlayScrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                Text(localized(AppUIStrings.helpVersionDetailsTitleKey, AppUIStrings.helpVersionDetailsTitle))
                    .font(.system(size: TaptionTypographyMetrics.screenTitleFontSize, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, TaptionDesignMetrics.standardPadding)
                    .padding(.vertical, TaptionDesignMetrics.standardSpacing)

                Divider().background(palette.border)

                ScrollView {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                        ForEach(groups) { group in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(groupTitle(group.kind))
                                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .bold))
                                    .foregroundStyle(palette.primaryText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, TaptionDesignMetrics.standardPadding)
                                    .padding(.vertical, TaptionDesignMetrics.compactSpacing)
                                    .accessibilityAddTraits(.isHeader)
                                    .accessibilityIdentifier(
                                        "heading.help.version_details.\(group.kind.rawValue)"
                                    )

                                ForEach(Array(group.entries.enumerated()), id: \.element.id) { index, entry in
                                    versionRow(entry)
                                        .padding(.leading, versionRowLeadingInset)
                                        .padding(.trailing, TaptionDesignMetrics.standardPadding)
                                        .padding(.vertical, TaptionDesignMetrics.compactSpacing)
                                        .accessibilityElement(children: .combine)
                                        .accessibilityIdentifier("row.help.version_details.\(entry.id)")

                                    if index < group.entries.count - 1 {
                                        Divider()
                                            .background(palette.border.opacity(0.55))
                                            .padding(.leading, versionRowLeadingInset)
                                    }
                                }
                            }
                            .background(palette.cardBackground)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius,
                                    style: .continuous
                                )
                            )
                            .overlay(
                                RoundedRectangle(
                                    cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius,
                                    style: .continuous
                                )
                                .stroke(palette.cardBorder, lineWidth: TaptionDesignMetrics.standardBorderWidth)
                            )
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("group.help.version_details.\(group.kind.rawValue)")
                        }
                    }
                    .padding(TaptionDesignMetrics.standardPadding)
                }
                .background(palette.scrollSurface(replacingDark: Color.clear))
            }
            .frame(maxWidth: horizontalSizeClass == .compact ? 340 : 520, maxHeight: 520)
            .taptionMainScreenPopupChrome(palette: palette)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.help.version_details")
            .accessibilityAction(.escape) {
                onDismiss()
            }
            .padding(12)
        }
    }

    private func localized(_ key: String, _ source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }

    private func groupTitle(_ kind: HelpVersionGroup.Kind) -> String {
        switch kind {
        case .appInformation:
            return localized(
                AppUIStrings.helpVersionAppInformationTitleKey,
                AppUIStrings.helpVersionAppInformationTitle
            )
        case .packages:
            return localized(
                AppUIStrings.helpVersionPackagesTitleKey,
                AppUIStrings.helpVersionPackagesTitle
            )
        case .libraries:
            return localized(
                AppUIStrings.helpVersionLibrariesTitleKey,
                AppUIStrings.helpVersionLibrariesTitle
            )
        case .buildTest:
            return localized(
                AppUIStrings.helpVersionBuildTestTitleKey,
                AppUIStrings.helpVersionBuildTestTitle
            )
        }
    }

    @ViewBuilder
    private func versionRow(_ entry: HelpVersionEntry) -> some View {
        let title = entry.titleKey.map { localized($0, entry.fallbackTitle) }
            ?? entry.fallbackTitle
        let value = entry.value
            ?? localized(AppUIStrings.helpVersionUnavailableKey, AppUIStrings.helpVersionUnavailableTitle)

        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: TaptionDesignMetrics.standardSpacing) {
                versionTitle(title)
                Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                versionValue(value, isAvailable: entry.value != nil)
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                versionTitle(title)
                versionValue(value, isAvailable: entry.value != nil)
            }
        }
    }

    private func versionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
            .foregroundStyle(palette.primaryText)
    }

    private func versionValue(_ value: String, isAvailable: Bool) -> some View {
        Text(value)
            .font(.system(
                size: TaptionTypographyMetrics.timecodeFontSize,
                weight: .semibold,
                design: .monospaced
            ))
            .foregroundStyle(isAvailable ? palette.accentPrimaryStroke : palette.secondaryText)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

private struct HelpTopicListView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    let topics: [HelpTopic]
    @Binding var selectedTopicID: String
    let isCompact: Bool
    let onShowKeyboardShortcuts: () -> Void

    var body: some View {
        Group {
            if isCompact {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        shortcutButton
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
                        VStack(alignment: .leading, spacing: 5) {
                            Text(appUILocalization.text(AppUIStrings.helpTopicsTitle))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.48))
                                .padding(.horizontal, 12)
                                .padding(.top, 12)

                            shortcutButton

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

                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(topics.filter { isLegalTopic($0) }) { topic in
                            topicButton(topic)
                        }
                    }
                    .padding(.bottom, 18)
                }
            }
        }
        .background(
            editorInterfaceSettings.palette.scrollSurface(
                replacingDark: editorInterfaceSettings.palette.appBackground
            )
        )
        .accessibilityIdentifier("panel.help.topic_list")
    }

    private var shortcutButton: some View {
        Button(action: onShowKeyboardShortcuts) {
            if isCompact {
                HStack(spacing: 7) {
                    Image(systemName: "keyboard")
                    Text(
                        appUILocalization.text(
                            key: AppUIStrings.shortcutsHelpRowTitleKey,
                            source: AppUIStrings.shortcutsHelpRowTitle
                        )
                    )
                    .lineLimit(1)
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(editorInterfaceSettings.palette.accentPrimary.opacity(0.12))
                .overlay(
                    Rectangle()
                        .stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.45), lineWidth: 1)
                )
            } else {
                HStack(spacing: 9) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            appUILocalization.text(
                                key: AppUIStrings.shortcutsHelpRowTitleKey,
                                source: AppUIStrings.shortcutsHelpRowTitle
                            )
                        )
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)

                        Text(
                            appUILocalization.text(
                                key: AppUIStrings.shortcutsHelpRowDetailKey,
                                source: AppUIStrings.shortcutsHelpRowDetail
                            )
                        )
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.58))
                        .lineLimit(2)
                    }

                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .background(editorInterfaceSettings.palette.accentPrimary.opacity(0.09))
                .overlay(
                    Rectangle()
                        .stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.45), lineWidth: 1)
                )
                .padding(.horizontal, 10)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            appUILocalization.text(
                key: AppUIStrings.shortcutsHelpRowTitleKey,
                source: AppUIStrings.shortcutsHelpRowTitle
            )
        )
        .accessibilityHint(
            appUILocalization.text(
                key: AppUIStrings.shortcutsHelpRowActionKey,
                source: AppUIStrings.shortcutsHelpRowAction
            )
        )
        .accessibilityIdentifier("button.help.keyboard_shortcuts")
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
            .frame(height: 32)
            .background(topicBackground(selected: selected))
            .overlay(topicBorder(selected: selected))
    }

    private func regularTopicLabel(_ topic: HelpTopic, selected: Bool) -> some View {
        topicTitle(topic, selected: selected, size: 14)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34, alignment: .leading)
            .background(topicBackground(selected: selected))
            .overlay(topicBorder(selected: selected))
    }

    private func topicTitle(_ topic: HelpTopic, selected: Bool, size: CGFloat) -> some View {
        Text(topic.title)
            .font(.system(size: size, weight: selected ? .bold : .semibold))
            .foregroundStyle(selected ? editorInterfaceSettings.palette.accentPrimary : editorInterfaceSettings.palette.chromeInk(0.76))
            .lineLimit(1)
    }

    private func topicBackground(selected: Bool) -> some View {
        Rectangle()
            .fill(selected ? editorInterfaceSettings.palette.accentPrimary.opacity(0.12) : editorInterfaceSettings.palette.chromeWash(0.025))
    }

    private func topicBorder(selected: Bool) -> some View {
        Rectangle()
            .stroke(selected ? editorInterfaceSettings.palette.accentPrimary.opacity(0.78) : editorInterfaceSettings.palette.chromeInk(0.10), lineWidth: 1)
    }
}

private struct HelpTranslationEntry {
    let id: String
    let text: String

    static func entries(from topics: [HelpTopic]) -> [HelpTranslationEntry] {
        topics
            .filter { !HelpLegalTopicPolicy.requiresReviewedSource($0) }
            .flatMap { topic in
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
            guard !HelpLegalTopicPolicy.requiresReviewedSource(topic) else {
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

    private static func slideDescriptionID(_ slide: HelpSlide) -> String {
        "slide.\(slide.id).description"
    }
}

/// Shared slide renderer: the numbered image+description cards. Internal (not
/// private) because the trackpad / ruler `?` popups render the very same topic
/// shape — one renderer means the owner's screenshots land identically in the
/// Help screen and in the context popups.
struct HelpTopicDetailView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let topic: HelpTopic

    var body: some View {
        localSlidesView
            .accessibilityIdentifier("panel.help.topic_detail")
    }

    /// Loads the slide's screenshot from the asset catalog, or `nil` when the
    /// slide has no image or the asset is absent. `UIImage(named:)` is the
    /// existence gate: it returns `nil` for a name that is not in any bundle,
    /// which keeps a not-yet-captured screenshot invisible instead of rendering a
    /// broken placeholder.
    private func resolvedImage(for slide: HelpSlide) -> UIImage? {
        guard let name = HelpScreenView.resolvedSlideImageName(
            for: slide,
            assetExists: { UIImage(named: $0) != nil }
        ) else {
            return nil
        }
        return UIImage(named: name)
    }

    private var localSlidesView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                // Topic Summary Section
                VStack(alignment: .leading, spacing: 6) {
                    Text(topic.summary)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                        .lineSpacing(4)
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 6)

                // Slide cards — numbered sub-points that keep each consolidated
                // category readable as a compact, grouped step list.
                ForEach(Array(topic.slides.enumerated()), id: \.element.id) { index, slide in
                    // Resolve the illustrative screenshot for this slide. `nil`
                    // when the slide has no `imageName` OR the asset is not in the
                    // bundle yet — both fall back to the text-only card below, so
                    // the layout is identical to today until the PNG is added.
                    let slideImage = resolvedImage(for: slide)

                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.9))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(editorInterfaceSettings.palette.accentPrimary.opacity(0.10)))
                            .overlay(Circle().stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.35), lineWidth: 1))
                            .padding(.top, 2)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 0) {
                            if topic.id == "help-touch-widget" {
                                HelpTouchWidgetGestureIllustration(
                                    slideID: slide.id
                                )
                                .padding(.bottom, 12)

                                Text(slide.description)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(
                                        editorInterfaceSettings.palette
                                            .chromeInk(0.92)
                                    )
                                    .lineSpacing(5)
                                    .frame(
                                        maxWidth: .infinity,
                                        alignment: .leading
                                    )
                            } else if let slideImage {
                                // Image Card Layout — only reached when the asset
                                // actually exists (see `resolvedImage(for:)`).
                                Image(uiImage: slideImage)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(editorInterfaceSettings.palette.chromeInk(0.12), lineWidth: 1)
                                    )
                                    .accessibilityLabel(Text(slide.description))
                                    .padding(.bottom, 14)

                                Text(slide.description)
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.9))
                                    .lineSpacing(5)
                                    .padding(.horizontal, 4)
                                    // The image already announces the slide text
                                    // via its accessibilityLabel; hide the caption
                                    // so VoiceOver does not read it twice.
                                    .accessibilityHidden(true)
                            } else {
                                // Text-Only Gradient Card Layout (e.g. Shortcuts, Privacy, License)
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(slide.description)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.92))
                                        .lineSpacing(5)
                                }
                                .padding(.all, 14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(
                                            LinearGradient(
                                                colors: [
                                                    editorInterfaceSettings.palette.accentPrimary.opacity(0.07),
                                                    editorInterfaceSettings.palette.chromeWash(0.01)
                                                ],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(editorInterfaceSettings.palette.chromeInk(0.08), lineWidth: 1)
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("help.slide.\(slide.id)")
                }
            }
            .padding(.bottom, 24)
        }
        .background(
            editorInterfaceSettings.palette.scrollSurface(
                replacingDark: editorInterfaceSettings.palette.appBackground
            )
        )
    }
}


private struct HelpTopicNavigationControlView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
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
                .foregroundStyle(currentIndex == 0 ? editorInterfaceSettings.palette.chromeInk(0.25) : editorInterfaceSettings.palette.accentPrimary)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(editorInterfaceSettings.palette.chromeWash(0.04))
                .overlay(
                    Rectangle()
                        .stroke(currentIndex == 0 ? editorInterfaceSettings.palette.chromeInk(0.1) : editorInterfaceSettings.palette.accentPrimary.opacity(0.35), lineWidth: 1)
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
                .foregroundStyle(currentIndex == (topics.count - 1) ? editorInterfaceSettings.palette.chromeInk(0.25) : editorInterfaceSettings.palette.accentPrimary)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(editorInterfaceSettings.palette.chromeWash(0.04))
                .overlay(
                    Rectangle()
                        .stroke(currentIndex == (topics.count - 1) ? editorInterfaceSettings.palette.chromeInk(0.1) : editorInterfaceSettings.palette.accentPrimary.opacity(0.35), lineWidth: 1)
                )
            }
            .disabled(currentIndex == (topics.count - 1))
            .accessibilityIdentifier("button.help.navigate.next")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(editorInterfaceSettings.palette.appBackground)
        .overlay(alignment: .top) {
            DividerLine()
        }
    }
}
