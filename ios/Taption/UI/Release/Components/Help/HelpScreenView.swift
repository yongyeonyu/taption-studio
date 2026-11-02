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
    let showsGuideTabs: Bool
    private let showsVoiceMenu: Bool
    /// The new linear Help guide. `nil` (manifest missing or invalid) keeps the
    /// legacy tutorial / reference layout.
    private let guideManifest: HelpGuideManifest?
    /// Opens the generated tutorial sample in the editor. `nil` hides the entry.
    private let onOpenTutorialSample: ((URL) -> Void)?
    let onClose: () -> Void
    var keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = []
    var keyboardShortcutProjectChords: [SpecialButtonKeyChord] = []
    var onSetKeyboardShortcutOverride: (String, SpecialButtonKeyChord?) -> Bool = { _, _ in false }
    var onResetKeyboardShortcutOverrides: () -> Bool = { false }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedTopicID: String
    @State private var selectedStepID: String
    @State private var selectedGuideStepID: String
    @State private var selectedLegalTopicID: String?
    @State private var selectedSection: HelpGuideSection = .mainMenu
    @State private var selectedLanguage: HelpLanguage = .english
    @State private var sourceTopics: [HelpTopic]
    @State private var displayedTopics: [HelpTopic]
    @State private var translatedTopicCache: [HelpLanguage: [HelpTopic]]
    /// Raw on-device translation map (entry id -> translated text) keyed by the
    /// language it was produced for. Mirrors `HelpTranslationCache` on disk so
    /// the guide list's `help.guide.item.<slideID>` titles — which live in this
    /// dict, never on `HelpTopic` — survive view reloads and show translated.
    @State private var translatedEntryCache: [HelpLanguage: [String: String]]
    @State private var pendingTranslationLanguage: HelpLanguage?
    @State private var translationConfiguration: TranslationSession.Configuration?
    @State private var isKeyboardShortcutsPresented = false
    @State private var isVersionDetailsPresented = false
    let onOpenCoreTutorial: (() -> Void)?
    let onOpenPractice: (() -> Void)?

    init(
        topics: [HelpTopic] = HelpContent.topics,
        versionLabel: String = HelpContent.versionLabel,
        language: HelpLanguage = .resolved(forVoiceInputLocaleIdentifier: nil),
        showsVoiceMenu: Bool = true,
        showsGuideTabs: Bool = false,
        automaticTranslations: [String: String] = [:],
        keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = [],
        keyboardShortcutProjectChords: [SpecialButtonKeyChord] = [],
        onSetKeyboardShortcutOverride: @escaping (String, SpecialButtonKeyChord?) -> Bool = { _, _ in false },
        onResetKeyboardShortcutOverrides: @escaping () -> Bool = { false },
        guideManifest: HelpGuideManifest? = HelpGuideShipGate.shippableBundledManifest(),
        onOpenTutorialSample: ((URL) -> Void)? = nil,
        onOpenCoreTutorial: (() -> Void)? = nil,
        onOpenPractice: (() -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.onOpenCoreTutorial = onOpenCoreTutorial
        self.onOpenPractice = onOpenPractice
        // Voice tools are enabled for every build (ProductManager.voiceTools),
        // so Help no longer hides the Voice topic behind the beta surface.
        let filteredTopics = topics
        self.versionLabel = versionLabel
        self.language = language
        self.showsGuideTabs = showsGuideTabs
        self.showsVoiceMenu = showsVoiceMenu
        self.guideManifest = guideManifest
        self.onOpenTutorialSample = onOpenTutorialSample
        self.onClose = onClose
        self.keyboardShortcutOverrides = keyboardShortcutOverrides
        self.keyboardShortcutProjectChords = keyboardShortcutProjectChords
        self.onSetKeyboardShortcutOverride = onSetKeyboardShortcutOverride
        self.onResetKeyboardShortcutOverrides = onResetKeyboardShortcutOverrides
        _selectedTopicID = State(initialValue: showsGuideTabs
            ? HelpGuideSection.mainMenu.topics(
                from: filteredTopics,
                language: language,
                automaticTranslations: automaticTranslations,
                showsVoiceMenu: showsVoiceMenu).first?.id ?? ""
            : filteredTopics.first?.id ?? "")
        _selectedStepID = State(
            initialValue: HelpTutorialCatalog.steps(from: filteredTopics).first?.id ?? ""
        )
        // Internal-channel seam: lets the screenshot/capture automation open the
        // guide on an exact step (`AISS_HELP_GUIDE_STEP=<step id>`); inert in App Store builds.
        let forcedGuideStepID = HelpScreenshotForceState.value("AISS_HELP_GUIDE_STEP")
            .flatMap { id in guideManifest?.steps.contains(where: { $0.id == id }) == true ? id : nil }
        _selectedGuideStepID = State(
            initialValue: forcedGuideStepID ?? guideManifest
                .flatMap { HelpGuideNavigation(manifest: $0).firstStepID } ?? ""
        )
        _selectedLanguage = State(initialValue: language)
        _sourceTopics = State(initialValue: filteredTopics)
        _displayedTopics = State(initialValue: language.immediateLocalizedTopics(from: filteredTopics))
        _translatedTopicCache = State(initialValue: [.english: filteredTopics])
        _translatedEntryCache = State(initialValue: [:])
    }

    var body: some View {
        GeometryReader { proxy in
            let forceCompact = ProcessInfo.processInfo.environment["AISS_FORCE_COMPACT_HELP"] == "1"
            let compact = horizontalSizeClass == .compact || proxy.size.width < 680 || forceCompact

            VStack(spacing: 0) {
                HelpHeaderView(
                    versionLabel: versionLabel,
                    usesGuideSubtitle: !Self.showsFocusedHelp && guideManifest != nil,
                    showsVersion: !Self.showsFocusedHelp,
                    onShowVersions: {
                        isKeyboardShortcutsPresented = false
                        isVersionDetailsPresented = true
                    },
                    onClose: onClose
                )

                // With the guide on a compact layout the Shortcuts button shares
                // the Chapters row (inside the guide) to leave room for the page.
                if Self.showsFocusedHelp || guideManifest == nil || !compact {
                    keyboardShortcutsMenu
                }

                if Self.showsFocusedHelp {
                    focusedBody(compact: compact)
                } else if let guideManifest {
                    guideBody(guideManifest, compact: compact)
                } else if tutorialSteps.isEmpty {
                    if showsGuideTabs { sectionTabs }
                    if compact {
                        compactBody
                    } else {
                        regularBody
                    }
                } else if compact {
                    compactTutorialBody
                } else {
                    regularTutorialBody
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
        .onChange(of: selectedSection) { _, _ in
            selectedTopicID = sectionTopics.first?.id ?? ""
        }
        .overlay {
            if isKeyboardShortcutsPresented {
                KeyboardShortcutsHelpView(
                    onDismiss: { isKeyboardShortcutsPresented = false },
                    overrides: keyboardShortcutOverrides,
                    projectChords: keyboardShortcutProjectChords,
                    onSetOverride: onSetKeyboardShortcutOverride,
                    onResetAll: onResetKeyboardShortcutOverrides
                )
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

    private var sectionTopics: [HelpTopic] {
        showsGuideTabs
            ? selectedSection.topics(
                from: displayedTopics,
                language: selectedLanguage,
                automaticTranslations: guideAutomaticTranslations(for: selectedLanguage),
                showsVoiceMenu: showsVoiceMenu
            )
            : displayedTopics
    }

    /// `automaticTranslations` for the guide list, merged over the global app
    /// UI cache with this Help view's own on-device translations. The global
    /// cache (`appUILocalization.automaticTranslations`) never carries the
    /// `help.guide.item.<slideID>` guide-title keys — those live only in the
    /// Help translation task's `translatedEntryCache` — so without the merge the
    /// guide list reverted to English while the topic bodies translated.
    private func guideAutomaticTranslations(for language: HelpLanguage) -> [String: String] {
        appUILocalization.automaticTranslations.merging(
            translatedEntryCache[language] ?? [:],
            uniquingKeysWith: { _, new in new }
        )
    }

    private var selectedTopic: HelpTopic? {
        sectionTopics.first(where: { $0.id == selectedTopicID }) ?? sectionTopics.first
    }

    // MARK: Tutorial

    /// The ordered tutorial steps, or empty when the catalog has none. Empty
    /// keeps the pre-existing reference layout, so a catalog that cannot be read
    /// degrades instead of showing an empty tutorial.
    private var tutorialSteps: [HelpTutorialStep] {
        HelpTutorialCatalog.steps(from: displayedTopics)
    }

    private var selectedStep: HelpTutorialStep? {
        tutorialSteps.first(where: { $0.id == selectedStepID }) ?? tutorialSteps.first
    }

    private var legalTopics: [HelpTopic] {
        displayedTopics.filter { HelpLegalTopicPolicy.requiresReviewedSource($0) }
    }

    private var selectedLegalTopic: HelpTopic? {
        guard let selectedLegalTopicID else { return nil }
        return legalTopics.first(where: { $0.id == selectedLegalTopicID })
    }

    // MARK: Focused Help

    /// HLPTW1029A: Help shows only the touch-widget and segment-editing chapters.
    /// The linear guide, tutorial and topic reference stay in the bundle, hidden.
    static let showsFocusedHelp = true

    private func focusedBody(compact: Bool) -> some View {
        HelpFocusedView(
            isCompact: compact,
            localization: AppUILocalization(
                language: selectedLanguage,
                automaticTranslations: guideAutomaticTranslations(for: selectedLanguage)
            ),
            shortcutOverrides: keyboardShortcutOverrides,
            hasDetailOverride: selectedLegalTopic != nil,
            onNavigate: { selectedLegalTopicID = nil },
            onOpenTutorial: onOpenCoreTutorial,
            onOpenPractice: onOpenPractice,
            onOpenShortcuts: {
                isVersionDetailsPresented = false
                isKeyboardShortcutsPresented = true
            },
            // Legal documents and the contact list are hidden from the focused
            // help (owner 2026-10-30): only shortcuts and the touch widget remain.
            footer: { EmptyView() },
            detailOverride: {
                if let topic = selectedLegalTopic {
                    VStack(spacing: 0) {
                        legalBackBar
                        detailView(for: topic)
                    }
                }
            }
        )
    }

    // MARK: Guide

    /// The linear guide replaces the tutorial body. Legal documents stay one tap
    /// away exactly as before: their buttons sit under the contents (iPad) or
    /// at the end of the chapter sheet (iPhone) and open in the page area.
    private func guideBody(_ manifest: HelpGuideManifest, compact: Bool) -> some View {
        HelpGuideView(
            manifest: manifest,
            selectedStepID: $selectedGuideStepID,
            isCompact: compact,
            localization: AppUILocalization(
                language: selectedLanguage,
                automaticTranslations: guideAutomaticTranslations(for: selectedLanguage)
            ),
            shortcutOverrides: keyboardShortcutOverrides,
            onOpenSample: onOpenTutorialSample.flatMap { open in
                HelpTutorialSampleMedia.bundledVideoURL().map { url in { open(url) } }
            },
            hasDetailOverride: selectedLegalTopic != nil,
            onNavigate: { selectedLegalTopicID = nil },
            topBarLeading: { keyboardShortcutsButton },
            footer: { guideLegalFooter },
            detailOverride: {
                if let topic = selectedLegalTopic {
                    VStack(spacing: 0) {
                        legalBackBar
                        detailView(for: topic)
                    }
                }
            }
        )
    }

    @ViewBuilder
    private var guideLegalFooter: some View {
        if !legalTopics.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                DividerLine()
                    .frame(height: 1)
                    .padding(.horizontal, TaptionDesignMetrics.snugSpacing)
                    .padding(.vertical, TaptionDesignMetrics.compactSpacing)
                ForEach(legalTopics) { topic in
                    legalButton(topic)
                }
            }
            .padding(.bottom, TaptionDesignMetrics.roomySpacing)
        }
    }

    private var regularTutorialBody: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HelpTutorialStepListView(
                    steps: tutorialSteps,
                    selectedStepID: $selectedStepID
                )
                .frame(maxHeight: .infinity)

                if !legalTopics.isEmpty {
                    DividerLine()
                        .frame(height: 1)
                        .padding(.horizontal, TaptionDesignMetrics.snugSpacing)
                        .padding(.vertical, TaptionDesignMetrics.compactSpacing)

                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(legalTopics) { topic in
                            legalButton(topic)
                        }
                    }
                    .padding(.bottom, TaptionDesignMetrics.roomySpacing)
                }
            }
            .frame(width: 260)

            DividerLine()
                .frame(width: 1)

            VStack(spacing: 0) {
                tutorialContent
                    .frame(maxHeight: .infinity)

                HelpTutorialNavigationView(
                    steps: tutorialSteps,
                    selectedStepID: $selectedStepID,
                    language: selectedLanguage
                )
            }
        }
    }

    private var compactTutorialBody: some View {
        VStack(spacing: 0) {
            HelpTutorialStepListView(
                steps: tutorialSteps,
                selectedStepID: $selectedStepID
            )
            .frame(height: TaptionButtonFamily.listRowAction.metrics.minimumHitHeight
                + 2 * TaptionPopupMetrics.rowSpacing)

            DividerLine()

            VStack(spacing: 0) {
                tutorialContent
                    .frame(maxHeight: .infinity)

                HelpTutorialNavigationView(
                    steps: tutorialSteps,
                    selectedStepID: $selectedStepID,
                    language: selectedLanguage
                )
            }
        }
    }

    @ViewBuilder
    private var tutorialContent: some View {
        if let topic = selectedLegalTopic {
            VStack(spacing: 0) {
                legalBackBar
                detailView(for: topic)
            }
        } else if let step = selectedStep {
            HelpTutorialPageView(
                step: step,
                stepCount: tutorialSteps.count,
                referenceTopics: displayedTopics,
                language: selectedLanguage,
                onOpenTutorialSample: onOpenTutorialSample
            )
        }
    }

    private var legalBackBar: some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return HStack {
            Button {
                selectedLegalTopicID = nil
            } label: {
                HStack(spacing: 6) {
                    Text("<-")
                    Text(Self.showsFocusedHelp
                        ? AppUILocalization(language: selectedLanguage).text(key: "help.focused.legal.back", source: "")
                        : AppUILocalization(language: selectedLanguage)
                            .text(key: "help.tutorial.back", source: "Back to the tutorial"))
                }
                .font(.system(size: metrics.fontSize, weight: metrics.fontWeight))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                .padding(.horizontal, metrics.horizontalPadding)
                .frame(minHeight: metrics.minimumHitHeight)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .taptionSoftControlChrome(border: editorInterfaceSettings.palette.border)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.help.tutorial_back")

            Spacer()
        }
        .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
        .padding(.vertical, TaptionDesignMetrics.compactSpacing)
    }

    private func legalButton(_ topic: HelpTopic) -> some View {
        let selected = topic.id == selectedLegalTopicID
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return Button {
            selectedLegalTopicID = topic.id
        } label: {
            Text(topic.title)
                .font(.system(size: metrics.fontSize, weight: .semibold))
                .foregroundStyle(selected
                    ? editorInterfaceSettings.palette.accentPrimary
                    : editorInterfaceSettings.palette.chromeInk(0.76))
                .fixedSize(horizontal: false, vertical: true)
                // UXD015H P21: the label sits inside the row's own border; the
                // 10 pt outer padding alone put the text against the stroke.
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .frame(maxWidth: .infinity, minHeight: metrics.minimumHitHeight, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: metrics.cornerRadius)
                        .fill(selected
                            ? editorInterfaceSettings.palette.accentPrimary.opacity(0.12)
                            : editorInterfaceSettings.palette.chromeWash(0.025))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: metrics.cornerRadius)
                        .stroke(selected
                            ? editorInterfaceSettings.palette.accentPrimary.opacity(0.78)
                            : editorInterfaceSettings.palette.chromeInk(0.10), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
        .accessibilityIdentifier("button.help.legal.\(topic.id)")
    }

    private var sectionTabs: some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        let palette = editorInterfaceSettings.palette
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                ForEach(HelpGuideSection.allCases, id: \.self) { section in
                    Button {
                        selectedSection = section
                    } label: {
                        // UXD015H C28: the selected tab is a filled chip (accent
                        // fill + on-accent ink), not only a 12% tint.
                        Text(AppUILocalization(language: selectedLanguage)
                            .text(key: section.titleKey, source: ""))
                            .font(.system(size: metrics.fontSize, weight: metrics.fontWeight))
                            .padding(.horizontal, metrics.horizontalPadding)
                            .frame(minHeight: metrics.minimumHitHeight)
                            .foregroundStyle(selectedSection == section
                                ? palette.accentOnPrimary : palette.accentPrimary)
                            .background(selectedSection == section
                                ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
                            .taptionSoftControlChrome(border: selectedSection == section
                                ? palette.accentPrimaryStrongFill : palette.border)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedSection == section ? .isSelected : [])
                    .accessibilityIdentifier("button.help.section.\(section.rawValue)")
                }
            }
            .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
            .padding(.vertical, TaptionPopupMetrics.rowSpacing)
        }
    }

    private var keyboardShortcutsMenu: some View {
        HStack {
            keyboardShortcutsButton
            Spacer(minLength: 0)
        }
        .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
        .padding(.vertical, TaptionPopupMetrics.rowSpacing)
    }

    private var keyboardShortcutsButton: some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        let palette = editorInterfaceSettings.palette
        return Button {
            isVersionDetailsPresented = false
            isKeyboardShortcutsPresented = true
        } label: {
            Label(
                appUILocalization.text(key: "shortcuts.help.menu", source: ""),
                systemImage: "keyboard"
            )
            .font(.system(size: metrics.fontSize, weight: metrics.fontWeight))
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(minHeight: metrics.minimumHitHeight)
            .background(palette.subtleControlFill)
            .taptionSoftControlChrome(border: palette.border)
        }
        .buttonStyle(.plain)
        .accessibilityHint(appUILocalization.text(
            key: AppUIStrings.shortcutsHelpRowActionKey,
            source: AppUIStrings.shortcutsHelpRowAction
        ))
        .accessibilityIdentifier("button.help.keyboard_shortcuts")
    }

    private var regularBody: some View {
        HStack(spacing: 0) {
            HelpTopicListView(
                topics: sectionTopics,
                selectedTopicID: $selectedTopicID,
                isCompact: false
            )
            .frame(width: 260)

            DividerLine()
                .frame(width: 1)

            if let selectedTopic {
                VStack(spacing: 0) {
                    detailView(for: selectedTopic)
                        .frame(maxHeight: .infinity)

                    HelpTopicNavigationControlView(
                        topics: sectionTopics,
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
                topics: sectionTopics,
                selectedTopicID: $selectedTopicID,
                isCompact: true
            )
            .frame(height: TaptionButtonFamily.listRowAction.metrics.minimumHitHeight
                + 2 * TaptionPopupMetrics.rowSpacing)

            DividerLine()

            if let selectedTopic {
                VStack(spacing: 0) {
                    detailView(for: selectedTopic)
                        .frame(maxHeight: .infinity)

                    HelpTopicNavigationControlView(
                        topics: sectionTopics,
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

    @ViewBuilder
    private func detailView(for topic: HelpTopic) -> some View {
        switch topic.id {
        case "help-open-source-licenses":
            HelpOpenSourceNoticesView(topic: topic)
        case "help-privacy-policy":
            HelpPrivacyPolicyView(topic: topic)
        default:
            HelpTopicDetailView(topic: topic, language: selectedLanguage)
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
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let versionLabel: String
    /// The linear guide is shown, so the subtitle describes it.
    var usesGuideSubtitle: Bool = false
    /// The focused help hides the version notes with the other extras.
    var showsVersion: Bool = true
    let onShowVersions: () -> Void
    let onClose: () -> Void

    private var subtitle: String {
        guard usesGuideSubtitle else {
            return appUILocalization.text(AppUIStrings.helpScreenSubtitle)
        }
        let copy = appUILocalization.text(key: "help.guidebook.header.subtitle", source: "")
        return copy.isEmpty
            ? appUILocalization.text(AppUIStrings.helpScreenSubtitle)
            : HelpGuideTokenResolver.resolve(copy)
    }

    var body: some View {
        Group {
            if horizontalSizeClass == .compact {
                compactBody
            } else {
                regularBody
            }
        }
        .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
        .padding(.vertical, TaptionDesignMetrics.standardSpacing)
        .background(editorInterfaceSettings.palette.appBackground)
        .overlay(alignment: .bottom) {
            DividerLine()
        }
    }

    private var titleText: some View {
        Text(appUILocalization.text(AppUIStrings.helpScreenTitle))
            .font(.system(size: TaptionTypographyMetrics.screenTitleFontSize, weight: .semibold))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .lineLimit(1)
    }

    private var subtitleText: some View {
        Text(subtitle)
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.62))
            .lineLimit(2)
    }

    private var regularBody: some View {
        HStack(alignment: .center, spacing: TaptionDesignMetrics.standardSpacing) {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                titleText
                // Hidden in compact height (iPhone landscape) to leave room for the page.
                if verticalSizeClass != .compact {
                    subtitleText
                }
            }

            Spacer(minLength: TaptionDesignMetrics.standardSpacing)

            if showsVersion { versionButton(isCompact: false) }
            closeButton
        }
    }

    /// IPHN019A1: on iPhone portrait the title shares its row only with the
    /// close button; the subtitle and the full version label get their own
    /// lines instead of truncating beside them.
    private var compactBody: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            HStack(alignment: .center, spacing: TaptionDesignMetrics.standardSpacing) {
                titleText
                Spacer(minLength: TaptionDesignMetrics.standardSpacing)
                closeButton
            }
            if verticalSizeClass != .compact {
                subtitleText
            }
            if showsVersion { versionButton(isCompact: true) }
        }
    }

    // UXD015H C30: the version label opens the version details, so it
    // carries an info glyph and a hint instead of looking like static text.
    private func versionButton(isCompact: Bool) -> some View {
        Button(action: onShowVersions) {
            HStack(spacing: TaptionDesignMetrics.microSpacing) {
                Image(systemName: "info.circle")
                    .accessibilityHidden(true)
                Text("\(appUILocalization.text(AppUIStrings.helpVersionTitle)) \(versionLabel)")
                    .lineLimit(isCompact ? 2 : 1)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: isCompact)
            }
            .font(TaptionTypographyMetrics.timecodeFont(
                size: TaptionTypographyMetrics.timecodeFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.82))
            .padding(.horizontal, isCompact ? 0 : TaptionDesignMetrics.compactSpacing)
            .frame(minHeight: isCompact ? TaptionControlMetrics.minimumTouchTargetHeight : 32)
            .background(isCompact ? Color.clear : editorInterfaceSettings.palette.accentPrimary.opacity(0.08))
            .modifier(HelpVersionChrome(
                isVisible: !isCompact,
                border: editorInterfaceSettings.palette.accentPrimary.opacity(0.35)
            ))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(appUILocalization.text(
            key: "uxd.c2.help.version.hint",
            source: "Shows what changed in each version."
        ))
        // Keep the stable identifier used by the device Help smoke test.
        .accessibilityIdentifier("label.help.version")
    }

    // UXD015H C34: same soft chrome and button-family font as the other
    // popup footers instead of a square, bold one-off.
    private var closeButton: some View {
        Button(action: onClose) {
            Text(appUILocalization.text(AppUIStrings.helpCloseTitle))
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .padding(.horizontal, TaptionButtonFamily.listRowAction.metrics.horizontalPadding)
                .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.help.close")
    }
}

/// The boxed version badge belongs to the regular header; the compact header
/// shows the same button as a plain line.
private struct HelpVersionChrome: ViewModifier {
    let isVisible: Bool
    let border: Color

    func body(content: Content) -> some View {
        if isVisible {
            content.taptionSoftControlChrome(border: border)
        } else {
            content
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

private struct HelpTopicListView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    let topics: [HelpTopic]
    @Binding var selectedTopicID: String
    let isCompact: Bool

    var body: some View {
        Group {
            if isCompact {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        ForEach(topics) { topic in
                            topicButton(topic)
                        }
                    }
                    .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                    .padding(.vertical, TaptionPopupMetrics.rowSpacing)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    // Upper section: Scrollable regular help topics
                    ScrollView {
                        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                            Text(appUILocalization.text(AppUIStrings.helpTopicsTitle))
                                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.48))
                                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                                .padding(.top, TaptionDesignMetrics.standardSpacing)

                            ForEach(topics.filter { !isLegalTopic($0) }) { topic in
                                topicButton(topic)
                            }
                        }
                        .padding(.bottom, TaptionDesignMetrics.standardPadding)
                    }

                    Spacer()

                    // Lower section: Sticky bottom for legal documents
                    DividerLine()
                        .frame(height: 1)
                        .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                        .padding(.vertical, TaptionDesignMetrics.compactSpacing)

                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                        ForEach(topics.filter { isLegalTopic($0) }) { topic in
                            topicButton(topic)
                        }
                    }
                    .padding(.bottom, TaptionDesignMetrics.standardPadding)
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
        .padding(.horizontal, isCompact ? 0 : TaptionDesignMetrics.standardSpacing)
        .accessibilityIdentifier("button.help.topic.\(topic.id)")
    }

    private func compactTopicLabel(_ topic: HelpTopic, selected: Bool) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return topicTitle(topic, selected: selected, size: metrics.fontSize)
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(minHeight: metrics.minimumHitHeight)
            .background(topicBackground(selected: selected))
            .overlay(topicBorder(selected: selected))
    }

    private func regularTopicLabel(_ topic: HelpTopic, selected: Bool) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return topicTitle(topic, selected: selected, size: metrics.fontSize)
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(maxWidth: .infinity, minHeight: metrics.minimumHitHeight, alignment: .leading)
            .background(topicBackground(selected: selected))
            .overlay(topicBorder(selected: selected))
    }

    private func topicTitle(_ topic: HelpTopic, selected: Bool, size: CGFloat) -> some View {
        Text(topic.title)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(selected ? editorInterfaceSettings.palette.accentPrimary : editorInterfaceSettings.palette.chromeInk(0.76))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func topicBackground(selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: TaptionButtonFamily.listRowAction.metrics.cornerRadius)
            .fill(selected ? editorInterfaceSettings.palette.accentPrimary.opacity(0.12) : editorInterfaceSettings.palette.chromeWash(0.025))
    }

    private func topicBorder(selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: TaptionButtonFamily.listRowAction.metrics.cornerRadius)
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
            ] + topic.slides.flatMap { slide in
                [
                    HelpTranslationEntry(id: slideDescriptionID(slide), text: slide.description),
                    // Guide-list slide titles (`help.guide.item.<slideID>`) are
                    // resolved through `automaticTranslations`, not from `HelpTopic`,
                    // so they must be their own translatable entry or the guide
                    // stays English while the topic bodies translate.
                    HelpTranslationEntry(
                        id: "help.guide.item.\(slide.id)",
                        text: AppUILocalization.english.text(
                            key: "help.guide.item.\(slide.id)",
                            source: topic.title
                        )
                    )
                ]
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
struct HelpRecordedEditorReplayView: View {
    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let directory: URL
    let language: HelpLanguage
    /// Trackpad gestures drawn over the clip. Empty keeps the generic position dot.
    var gestureKinds: [HelpGestureOverlayKind] = []
    @State private var frameIndex = 0
    @State private var renderedFrame = 0
    @State private var image: UIImage?
    @State private var isPlaying = true
    @State private var replayGeneration = 0
    @State private var dragStartFrame: Int?
    @GestureState private var isDragging = false
    @State private var failed = false
    @FocusState private var keyboardFocused: Bool

    private var localization: AppUILocalization { AppUILocalization(language: language) }

    /// Number of captured `frame-NNN.jpg` images in `directory`, discovered at
    /// runtime. A 12-frame Task-3 capture and the legacy 120-frame recording
    /// both play correctly; `0` only happens before `matches` would have gated
    /// this view out, in which case playback simply holds frame 0.
    private var frameCount: Int {
        max(1, HelpRecordedEditorPlaybackPolicy.availableFrameCount(in: directory))
    }

    /// Highest valid frame index (`frameCount - 1`). Used by the position dot,
    /// drag scrubbing, slider range, and Home/End key seeks so a 12-frame
    /// capture and the legacy 120-frame recording both stay in bounds.
    private var lastFrame: Int { frameCount - 1 }

    var body: some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        let palette = settings.palette
        VStack(spacing: TaptionPopupMetrics.rowSpacing) {
            if failed {
                HelpTouchWidgetGestureIllustration(slideID: "help-touch-widget-slide-1")
            } else {
                GeometryReader { proxy in
                    ZStack {
                        if let image, !gestureKinds.isEmpty {
                            Image(uiImage: image).resizable().scaledToFit()
                            HelpGestureOverlayView(
                                kinds: gestureKinds,
                                imageRect: HelpGestureOverlayPolicy.fittedImageRect(
                                    imageSize: image.size, in: proxy.size),
                                isAnimating: isPlaying && scenePhase == .active,
                                language: language
                            )
                        } else if let image {
                            Image(uiImage: image).resizable().scaledToFit()
                            Circle()
                                .stroke(palette.accentPrimary, lineWidth: TaptionDesignMetrics.standardBorderWidth)
                                .frame(width: proxy.size.width * 0.035, height: proxy.size.width * 0.035)
                                .position(x: proxy.size.width * (0.15 + 0.6 * Double(renderedFrame) / Double(lastFrame)),
                                          y: proxy.size.height * 0.72)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        } else {
                            ProgressView()
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .updating($isDragging) { _, active, _ in active = true }
                        .onChanged { value in
                            if dragStartFrame == nil {
                                isPlaying = false
                                dragStartFrame = renderedFrame
                                keyboardFocused = true
                            }
                            frameIndex = HelpRecordedEditorPlaybackPolicy.clampedFrame(
                                (dragStartFrame ?? renderedFrame)
                                + Int((value.translation.width / max(1, proxy.size.width) * Double(lastFrame)).rounded()),
                                frameCount: frameCount)
                        }
                        .onEnded { _ in dragStartFrame = nil })
                }
                .aspectRatio(820.0 / 1180.0, contentMode: .fit)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(localization.text(key: "help.recorded.frame", source: ""))
                .accessibilityValue(String(renderedFrame))
                .accessibilityIdentifier("image.help.recorded_ui")
                .accessibilityAdjustableAction { direction in
                    seek(renderedFrame + (direction == .increment ? 1 : -1))
                }
                .focusable()
                .focused($keyboardFocused)
                .onKeyPress(.leftArrow) { seek(renderedFrame - 1); return .handled }
                .onKeyPress(.rightArrow) { seek(renderedFrame + 1); return .handled }
                .onKeyPress(.home) { seek(0); return .handled }
                .onKeyPress(.end) { seek(lastFrame); return .handled }

                Slider(value: Binding(get: { Double(renderedFrame) }, set: { seek(Int($0)) }),
                       in: 0...Double(lastFrame), step: 1,
                       onEditingChanged: { _ in isPlaying = false })
                    .tint(palette.accentPrimary)
                    .accessibilityLabel(localization.text(key: "help.recorded.frame", source: ""))
                    .accessibilityIdentifier("slider.help.recorded_frame")
                HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                    Button {
                        frameIndex = 0
                        isPlaying = true
                        replayGeneration &+= 1
                    } label: {
                        Text(localization.text(key: "help.recorded.replay", source: ""))
                            .padding(.horizontal, metrics.horizontalPadding)
                            .frame(minHeight: metrics.minimumHitHeight)
                            .background(palette.subtleControlFill)
                            .taptionSoftControlChrome(border: palette.border)
                    }
                    .accessibilityIdentifier("button.help.recorded_replay")
                    Button {
                        seek(renderedFrame)
                    } label: {
                        Text(localization.text(key: "help.recorded.pause", source: ""))
                            .padding(.horizontal, metrics.horizontalPadding)
                            .frame(minHeight: metrics.minimumHitHeight)
                            .background(palette.subtleControlFill)
                            .taptionSoftControlChrome(border: palette.border)
                    }
                    .accessibilityIdentifier("button.help.recorded_pause")
                }
                .font(.system(size: metrics.fontSize, weight: metrics.fontWeight))
                .buttonStyle(.plain)
                .foregroundStyle(palette.accentPrimary)
                Text(localization.text(key: "help.recorded.notice", source: ""))
                    .font(.system(size: metrics.fontSize))
                    .foregroundStyle(palette.chromeInk(0.72))
            }
        }
        .onAppear { if reduceMotion { isPlaying = false } }
        .onDisappear { isPlaying = false }
        .onChange(of: isDragging) { _, active in
            if !active { dragStartFrame = nil }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { isPlaying = false }
        }
        .onChange(of: reduceMotion) { _, _ in isPlaying = false }
        .task(id: replayGeneration) {
            let start = ProcessInfo.processInfo.systemUptime
            while isPlaying && !Task.isCancelled {
                let now = ProcessInfo.processInfo.systemUptime
                let nextTick = floor((now - start) * 12) + 1
                let delay = max(0, start + nextTick / 12 - now)
                do { try await Task.sleep(for: .seconds(delay)) }
                catch { return }
                guard isPlaying, scenePhase == .active, !Task.isCancelled else { return }
                frameIndex = HelpRecordedEditorPlaybackPolicy.frame(
                    at: ProcessInfo.processInfo.systemUptime - start,
                    frameCount: frameCount)
            }
        }
        .task(id: frameIndex) {
            let requested = frameIndex
            let url = directory.appendingPathComponent(String(format: "frame-%03d.jpg", requested))
            // Only the selected frame is read; no 120-image decoded cache.
            // Read and JPEG-decode off-main so the next render does not decode.
            let decoded = await Task.detached(priority: .userInitiated) {
                (try? Data(contentsOf: url)).flatMap { UIImage(data: $0)?.preparingForDisplay() }
            }.value
            guard !Task.isCancelled, requested == frameIndex else { return }
            guard let decoded else {
                failed = true
                isPlaying = false
                return
            }
            image = decoded
            renderedFrame = requested
            #if DEBUG
            if ProcessInfo.processInfo.environment["AISS_HELP_RECORDING_TRACE"] == "1" {
                AutomationLogger.shared.log("help_recorded_ui_frame", fields: [
                    "frame": .int(requested),
                    "uptime": .double(ProcessInfo.processInfo.systemUptime),
                    "status": .string("published_not_display_ack")
                ])
            }
            #endif
        }
    }

    private func seek(_ frame: Int) {
        isPlaying = false
        frameIndex = HelpRecordedEditorPlaybackPolicy.clampedFrame(frame, frameCount: frameCount)
    }
}

struct HelpTopicDetailView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    let topic: HelpTopic
    var language: HelpLanguage? = nil

    var body: some View {
        localSlidesView
            .accessibilityIdentifier("panel.help.topic_detail")
    }

    /// The slide's own name, authored in `Language/screens/help.json` as
    /// `help.guide.item.<slideID>` — the same key the guide's section list uses,
    /// so one string serves both. Empty (never a placeholder) when a slide has
    /// no title yet, which keeps un-titled slides on today's layout.
    private func slideTitle(for slide: HelpSlide) -> String {
        let key = "help.guide.item.\(slide.id)"
        guard let language else { return appUILocalization.text(key: key, source: "") }
        return AppUILocalization(language: language).text(key: key, source: "")
    }

    /// Localized label for a slide's fine-grained `group` key. The reader sees
    /// `help.group.<key>`, never the raw key. `appUILocalization` already carries
    /// the on-device translations for non-Korean languages.
    private func groupHeader(for groupKey: String) -> some View {
        Text(appUILocalization.text(key: "help.group.\(groupKey)", source: groupKey))
            .font(.system(size: HelpLayoutMetrics.sectionTitleFontSize, weight: .semibold))
            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
            .padding(.bottom, TaptionDesignMetrics.microSpacing)
            .accessibilityAddTraits(.isHeader)
    }

    /// Resolves the captured-frame bundle for a slide when a real UI clip exists
    /// (Task 3), else `nil`. Korean reuses the `…KO` bundle; only the shipping
    /// blue palette captures frames, so the gate also fails closed on white mode
    /// and non-blue palettes. Delegates to `HelpRecordedEditorPlaybackPolicy`
    /// so the legacy root-level recording and per-slide `Slides/<slideID>`
    /// bundles are both handled in one place.
    private static func helpRecordedEditorDirectory(
        for slideID: String, language: HelpLanguage?,
        paletteIdentity: String, whiteModeEnabled: Bool
    ) -> URL? {
        // `bundleURL` takes a non-optional language. A nil caller language
        // resolves to `.english` — the same default the replay view below
        // applies — so both paths pick the same `HelpNatureBlue` bundle.
        HelpRecordedEditorPlaybackPolicy.bundleURL(
            for: slideID, language: language ?? .english,
            paletteIdentity: paletteIdentity, whiteModeEnabled: whiteModeEnabled)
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
            LazyVStack(alignment: .leading, spacing: TaptionDesignMetrics.standardPadding) {
                // Topic Summary Section
                if !topic.summary.isEmpty {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                    Text(topic.summary)
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                        .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                }
                .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
                .padding(.top, TaptionDesignMetrics.standardPadding)
                .padding(.bottom, TaptionDesignMetrics.compactSpacing)
                }

                // Slide cards — numbered sub-points that keep each consolidated
                // category readable as a compact, grouped step list.
                ForEach(Array(topic.slides.enumerated()), id: \.element.id) { index, slide in
                    // Fine-grained sub-category header (2026-09-17). Slides carry
                    // an optional `group` key authored in `Language/screens/help*.json`;
                    // a header is shown whenever the group changes so a 34-slide
                    // topic reads as small labelled sections instead of a wall.
                    let previousGroup = index > 0 ? topic.slides[index - 1].group : nil
                    if let group = slide.group, group != previousGroup {
                        groupHeader(for: group)
                            .padding(.top, TaptionDesignMetrics.compactSpacing)
                    }

                    // Resolve the illustrative screenshot for this slide. `nil`
                    // when the slide has no `imageName` OR the asset is not in the
                    // bundle yet — both fall back to the text-only card below, so
                    // the layout is identical to today until the PNG is added.
                    let slideImage = resolvedImage(for: slide)

                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(TaptionTypographyMetrics.timecodeFont(
                                size: TaptionTypographyMetrics.timecodeFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.9))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(editorInterfaceSettings.palette.accentPrimary.opacity(0.10)))
                            .overlay(Circle().stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.35), lineWidth: 1))
                            .padding(.top, TaptionDesignMetrics.hairlineSpacing)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 0) {
                            // Owner 2026-09-16: a one-line name per slide. The
                            // numbered description alone made a topic read as a
                            // wall of text — with a label the reader can scan
                            // for the feature they came for. Empty when the
                            // slide has no authored title, so slides without one
                            // keep today's layout exactly.
                            if !slideTitle(for: slide).isEmpty {
                                Text(slideTitle(for: slide))
                                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.95))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.bottom, TaptionDesignMetrics.tightSpacing)
                            }

                            if HelpFeatureAnimationPolicy.scene(for: slide.id) != nil {
                                // Owner 2026-09-16: a drawn before/after
                                // animation — the slide shows the action
                                // happening and then parks on the result, so
                                // the reader sees the difference instead of
                                // reading about it.
                                HelpFeatureAnimationView(slideID: slide.id)

                                Text(slide.description)
                                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                                    .foregroundStyle(
                                        editorInterfaceSettings.palette
                                            .chromeInk(0.92)
                                    )
                                    .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                                    .frame(
                                        maxWidth: .infinity,
                                        alignment: .leading
                                    )
                            } else if let directory = Self.helpRecordedEditorDirectory(
                                for: slide.id, language: language,
                                paletteIdentity: editorInterfaceSettings.paletteIdentity,
                                whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled) {
                                // Task 3 (2026-09-17): any slide with a real
                                // captured UI clip — the 12-frame per-slide
                                // bundle or the legacy 120-frame recording —
                                // plays back frame-by-frame, visually identical
                                // to the reader's actual app screen.
                                HelpRecordedEditorReplayView(directory: directory, language: language ?? .english)
                                    .id(directory)
                                    .padding(.bottom, TaptionPopupMetrics.rowSpacing)

                                Text(slide.description)
                                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                                    .foregroundStyle(
                                        editorInterfaceSettings.palette
                                            .chromeInk(0.92)
                                    )
                                    .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                                    .frame(
                                        maxWidth: .infinity,
                                        alignment: .leading
                                    )
                            } else if slide.id.hasPrefix("help-touch-widget-slide-") {
                                // Touch-widget slides that are not yet captured
                                // fall back to the gesture illustration (back-compat).
                                HelpTouchWidgetGestureIllustration(slideID: slide.id)
                                    .padding(.bottom, TaptionDesignMetrics.standardSpacing)

                                Text(slide.description)
                                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                                    .foregroundStyle(
                                        editorInterfaceSettings.palette
                                            .chromeInk(0.92)
                                    )
                                    .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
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
                                    .padding(.bottom, TaptionDesignMetrics.relaxedSpacing)

                                Text(slide.description)
                                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.9))
                                    .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                                    .padding(.horizontal, TaptionDesignMetrics.microSpacing)
                                    // The image already announces the slide text
                                    // via its accessibilityLabel; hide the caption
                                    // so VoiceOver does not read it twice.
                                    .accessibilityHidden(true)
                            } else {
                                // Text-Only Gradient Card Layout (e.g. Shortcuts, Privacy, License)
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(slide.description)
                                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.92))
                                        .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                                }
                                .padding(.all, TaptionDesignMetrics.relaxedSpacing)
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
                    .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("help.slide.\(slide.id)")
                }
            }
            .padding(.bottom, TaptionDesignMetrics.largeSpacing)
        }
        .background(
            editorInterfaceSettings.palette.scrollSurface(
                replacingDark: editorInterfaceSettings.palette.appBackground
            )
        )
    }
}


