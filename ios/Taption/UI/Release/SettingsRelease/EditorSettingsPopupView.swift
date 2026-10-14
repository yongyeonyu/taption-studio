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
        static let stepButtonWidth = CGFloat(tokens.slider.stepButtonWidth)
        static let stepButtonHeight = CGFloat(tokens.slider.stepButtonHeight)
        static let valueBadgeHeight = CGFloat(tokens.slider.valueBadgeHeight)
        static let sliderControlWidth = CGFloat(tokens.slider.controlWidth)
        static let sliderValueBadgeWidth = CGFloat(tokens.slider.valueBadgeWidth)
        static let footerButtonHeight: CGFloat = 29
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
    let onChange: (EditorInterfaceSettings) -> Void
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
    /// Opens Mail only after this view's non-persisted consent gate succeeds.
    var onShareBugReport: (CGRect) -> Void = { _ in }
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
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.appUILocalization) var appUILocalization
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State var activeInfoPopup: SettingsInfoPopupContent?
    @State var originalSettingsSnapshot: EditorInterfaceSettings?
    @State var isSaveConfirmationPresented = false
    // The persisted owner remains `TrackpadPreciseScrubRatePolicy`; this is
    // only the slider's immediate SwiftUI presentation value.
    @State var detailSearchRate = TrackpadPreciseScrubRatePolicy.factoryDefaultRate
    @State var bugReportShareAnchor: CGRect = .zero
    @State var bugReportConsentSession = BugReportConsentSession()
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
        if showsVoiceSettings {
            return SettingsCategory.allCases
        } else {
            return SettingsCategory.allCases.filter { $0 != .speech }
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
                viewport: proxy.size
            )
            ZStack {
            PrimaryEditorPopupScrim(
                color: chromeStyle.overlayScrim,
                onDismiss: {
                    let changed = effectiveSettingsForSave.normalized != originalSettingsSnapshot?.normalized
                        || hasSubtitleLearningDraftChanges
                    if changed {
                        isSaveConfirmationPresented = true
                    } else {
                        onDismiss()
                    }
                }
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
                                aiCategoryContent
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
                .padding(popupLayout.panelInset)
            }
            .frame(
                width: popupLayout.panelSize.width,
                height: popupLayout.panelSize.height,
                alignment: .topLeading
            )
            .taptionMainScreenPopupChrome(palette: chromeStyle)

            if let activeInfoPopup {
                infoPopupOverlay(activeInfoPopup)
            }
            if isSaveConfirmationPresented {
                ZStack {
                    chromeStyle.overlayScrim
                        .ignoresSafeArea()
                        .onTapGesture {
                            cancelAndDismiss()
                        }

                    VStack(spacing: 20) {
                        Text(uiText("Save changes?"))
                            .font(.system(
                                size: TaptionTypographyMetrics.screenTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(chromeStyle.primaryText)

                        Button(action: {
                            applyDraftSettingsAndDismiss()
                            isSaveConfirmationPresented = false
                        }) {
                            Text(uiText("Save"))
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(chromeStyle.accentOnPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(chromeStyle.accentPrimaryStrongFill)
                                .clipShape(
                                    RoundedRectangle(
                                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                                        style: .continuous
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20)
                    .frame(width: 240)
                    .taptionMainScreenPopupChrome(palette: chromeStyle)
                }
                .zIndex(100)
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
        .alert(
            uiText(AppUIStrings.settingsAccentThemeNamePromptTitle),
            isPresented: $isUserThemeNamePromptPresented
        ) {
            TextField(
                uiText(AppUIStrings.settingsAccentThemeNamePlaceholder),
                text: $userThemeNameDraft
            )
            Button(uiText(AppUIStrings.commonCancelTitle), role: .cancel) {
                userThemeNameDraft = ""
                pendingRenameUserThemeID = nil
            }
            Button(uiText(
                pendingRenameUserThemeID == nil
                    ? AppUIStrings.settingsAccentThemeSaveAsThemeTitle
                    : AppUIStrings.settingsAccentThemeRenameTitle
            )) {
                if let renameID = pendingRenameUserThemeID {
                    renameUserTheme(id: renameID, name: userThemeNameDraft)
                } else {
                    pendingNewUserThemeName = userThemeNameDraft
                    userThemeNameDraft = ""
                    openCustomThemeEditor()
                }
            }
            .disabled(userThemeNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text(uiText(AppUIStrings.settingsAccentThemeNamePlaceholder))
        }
        .alert(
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
        .alert(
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
        .alert(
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
        }
    }

    var footer: some View {
        HStack(spacing: 8) {
            TaptionPopupMenu(title: uiText(AppUIStrings.settingsMyDefaultsTitle), systemImage: "slider.horizontal.3") {
                Button(uiText(AppUIStrings.settingsSaveAsUserDefaultTitle)) {
                    saveDraftSettingsAsUserDefault()
                }
                Button(uiText(AppUIStrings.settingsLoadUserDefaultTitle)) {
                    onLoadUserDefault()
                }
            } label: {
                HStack(spacing: 5) {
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

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsSaveTitle),
                accessibilityID: "button.settings.save",
                isProminent: true
            ) {
                applyDraftSettingsKeepingPopupOpen()
            }

        }
        .frame(maxWidth: .infinity, alignment: .trailing)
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

    func applyDraftSettingsAndDismiss() {
        guard commitSubtitleLearningDraft() else { return }
        let applied = effectiveSettingsForSave.normalized
        if applied != settings.normalized {
            onChange(applied)
        }
        originalSettingsSnapshot = applied
        onDismiss()
    }

    func saveDraftSettingsAsUserDefault() {
        guard commitSubtitleLearningDraft() else { return }
        let applied = effectiveSettingsForSave.normalized
        if applied != settings.normalized {
            onChange(applied)
        }
        onSaveUserDefault(applied)
        originalSettingsSnapshot = applied
    }

    func applyDraftSettingsKeepingPopupOpen() {
        guard commitSubtitleLearningDraft() else { return }
        let applied = effectiveSettingsForSave.normalized
        if applied != settings.normalized {
            onChange(applied)
        }
        originalSettingsSnapshot = applied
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
