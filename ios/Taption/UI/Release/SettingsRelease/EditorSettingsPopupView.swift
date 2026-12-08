import Foundation
import SwiftUI
import TaptionThemeKit

struct SettingsInfoPopupContent: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
}

struct EditorSettingsPopupView: View {
    enum Metrics {
        private static let tokens = TaptionDesignTokens.components.settings
        static let panelPadding = CGFloat(tokens.popup.constrainedPanelInset)
        static let rowSpacing: CGFloat = TaptionDesignMetrics.compactSpacing
        static let titleFontSize: CGFloat = TaptionTypographyMetrics.panelTitleFontSize
        static let detailButtonSize: CGFloat = 16
        /// UXD015H C17: the 16 pt info glyph keeps its look; its finger target is 44 pt.
        static let detailButtonHitSize: CGFloat = TaptionControlMetrics.minimumTouchTargetHeight
        static var detailButtonHitInset: CGFloat { (detailButtonHitSize - detailButtonSize) / 2 }
        static let stepButtonWidth = CGFloat(tokens.slider.stepButtonWidth)
        static let stepButtonHeight = CGFloat(tokens.slider.stepButtonHeight)
        static let valueBadgeHeight = CGFloat(tokens.slider.valueBadgeHeight)
        static let sliderControlWidth = CGFloat(tokens.slider.controlWidth)
        static let sliderValueBadgeWidth = CGFloat(tokens.slider.valueBadgeWidth)
        static let footerButtonHeight: CGFloat = 36
        static let compactTabContentHeight: CGFloat = 366
        static let regularTabContentHeight: CGFloat = 420
        // Unified, generous category tab sizing: every tab shares one roomy
        // minimum width and expands equally to fill the selector row, so the
        // tabs read as one consistent set in both compact and regular popups
        // instead of the old 68/96 size-class split.
        static let categoryTabMinWidth: CGFloat = 80
        static let categoryTabSpacing: CGFloat = 8
    }

    enum SettingsCategory: String, CaseIterable, Identifiable {
        case control, display, speech, ai, system
        var id: String { self.rawValue }
        var localizationKey: String {
            switch self {
            case .control: return "settings.category.control"
            case .display: return "settings.category.display"
            case .speech: return "settings.category.speech"
            case .ai: return "settings.category.ai"
            case .system: return "settings.category.system"
            }
        }
        var fallbackLabel: String {
            switch self {
            case .control: return "Control"
            case .display: return "Display"
            case .speech: return "Speech"
            case .ai: return AppUIStrings.settingsCategoryAITitle
            case .system: return "System"
            }
        }
        func localLabel(using loc: AppUILocalization) -> String {
            loc.text(key: localizationKey, source: fallbackLabel)
        }
    }

