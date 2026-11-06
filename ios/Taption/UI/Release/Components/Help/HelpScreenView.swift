import OSLog
import SwiftUI
import TaptionThemeKit
import Translation
import UIKit

private let helpScreenLogger = Logger(
    subsystem: "com.taption.studio",
    category: "HelpScreen"
)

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
    @Environment(\.appUILocalization) private var appUILocalization
    let versionLabel: String
    let language: HelpLanguage
    let onClose: () -> Void
    var keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = []
    var keyboardShortcutProjectChords: [SpecialButtonKeyChord] = []
    var onSetKeyboardShortcutOverride: (String, SpecialButtonKeyChord?) -> Bool = { _, _ in false }
    var onResetKeyboardShortcutOverrides: () -> Bool = { false }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedLanguage: HelpLanguage = .english
    @State private var sourceTopics: [HelpTopic]
    @State private var displayedTopics: [HelpTopic]
    @State private var translatedTopicCache: [HelpLanguage: [HelpTopic]]
    /// Raw on-device translation map (entry id -> translated text) keyed by the
    /// language it was produced for. Mirrors `HelpTranslationCache` on disk so
    /// the translated entries survive view reloads.
    @State private var translatedEntryCache: [HelpLanguage: [String: String]]
    @State private var pendingTranslationLanguage: HelpLanguage?
    @State private var translationConfiguration: TranslationSession.Configuration?
    @State private var isVersionDetailsPresented = false
    let onOpenCoreTutorial: (() -> Void)?
    let onOpenPractice: ((HelpTourChapter) -> Void)?
    let onOpenShortcutPractice: (() -> Void)?

    init(
        topics: [HelpTopic] = HelpContent.topics,
        versionLabel: String = HelpContent.versionLabel,
        language: HelpLanguage = .resolved(forVoiceInputLocaleIdentifier: nil),
        keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = [],
        keyboardShortcutProjectChords: [SpecialButtonKeyChord] = [],
        onSetKeyboardShortcutOverride: @escaping (String, SpecialButtonKeyChord?) -> Bool = { _, _ in false },
        onResetKeyboardShortcutOverrides: @escaping () -> Bool = { false },
        onOpenCoreTutorial: (() -> Void)? = nil,
        onOpenPractice: ((HelpTourChapter) -> Void)? = nil,
        onOpenShortcutPractice: (() -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.onOpenCoreTutorial = onOpenCoreTutorial
        self.onOpenPractice = onOpenPractice
        self.onOpenShortcutPractice = onOpenShortcutPractice
        self.versionLabel = versionLabel
        self.language = language
        self.onClose = onClose
        self.keyboardShortcutOverrides = keyboardShortcutOverrides
        self.keyboardShortcutProjectChords = keyboardShortcutProjectChords
        self.onSetKeyboardShortcutOverride = onSetKeyboardShortcutOverride
        self.onResetKeyboardShortcutOverrides = onResetKeyboardShortcutOverrides
        _selectedLanguage = State(initialValue: language)
        _sourceTopics = State(initialValue: topics)
        _displayedTopics = State(initialValue: language.immediateLocalizedTopics(from: topics))
        _translatedTopicCache = State(initialValue: [.english: topics])
        _translatedEntryCache = State(initialValue: [:])
    }

    var body: some View {
        // The same scrim, panel size, tabs and footer button as Settings.
        GeometryReader { proxy in
            let popupLayout = PopupViewportPolicy.primaryEditorLayout(
                compact: horizontalSizeClass == .compact,
                viewport: proxy.size
            )
            ZStack {
                editorInterfaceSettings.palette.overlayScrim
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)

                VStack(alignment: .leading, spacing: popupLayout.stackSpacing) {
                    HelpHeaderView(onClose: onClose)

                    focusedBody(stackSpacing: popupLayout.stackSpacing)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                    closeFooter
                        .padding(.horizontal, popupLayout.footerSupplementalInset)
                        .padding(.bottom, popupLayout.footerSupplementalInset)
                        .frame(minHeight: popupLayout.footerControlHeight)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                }
                .frame(
                    width: popupLayout.panelSize.width - popupLayout.panelInset * 2,
                    height: popupLayout.panelSize.height - popupLayout.panelInset * 2,
                    alignment: .topLeading
                )
                .padding(popupLayout.panelInset)
                .frame(width: popupLayout.panelSize.width, height: popupLayout.panelSize.height)
                .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityIdentifier("screen.help")
                .accessibilityAction(.escape, onClose)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
            if isVersionDetailsPresented {
                HelpVersionDetailsView(groups: HelpVersionCatalog.groups) {
                    isVersionDetailsPresented = false
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
    }

    /// `automaticTranslations` for the focused home, merged over the global app
    /// UI cache with this Help view's own on-device translations.
    private func guideAutomaticTranslations(for language: HelpLanguage) -> [String: String] {
        appUILocalization.automaticTranslations.merging(
            translatedEntryCache[language] ?? [:],
            uniquingKeysWith: { _, new in new }
        )
    }

    private var legalTopics: [HelpTopic] {
        displayedTopics.filter { HelpLegalTopicPolicy.requiresReviewedSource($0) }
    }

    // MARK: Focused Help

    /// HLPTW1029A / HLPLND1103 / HLPPOP1104: five tabs in one panel. Each tab shows
    /// its content directly: the core tour, the hands-on chapters, the keyboard
    /// reference and the two legal documents.
    private func focusedBody(stackSpacing: CGFloat) -> some View {
        HelpFocusedView(
            localization: AppUILocalization(
                language: selectedLanguage,
                automaticTranslations: guideAutomaticTranslations(for: selectedLanguage)
            ),
            stackSpacing: stackSpacing,
            legalTopics: legalTopics.map {
                HelpFocusedLegalTab(id: $0.id, title: $0.title, compactTitleKey: Self.legalTabCompactKey($0.id))
            },
            onOpenTutorial: onOpenCoreTutorial,
            onOpenPractice: onOpenPractice,
            shortcuts: {
                KeyboardShortcutsHelpView(
                    overrides: keyboardShortcutOverrides,
                    projectChords: keyboardShortcutProjectChords,
                    onSetOverride: onSetKeyboardShortcutOverride,
                    onResetAll: onResetKeyboardShortcutOverrides,
                    onStartPractice: onOpenShortcutPractice
                )
            },
            legalDocument: { id in
                if let topic = legalTopics.first(where: { $0.id == id }) {
                    // The documents carry their own page margin; the panel already has one.
                    detailView(for: topic)
                        .environment(\.horizontalSizeClass, .compact)
                        .padding(.horizontal, -HelpLayoutMetrics.horizontalMargin(.compact))
                }
            }
        )
    }

    private static func legalTabCompactKey(_ topicID: String) -> String? {
        switch topicID {
        case "help-privacy-policy": return "help.home.tab.privacy.short"
        case "help-open-source-licenses": return "help.home.tab.licenses.short"
        default: return nil
        }
    }

    private var closeFooter: some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            Text(HelpContent.buildLabel)
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize).monospacedDigit())
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.6))
                .lineLimit(1)
                .accessibilityIdentifier("label.help.footer_version")
            Spacer(minLength: 0)
            SettingsPopupFooterActionButton(
                title: appUILocalization.text("Close"),
                accessibilityID: "button.help.footer_close",
                isProminent: true,
                action: onClose
            )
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
            translatedEntryCache[language] = HelpTranslationCache.cachedAutomaticTranslations(
                for: language,
                sourceTopics: sourceTopics
            ) ?? translatedEntryCache[language] ?? [:]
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

    /// Only the two reviewed legal documents open from Help; every other topic
    /// id stays in the catalog for translation but has no page.
    @ViewBuilder
    private func detailView(for topic: HelpTopic) -> some View {
        switch topic.id {
        case "help-open-source-licenses":
            HelpOpenSourceNoticesView(topic: topic)
        case "help-privacy-policy":
            HelpPrivacyPolicyView(topic: topic)
        default:
            EmptyView()
        }
    }

    private func translateHelpTopics(with session: TranslationSession) async {
        guard let language = pendingTranslationLanguage else { return }
        let entries = HelpTranslationEntry.entries(from: sourceTopics)
        var translatedValues: [String: String] = [:]

        do {
            // Same two contracts as ContentView.translateMissingAppUIStrings,
            // which Help copy used to skip:
            //
            // 1. BATCH. Help ships ~130 entries and several slide descriptions
            //    run past 1,000 characters; one unbatched call fails wholesale
            //    on the first error and leaves the entire screen in English.
            //
            // 2. PLACEHOLDER MASKING. `{token}` template placeholders go
            //    through `AppLanguageTranslationPlaceholderGuard` so the
            //    translator cannot localize the token itself (`{value1}` ->
            //    `{값1}`), which is the cached-corruption bug the guard was
            //    written for. A damaged restoration is dropped, never cached.
            let batchSize = 40
            var startIndex = 0
            while startIndex < entries.count {
                guard pendingTranslationLanguage == language else { return }
                let endIndex = min(startIndex + batchSize, entries.count)
                let batch = Array(entries[startIndex..<endIndex])
                let sourceTextByID = Dictionary(
                    batch.map { ($0.id, $0.text) },
                    uniquingKeysWith: { first, _ in first }
                )
                let requests = batch.map { entry in
                    TranslationSession.Request(
                        sourceText: AppLanguageTranslationPlaceholderGuard
                            .maskedSourceText(entry.text),
                        clientIdentifier: entry.id
                    )
                }
                let responses = try await session.translations(from: requests)
                for response in responses {
                    guard let identifier = response.clientIdentifier,
                          let sourceText = sourceTextByID[identifier],
                          let restored = AppLanguageTranslationPlaceholderGuard
                            .restoredTranslation(response.targetText, source: sourceText),
                          !restored.trimmingCharacters(
                            in: .whitespacesAndNewlines
                          ).isEmpty else {
                        continue
                    }
                    translatedValues[identifier] = restored
                }
                startIndex = endIndex
            }

            let plan = Self.translationTaskCompletionPlan(
                topics: sourceTopics,
                translatedValues: translatedValues
            )
            translatedTopicCache[language] = plan.displayedTopics
            translatedEntryCache[language] = translatedValues
            HelpTranslationCache.store(
                plan.displayedTopics,
                for: language,
                sourceTopics: sourceTopics,
                values: translatedValues
            )
            if selectedLanguage == language {
                displayedTopics = plan.displayedTopics
            }
        } catch {
            // English stays visible when a language pack is missing or the
            // device is offline. Nothing is cached, so the next presentation
            // retries. Previously this branch was silent, which is why a
            // failing translation was indistinguishable from "not wired up".
            helpScreenLogger.error(
                "Help automatic translation failed for \(language.id, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            let plan = Self.translationFailurePlan(for: language, topics: sourceTopics)
            if selectedLanguage == language {
                displayedTopics = plan.displayedTopics
            }
        }

        if pendingTranslationLanguage == language {
            pendingTranslationLanguage = nil
            // Release the session so a later `applyLanguage` can set a fresh
            // configuration and actually re-run this task.
            translationConfiguration = nil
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
}

/// UXD015H B5: one reading-column margin and the Help type steps, so the header,
/// tabs, topic detail, legal rows and tutorial bar share a single left edge.
enum HelpLayoutMetrics {
    /// Reading column 24 on regular width, page margin 16 on compact width.
    static func horizontalMargin(_ sizeClass: UserInterfaceSizeClass?) -> CGFloat {
        sizeClass == .compact ? TaptionDesignMetrics.standardPadding : 24
    }

    /// S2 section-title size (shared section token).
    static var sectionTitleFontSize: CGFloat {
        TaptionTypographyMetrics.sectionTitleFontSize
    }

    /// S4 body: 14 regular with the shared body line spacing.
    static let bodyLineSpacing: CGFloat = TaptionTypographyMetrics.bodyLineSpacing
}

private struct HelpHeaderView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    let onClose: () -> Void

    var body: some View {
        HStack {
            Text(appUILocalization.text(AppUIStrings.helpScreenTitle))
                .taptionPopupTextStyle(.title, palette: editorInterfaceSettings.palette)
                .lineLimit(1)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: TaptionTypographyMetrics.screenTitleFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -(TaptionControlMetrics.minimumTouchTargetHeight - TaptionTypographyMetrics.screenTitleFontSize * 1.3) / 2)
            .accessibilityLabel(appUILocalization.text("Close"))
            .accessibilityIdentifier("button.help.close")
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
                                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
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
            .padding(TaptionDesignMetrics.standardSpacing)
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
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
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
