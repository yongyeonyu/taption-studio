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
    @State private var selectedLegalTopicID: String?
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
    @State private var isKeyboardShortcutsPresented = false
    @State private var isVersionDetailsPresented = false
    let onOpenCoreTutorial: (() -> Void)?
    let onOpenPractice: ((HelpTourChapter) -> Void)?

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
        onClose: @escaping () -> Void
    ) {
        self.onOpenCoreTutorial = onOpenCoreTutorial
        self.onOpenPractice = onOpenPractice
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
        GeometryReader { proxy in
            let forceCompact = ProcessInfo.processInfo.environment["AISS_FORCE_COMPACT_HELP"] == "1"
            let compact = horizontalSizeClass == .compact || proxy.size.width < 680 || forceCompact

            VStack(spacing: 0) {
                HelpHeaderView(
                    versionLabel: versionLabel,
                    showsVersion: false,
                    onShowVersions: {
                        isKeyboardShortcutsPresented = false
                        isVersionDetailsPresented = true
                    },
                    onClose: onClose
                )

                keyboardShortcutsMenu

                focusedBody(compact: compact)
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

    private var selectedLegalTopic: HelpTopic? {
        guard let selectedLegalTopicID else { return nil }
        return legalTopics.first(where: { $0.id == selectedLegalTopicID })
    }

    // MARK: Focused Help

    /// HLPTW1029A / HLPLND1103: Help is the tutorial home (core tour, hands-on
    /// chapters, Shortcuts) plus the legal documents and version notes.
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
            footer: { legalFooter },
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
    private var legalFooter: some View {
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

    private var legalBackBar: some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return HStack {
            Button {
                selectedLegalTopicID = nil
            } label: {
                HStack(spacing: 6) {
                    Text("<-")
                    Text(AppUILocalization(language: selectedLanguage).text(key: "help.focused.legal.back", source: ""))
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
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let versionLabel: String
    /// The focused help hides the version notes with the other extras.
    var showsVersion: Bool = true
    let onShowVersions: () -> Void
    let onClose: () -> Void

    private var subtitle: String {
        appUILocalization.text(AppUIStrings.helpScreenSubtitle)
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