    let settings: EditorInterfaceSettings
    let isPremiumActive: Bool
    let showsVoiceSettings: Bool
    let showsSpeakerSettings: Bool
    let showsDiagnosticsLogExport: Bool
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    // Owner-approved storage-cleanup UI: installed-model usage + delete-unused.
    var whisperModelStorageSummary = WhisperModelStorageSummary(
        installedModelCount: 0,
        totalInstalledByteCount: 0,
        unusedModelIDs: []
    )
    var onDeleteUnusedWhisperModels: () -> Void = {}
    // The 화자학습 forget button moved with its toggle into the merged
    // 자동 자막 menu's 화자 인식 tab, so Settings no longer routes it.
    let initialCategory: SettingsCategory
    /// Row changes: live preview only. Nothing is persisted until a commit.
    let onChange: (EditorInterfaceSettings) -> Void
    /// Save / Apply: persists the draft. Falls back to `onChange` for hosts
    /// that still treat every change as a commit (tests, previews).
    var onCommit: ((EditorInterfaceSettings) -> Void)? = nil
    var onPreviewTheme: (EditorInterfaceSettings) -> Void = { _ in }
    var onCommitTheme: (EditorInterfaceSettings) -> Void = { _ in }
    var onFactoryReset: () -> Void = {}
    /// Call-time read of the model's settings (stale-prop immunity for
    /// save/dismiss). nil falls back to the view prop.
    var latestSettings: (() -> EditorInterfaceSettings)? = nil
    let onLoadUserDefault: () -> Void
    let onSaveUserDefault: (EditorInterfaceSettings) -> Void
    let onRequestPremiumFeature: (PremiumFeature) -> Void
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onPrepareDiagnosticsLogPackage: () -> Void
    /// Sends the report to PostHog only after this view's non-persisted
    /// consent gate succeeds (BGXPOS1126).
    var onSendBugReport: () -> Void = {}
    var onExportBugReportFile: () -> Void = {}
    var onReviewBugReport: () -> String? = { nil }
    var subtitleLearningCaptions: [SubtitleSegment] = []
    var subtitleLearningSourceRevision = 0
    var subtitleLearningSourceFPS = FrameClockSync.defaultFPS
    var subtitleLearningLanguageTag: String? = nil
    var onApplyWordCorrections: (String?, WordCorrectionNote?) -> Void = { _, _ in }
    var onApplySubtitleLearningProposalBatch: (SubtitleLearningReviewedProposalBatch) -> Bool = {
        _ in false
    }
    var onPrepareEnglishTranslation: () -> Void = {}
    var subtitleLearningLocalModelPresentation: AISettingsLocalModelPresentation = .unavailable
    var onSelectSubtitleLearningLocalModel: (String) -> Void = { _ in }
    var onInstallSubtitleLearningLocalModel: () -> Void = {}
    var onCancelSubtitleLearningLocalModelDownload: () -> Void = {}
    var onDeleteSubtitleLearningLocalModel: () -> Void = {}
    var onSubtitleLearningDraftChanged: (Bool) -> Void = { _ in }
    var onCommitSubtitleLearningDraft: () -> Bool = { true }
    var onDiscardSubtitleLearningDraft: () -> Void = {}
    /// Current saved project package for the external AI opt-in (`FEAT-028`);
    /// `nil` when no saved project is open.
    var externalAIProjectURL: URL?
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.appUILocalization) var appUILocalization
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State var activeInfoPopup: SettingsInfoPopupContent?
    @State var originalSettingsSnapshot: EditorInterfaceSettings?
    @State var isSaveConfirmationPresented = false
    @State var isFactoryResetConfirmationPresented = false
    // The persisted owner remains `TrackpadPreciseScrubRatePolicy`; this is
    // only the slider's immediate SwiftUI presentation value.
    @State var detailSearchRate = TrackpadPreciseScrubRatePolicy.factoryDefaultRate
    @State var bugReportConsentSession = BugReportConsentSession()
    /// PHG1208A01: mirrors the stored usage statistics switch (default on).
    @State var isUsageSharingEnabled = FinalierAnalytics.isUsageSharingEnabled()
    @State var bugReportReviewText: String?
    @State var customThemeDraft: EditorThemeCustomPalette?
    @State var customThemeHexDrafts: [String: String] = [:]
    @State var customThemeEditorSnapshot: EditorInterfaceSettings?
    @State var isCustomThemeEditorPresented = false
    @State var userThemeCatalog: EditorInterfaceUserThemeCatalogDocument = .empty
    @State var isUserThemeNamePromptPresented = false
    @State var userThemeNameDraft = ""
    @State var pendingNewUserThemeName: String?
    @State var userThemeConflictName: String?
    @State var pendingRenameUserThemeID: UUID?
    @State var pendingDeleteUserThemeID: UUID?
    @State var pendingActiveDeleteUserThemeID: UUID?
    @State var userThemeOperationError: String?
    @State var selectedCategory: SettingsCategory = .control
    @State var didApplyInitialNavigation = false
    @StateObject var correctionNoteModel = WordCorrectionNoteEditorViewModel(
        directory: ContentViewModel.wordCorrectionNoteDirectory(),
        defersPersistence: true
    )
    @State var hasSubtitleLearningDraftChanges = false
    // Owner-approved commercial-NLE UX candidate: keyboard shortcuts help.

    private var visibleCategories: [SettingsCategory] {
        // First paid release (2026-11-16): the AI tab only said "Coming soon", so
        // it is left out of the selector. `.ai`, `aiComingSoonContent` and
        // `aiCategoryContent` stay in the source for when it reopens.
        // DEBUG-only `FEAT-028` preview: `-FinalierExternalAIConnectionPreview`
        // shows it again so the connection section can be checked in a
        // simulator build. Release builds keep it closed.
        let categories = SettingsCategory.allCases.filter {
            $0 != .ai || Self.showsExternalAIConnectionPreview
        }
        if showsVoiceSettings {
            return categories
        } else {
            return categories.filter { $0 != .speech }
        }
    }

    private var normalizedSelectedCategory: SettingsCategory {
        if visibleCategories.contains(selectedCategory) {
            return selectedCategory
        }
        return visibleCategories.first ?? .control
    }

    private func normalizeSelectedCategory() {
        let resolved = normalizedSelectedCategory
        if resolved != selectedCategory {
            selectedCategory = resolved
        }
    }

    private var usesCompactPopupLayout: Bool {
        horizontalSizeClass == .compact
    }

    private var tabContentHeight: CGFloat {
        usesCompactPopupLayout ? Metrics.compactTabContentHeight : Metrics.regularTabContentHeight
    }

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette
        let activeCategory = normalizedSelectedCategory
        GeometryReader { proxy in
            let popupLayout = PopupViewportPolicy.primaryEditorLayout(
                compact: usesCompactPopupLayout,
                viewport: proxy.size,
                phoneSheet: UIDevice.current.userInterfaceIdiom == .phone
            )
            ZStack {
            PrimaryEditorPopupScrim(
                color: chromeStyle.overlayScrim,
                onDismiss: requestDismiss
            )

            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(Color.clear)
                    .accessibilityIdentifier("panel.settings")

                VStack(alignment: .leading, spacing: popupLayout.stackSpacing) {
                    header

                    CompactPopupSegmentedControl(
                        items: visibleCategories,
                        selectedItem: activeCategory,
                        title: { $0.localLabel(using: appUILocalization) },
                        showsPremiumBadge: { _ in false },
                        accessibilityIdentifier: {
                            "button.settings.category.\($0.rawValue)"
                        },
                        // Owner 2026-11-07: the AI tab reads as unavailable and opens "Coming soon".
                        isDimmed: { $0 == .ai && !Self.showsExternalAIConnectionPreview },
                        onSelect: { selectedCategory = $0 }
                    )
                    .frame(maxWidth: .infinity, alignment: .center)

                    ScrollView {
                        switch normalizedSelectedCategory {
                            case .control:
                                controlCategoryContent
                            case .display:
                                displayCategoryContent
                            case .speech:
                                speechCategoryContent
                            case .ai:
                                // Owner 2026-11-06: the AI tab is closed for now and shows
                                // only "Coming soon"; `aiCategoryContent` stays in the source.
                                if Self.showsExternalAIConnectionPreview {
                                    aiCategoryContent
                                } else {
                                    aiComingSoonContent
                                }
                            case .system:
                                systemCategoryContent
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    // The bounded panel and pinned footer own the height budget.
                    // Let the scroll body use the remaining space rather than
                    // leave a second flexible gap below a capped viewport.
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(chromeStyle.cardBackground)
                    .clipped()

                    /*
                     CORE UX HOLD: Silence Removal is intentionally disabled for now.
                     삭제 금지: keep the full settings row commented so the feature can return intact later.
                     silenceRemovalRow
                     */
                    footer
                        // The shared layout keeps the footer at the same resting
                        // side inset as every primary popup's content.
                        .padding(.horizontal, popupLayout.footerSupplementalInset)
                        .padding(.bottom, popupLayout.footerSupplementalInset)
                        .frame(minHeight: popupLayout.footerControlHeight)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                }
                // UXD015H: header, tabs and footer must keep the panel width even
                // when a row inside the scroll body is wider than a phone
                // (otherwise the close button and Save slide out of the panel).
                .frame(
                    width: popupLayout.panelSize.width - popupLayout.panelInset * 2,
                    alignment: .topLeading
                )
                .padding(popupLayout.panelInset)
            }
            .frame(
                width: popupLayout.panelSize.width,
                height: popupLayout.panelSize.height,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: chromeStyle)
            .taptionPhoneSheetPlacement(
                isActive: UIDevice.current.userInterfaceIdiom == .phone,
                palette: chromeStyle,
                onDismiss: { requestDismiss() }
            )

            if let activeInfoPopup {
                infoPopupOverlay(activeInfoPopup)
            }
            if bugReportConsentSession.isPresented {
                bugReportConsentOverlay
                    .zIndex(110)
            }
            if isCustomThemeEditorPresented {
                customThemeEditorOverlay
                    .zIndex(105)
            }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.settings")
        .onAppear {
            FinalierAnalytics.screen(.settings)
            onRefreshTemporaryWorkspaceUsage()
            onSubtitleLearningDraftChanged(correctionNoteModel.hasUnsavedChanges)
            userThemeCatalog = EditorInterfaceUserSettingsStore().loadUserThemeCatalog()
            // No user-default auto-apply on entry: it silently overwrote LIVE
            // settings with the stored default whenever this popup
            // (re)appeared — device jsonl showed a fresh Subtitle Slice
            // apply reverting to the stored clip/en-US snapshot ~3s later on
            // a category re-appear. The stored default loads only through
            // the explicit Load button.
            if originalSettingsSnapshot == nil {
                originalSettingsSnapshot = settings.normalized
            }
            if !didApplyInitialNavigation {
                selectedCategory = initialCategory
                didApplyInitialNavigation = true
            }
            normalizeSelectedCategory()
        }
        .onChange(of: showsVoiceSettings) { _, newValue in
            guard !newValue else { return }
            normalizeSelectedCategory()
        }
        .taptionConfirmationMenu(
            uiText("Save changes?"),
            isPresented: Binding(
                get: { isSaveConfirmationPresented },
                set: { presented in
                    // Save clears the flag itself before it commits, so only a
                    // dismissal without Save (scrim or close) reaches here
                    // while the flag is still set: it keeps the former
                    // scrim-tap meaning and leaves without saving.
                    guard !presented, isSaveConfirmationPresented else { return }
                    isSaveConfirmationPresented = false
                    cancelAndDismiss()
                }
            ),
            identifier: "menu.settings.save_changes"
        ) {
            Button(uiText("Save")) {
                isSaveConfirmationPresented = false
                applyDraftSettingsAndDismiss()
            }
            .accessibilityIdentifier("button.settings.save_changes.confirm")
        }
        .taptionConfirmationMenu(
            uiText(AppUIStrings.settingsFactoryResetTitle),
            isPresented: $isFactoryResetConfirmationPresented,
            identifier: "menu.settings.factory_reset"
        ) {
            Button(uiText(AppUIStrings.settingsFactoryResetTitle), role: .destructive) {
                performFactoryReset()
            }
            .accessibilityIdentifier("button.settings.factory_reset.confirm")
            Button(uiText(AppUIStrings.commonCancelTitle), role: .cancel) {}
                .accessibilityIdentifier("button.settings.factory_reset.cancel")
        } message: {
            Text(appUILocalization.text(
                key: "uxd.c1.settings.factory_reset_message",
                source: "All settings return to their factory defaults. Your projects and media are not changed."
            ))
        }
        .taptionTextPromptMenu(
            uiText(AppUIStrings.settingsAccentThemeNamePromptTitle),
            isPresented: Binding(
                get: { isUserThemeNamePromptPresented },
                set: { presented in
                    isUserThemeNamePromptPresented = presented
                    if !presented {
                        userThemeNameDraft = ""
                        pendingRenameUserThemeID = nil
                    }
                }
            ),
            text: $userThemeNameDraft,
            placeholder: uiText(AppUIStrings.settingsAccentThemeNamePlaceholder),
            confirmTitle: uiText(
                pendingRenameUserThemeID == nil
                    ? AppUIStrings.settingsAccentThemeSaveAsThemeTitle
                    : AppUIStrings.settingsAccentThemeRenameTitle
            ),
            cancelTitle: uiText(AppUIStrings.commonCancelTitle),
            isConfirmEnabled: !userThemeNameDraft
                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            identifier: "menu.settings.theme_name"
        ) { name in
            if let renameID = pendingRenameUserThemeID {
                renameUserTheme(id: renameID, name: name)
            } else {
                pendingNewUserThemeName = name
                openCustomThemeEditor()
            }
        }
        .taptionConfirmationMenu(
            uiText(AppUIStrings.settingsAccentThemeMyThemesTitle),
            isPresented: Binding(
                get: { userThemeOperationError != nil },
                set: { if !$0 { userThemeOperationError = nil } }
            )
        ) {
            Button(uiText(AppUIStrings.commonOKTitle), role: .cancel) {
                userThemeOperationError = nil
            }
        } message: {
            Text(userThemeOperationError ?? "")
        }
        .taptionConfirmationMenu(
            uiText(AppUIStrings.settingsAccentThemeDuplicateNameTitle),
            isPresented: Binding(
                get: { userThemeConflictName != nil },
                set: { if !$0 { userThemeConflictName = nil } }
            )
        ) {
            Button(uiText(AppUIStrings.settingsAccentThemeReplaceTitle)) {
                resolveUserThemeConflict(policy: .replace)
            }
            Button(uiText(AppUIStrings.settingsAccentThemeSaveAsCopyTitle)) {
                resolveUserThemeConflict(policy: .saveAsCopy)
            }
            Button(uiText(AppUIStrings.commonCancelTitle), role: .cancel) {
                userThemeConflictName = nil
            }
        } message: {
            Text(uiText(AppUIStrings.settingsAccentThemeDuplicateNameMessage))
        }
        .taptionConfirmationMenu(
            uiText(AppUIStrings.settingsAccentThemeDeleteTitle),
            isPresented: Binding(
                get: { pendingDeleteUserThemeID != nil },
                set: { if !$0 { pendingDeleteUserThemeID = nil } }
            ),
            presenting: pendingDeleteUserThemeID.flatMap { id in
                userThemeCatalog.theme(id: id)
            }
        ) { theme in
            Button(uiText(AppUIStrings.settingsAccentThemeDeleteTitle), role: .destructive) {
                deleteUserTheme(theme)
            }
            Button(uiText(AppUIStrings.commonCancelTitle), role: .cancel) {
                pendingDeleteUserThemeID = nil
            }
        } message: { theme in
            Text(
                appUILocalization.text(
                    AppUIStrings.settingsAccentThemeDeleteMessage,
                    replacements: ["{name}": theme.name]
                )
            )
        }
        .taptionConfirmationMenu(
            uiText(AppUIStrings.settingsAccentThemeDeleteTitle),
            isPresented: Binding(
                get: { pendingActiveDeleteUserThemeID != nil },
                set: { if !$0 { pendingActiveDeleteUserThemeID = nil } }
            ),
            presenting: pendingActiveDeleteUserThemeID.flatMap { id in
                userThemeCatalog.theme(id: id)
            }
        ) { theme in
            TaptionPopupMenu(title: uiText(AppUIStrings.settingsAccentThemeReplaceTitle), systemImage: "paintpalette") {
                Section(uiText(AppUIStrings.settingsAccentThemeDarkGroupTitle)) {
                    ForEach(EditorAccentTheme.darkThemes, id: \.self) { replacement in
                        Button(uiText(accentThemeDisplayName(replacement))) {
                            replaceAndDeleteUserTheme(theme, with: replacement)
                        }
                    }
                }
                Section(uiText(AppUIStrings.settingsAccentThemeLightGroupTitle)) {
                    ForEach(EditorAccentTheme.lightThemes, id: \.self) { replacement in
                        Button(uiText(accentThemeDisplayName(replacement))) {
                            replaceAndDeleteUserTheme(theme, with: replacement)
                        }
                    }
                }
                Section(uiText(AppUIStrings.settingsAccentThemeSplitGroupTitle)) {
                    ForEach(EditorAccentTheme.splitThemes, id: \.self) { replacement in
                        Button(uiText(accentThemeDisplayName(replacement))) {
                            replaceAndDeleteUserTheme(theme, with: replacement)
                        }
                    }
                }
                if userThemeCatalog.themes.contains(where: { $0.id != theme.id }) {
                    Section(uiText(AppUIStrings.settingsAccentThemeMyThemesTitle)) {
                        ForEach(userThemeCatalog.themes.filter { $0.id != theme.id }) { replacement in
                            Button(replacement.name) {
                                replaceAndDeleteUserTheme(theme, with: replacement)
                            }
                        }
                    }
                }
            } label: {
                Text(uiText(AppUIStrings.settingsAccentThemeReplaceTitle))
                    .taptionPopupTextStyle(.action, palette: editorInterfaceSettings.palette)
                    .frame(maxWidth: .infinity, minHeight: TaptionPopupMetrics.rowHeight, alignment: .leading)
            }
            Button(uiText(AppUIStrings.commonCancelTitle), role: .cancel) {
                pendingActiveDeleteUserThemeID = nil
            }
        } message: { _ in
            Text(uiText(AppUIStrings.settingsAccentThemeActiveDeleteBlocked))
        }
    }

    var header: some View {
        HStack {
            Text(uiText(AppUIStrings.settingsPanelTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer()
            // UXD015H C14: the same close control the menu popups carry. It uses
            // the scrim's dismiss path, so unsaved changes still ask first.
            Button(action: requestDismiss) {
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
            .accessibilityLabel(uiText("Close"))
            .accessibilityIdentifier("button.settings.close")
        }
    }

    var footer: some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            TaptionPopupMenu(title: uiText(AppUIStrings.settingsMyDefaultsTitle), systemImage: "slider.horizontal.3") {
                Button(uiText(AppUIStrings.settingsSaveAsUserDefaultTitle)) {
                    saveDraftSettingsAsUserDefault()
                }
                Button(uiText(AppUIStrings.settingsLoadUserDefaultTitle)) {
                    onLoadUserDefault()
                }
            } label: {
                HStack(spacing: TaptionDesignMetrics.microSpacing) {
                    Text(uiText(AppUIStrings.settingsMyDefaultsTitle))
                    Image(systemName: "chevron.down")
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .bold
                        ))
                }
                .font(TaptionButtonFamily.listRowAction.metrics.font())
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.8))
                .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
                .padding(
                    .horizontal,
                    TaptionButtonFamily.listRowAction.metrics.horizontalPadding
                )
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
            }
            .taptionButtonFamilyHitTarget(.touchWidgetAction)
            .accessibilityIdentifier("menu.settings.my_defaults")

            Spacer(minLength: 0)

            // UXD015H C15: Save in Settings applies and stays open (Caption Style
            // saves and closes), so the footer says which state the draft is in.
            Text(appUILocalization.text(
                key: hasUnsavedSettingsChanges
                    ? "uxd.c1.settings.status_unsaved"
                    : "uxd.c1.settings.status_saved",
                source: hasUnsavedSettingsChanges ? "Unsaved changes" : "Saved"
            ))
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .regular
            ))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .layoutPriority(-1)
            .accessibilityIdentifier("label.settings.save_state")

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsSaveTitle),
                accessibilityID: "button.settings.save",
                isProminent: true
            ) {
                applyDraftSettingsKeepingPopupOpen()
            }
            .accessibilityHint(appUILocalization.text(
                key: "uxd.c1.settings.save_hint",
                source: "Applies your changes and keeps Settings open."
            ))

        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// Unsaved draft: live settings differ from the snapshot taken on open, or the
    /// subtitle-learning draft has edits. One truth for the scrim, the close
    /// button and the footer state label.
    var hasUnsavedSettingsChanges: Bool {
        effectiveSettingsForSave.normalized != originalSettingsSnapshot?.normalized
            || hasSubtitleLearningDraftChanges
    }

    /// Scrim tap and close button: ask before leaving with unsaved changes.
    func requestDismiss() {
        if hasUnsavedSettingsChanges {
            isSaveConfirmationPresented = true
        } else {
            onDismiss()
        }
    }

    func performFactoryReset() {
        onFactoryReset()
        detailSearchRate = TrackpadPreciseScrubRatePolicy.factoryDefaultRate
    }

    func cancelAndDismiss() {
        correctionNoteModel.discard()
        onDiscardSubtitleLearningDraft()
        hasSubtitleLearningDraftChanges = false
        onSubtitleLearningDraftChanged(false)
        if let original = originalSettingsSnapshot {
            onChange(original)
        }
        onDismiss()
    }

    var effectiveSettingsForSave: EditorInterfaceSettings {
        // Read the LATEST model settings, not this view's prop: a stale prop at
        // save/dismiss re-applied old values over rows the user had just
        // changed (device jsonl: the scissors mode reverted subtitle→clip ~3s
        // after apply, at the Save tap).
        (latestSettings?() ?? settings).normalized
    }

    /// Persists the draft once. The comparison is against the snapshot taken on
    /// open (the last persisted value), not the live prop, because row changes
    /// have already been previewed into the prop.
    private func commitDraft(_ applied: EditorInterfaceSettings) {
        if applied != originalSettingsSnapshot?.normalized || applied != settings.normalized {
            (onCommit ?? onChange)(applied)
        }
        originalSettingsSnapshot = applied
    }

    func applyDraftSettingsAndDismiss() {
        guard commitSubtitleLearningDraft() else { return }
        commitDraft(effectiveSettingsForSave.normalized)
        onDismiss()
    }

    func saveDraftSettingsAsUserDefault() {
        guard commitSubtitleLearningDraft() else { return }
        let applied = effectiveSettingsForSave.normalized
        commitDraft(applied)
        onSaveUserDefault(applied)
    }

    func applyDraftSettingsKeepingPopupOpen() {
        guard commitSubtitleLearningDraft() else { return }
        commitDraft(effectiveSettingsForSave.normalized)
    }

    @discardableResult
    func commitSubtitleLearningDraft() -> Bool {
        guard onCommitSubtitleLearningDraft(),
              correctionNoteModel.commit() else { return false }
        hasSubtitleLearningDraftChanges = false
        onSubtitleLearningDraftChanged(false)
        return true
    }
}