/// Bottom bar for the tutorial: a progress readout plus previous/next. The
/// tutorial is a sequence, so unlike the topic list these buttons always mean
/// "the step before" and "the step after".
struct HelpTutorialNavigationView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let steps: [HelpTutorialStep]
    @Binding var selectedStepID: String
    let language: HelpLanguage

    private var currentIndex: Int? {
        steps.firstIndex(where: { $0.id == selectedStepID })
    }

    var body: some View {
        HStack(spacing: TaptionDesignMetrics.standardSpacing) {
            navButton(
                isPrevious: true,
                enabled: (currentIndex ?? 0) > 0,
                identifier: "button.help.tutorial.prev"
            ) {
                if let currentIndex, currentIndex > 0 {
                    selectedStepID = steps[currentIndex - 1].id
                }
            }

            Spacer(minLength: 0)

            if let currentIndex {
                // A numeric readout, not translatable copy.
                Text(verbatim: "\(currentIndex + 1) / \(steps.count)")
                    .font(TaptionTypographyMetrics.timecodeFont(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.6))
                    .accessibilityIdentifier("label.help.tutorial_progress")
            }

            Spacer(minLength: 0)

            navButton(
                isPrevious: false,
                enabled: (currentIndex ?? 0) + 1 < steps.count,
                identifier: "button.help.tutorial.next"
            ) {
                if let currentIndex, currentIndex + 1 < steps.count {
                    selectedStepID = steps[currentIndex + 1].id
                }
            }
        }
        .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
        .padding(.vertical, TaptionDesignMetrics.compactSpacing)
        .background(editorInterfaceSettings.palette.appBackground)
        .overlay(alignment: .top) {
            DividerLine()
        }
    }

    private func navButton(
        isPrevious: Bool,
        enabled: Bool,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        let key = isPrevious ? "help.tutorial.previous" : "help.tutorial.next"
        let source = isPrevious ? "Previous" : "Next"
        return Button(action: action) {
            HStack(spacing: 6) {
                if isPrevious { Text("<-") }
                Text(AppUILocalization(language: language).text(key: key, source: source))
                if !isPrevious { Text("->") }
            }
            .font(TaptionPopupTextRole.action.font)
            .foregroundStyle(enabled
                ? editorInterfaceSettings.palette.accentPrimary
                : editorInterfaceSettings.palette.chromeInk(0.25))
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(minHeight: metrics.minimumHitHeight)
            .background(editorInterfaceSettings.palette.chromeWash(0.04))
            .overlay(
                RoundedRectangle(cornerRadius: metrics.cornerRadius)
                    .stroke(enabled
                        ? editorInterfaceSettings.palette.accentPrimary.opacity(0.35)
                        : editorInterfaceSettings.palette.chromeInk(0.1), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier(identifier)
    }
}

private struct HelpTopicNavigationControlView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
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
                    Text(AppUILocalization(language: language).text(key: "help.guide.previous", source: ""))
                }
                .font(TaptionPopupTextRole.action.font)
                .foregroundStyle(currentIndex == 0 ? editorInterfaceSettings.palette.chromeInk(0.25) : editorInterfaceSettings.palette.accentPrimary)
                .padding(.horizontal, TaptionButtonFamily.listRowAction.metrics.horizontalPadding)
                .frame(minHeight: TaptionButtonFamily.listRowAction.metrics.minimumHitHeight)
                .background(editorInterfaceSettings.palette.chromeWash(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: TaptionButtonFamily.listRowAction.metrics.cornerRadius)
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
                    Text(AppUILocalization(language: language).text(key: "help.guide.next", source: ""))
                    Text("->")
                }
                .font(TaptionPopupTextRole.action.font)
                .foregroundStyle(currentIndex == (topics.count - 1) ? editorInterfaceSettings.palette.chromeInk(0.25) : editorInterfaceSettings.palette.accentPrimary)
                .padding(.horizontal, TaptionButtonFamily.listRowAction.metrics.horizontalPadding)
                .frame(minHeight: TaptionButtonFamily.listRowAction.metrics.minimumHitHeight)
                .background(editorInterfaceSettings.palette.chromeWash(0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: TaptionButtonFamily.listRowAction.metrics.cornerRadius)
                        .stroke(currentIndex == (topics.count - 1) ? editorInterfaceSettings.palette.chromeInk(0.1) : editorInterfaceSettings.palette.accentPrimary.opacity(0.35), lineWidth: 1)
                )
            }
            .disabled(currentIndex == (topics.count - 1))
            .accessibilityIdentifier("button.help.navigate.next")
        }
        .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
        .padding(.vertical, TaptionDesignMetrics.compactSpacing)
        .background(editorInterfaceSettings.palette.appBackground)
        .overlay(alignment: .top) {
            DividerLine()
        }
    }
}
