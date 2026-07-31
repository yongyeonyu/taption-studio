import Foundation
import SwiftUI

struct SettingsInfoPopupContent: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
}

struct EditorSettingsPopupView: View {
    enum Metrics {
        static let panelPadding: CGFloat = 8
        static let rowSpacing: CGFloat = TaptionDesignMetrics.compactSpacing
        static let titleFontSize: CGFloat = TaptionTypographyMetrics.panelTitleFontSize
        static let detailButtonSize: CGFloat = 16
        static let stepButtonWidth: CGFloat = 32
        static let stepButtonHeight: CGFloat = 24
        static let valueBadgeHeight: CGFloat = 24
        static let footerButtonHeight: CGFloat = 29
        static let compactPopupWidth: CGFloat = 360
        static let regularPopupWidth: CGFloat = 640
        static let compactPopupHeight: CGFloat = 520
        static let regularPopupHeight: CGFloat = 560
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
        case control, display, speech, system
        var id: String { self.rawValue }
        var localizationKey: String {
            switch self {
            case .control: return "settings.category.control"
            case .display: return "settings.category.display"
            case .speech: return "settings.category.speech"
            case .system: return "settings.category.system"
            }
        }
        var fallbackLabel: String {
            switch self {
            case .control: return "Control"
            case .display: return "Display"
            case .speech: return "Speech"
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
    let internalBuildConfiguration: InternalBuildConfiguration?
    let showsDiagnosticsLogExport: Bool
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    // Owner-approved storage-cleanup UI: installed-model usage + delete-unused.
    var whisperModelStorageSummary = WhisperModelStorageSummary(
        installedModelCount: 0,
        totalInstalledByteCount: 0,
        unusedModelIDs: []
    )
    var onDeleteUnusedWhisperModels: () -> Void = {}
    /// Owner forget button for 화자학습. Defaulted so existing call sites that do
    /// not surface the action keep compiling.
    var onResetLearnedSpeakerProfiles: () -> Void = {}
    let initialCategory: SettingsCategory
    let onChange: (EditorInterfaceSettings) -> Void
    /// Call-time read of the model's settings (stale-prop immunity for
    /// save/dismiss). nil falls back to the view prop.
    var latestSettings: (() -> EditorInterfaceSettings)? = nil
    let onLoadUserDefault: () -> Void
    let onSaveUserDefault: (EditorInterfaceSettings) -> Void
    let onRequestPremiumFeature: (PremiumFeature) -> Void
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onPrepareDiagnosticsLogPackage: () -> Void
    let onOpenSubtitleLearning: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.appUILocalization) var appUILocalization
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State var activeInfoPopup: SettingsInfoPopupContent?
    // KPD-151 Option 1: presents the DEBUG-only in-app "Taption Tests" console.
    // Declared unconditionally (like `isInternalSettingsPresented`); only the
    // internal-channel entry and the sheet below read it, both under `#if DEBUG`.
    @State var isTestConsolePresented = false
    @State var originalSettingsSnapshot: EditorInterfaceSettings?
    @State var isSaveConfirmationPresented = false
    @State var shouldResyncWaveformVADDraftFromSettings = false
    @State var waveformVADDraftEnabled = EditorInterfaceSettings.defaultWaveformVADEnabled
    @State var waveformVADDraftPresetLevel = EditorInterfaceSettings.defaultWaveformVADPresetLevel
    @State var selectedCategory: SettingsCategory = .control
    @State var didApplyInitialNavigation = false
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

    private var popupWidth: CGFloat {
        usesCompactPopupLayout ? Metrics.compactPopupWidth : Metrics.regularPopupWidth
    }

    private var popupHeight: CGFloat {
        usesCompactPopupLayout ? Metrics.compactPopupHeight : Metrics.regularPopupHeight
    }

    private var tabContentHeight: CGFloat {
        usesCompactPopupLayout ? Metrics.compactTabContentHeight : Metrics.regularTabContentHeight
    }

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette
        let activeCategory = normalizedSelectedCategory
        GeometryReader { proxy in
            let panelSize = PopupViewportPolicy.panelSize(
                preferred: CGSize(width: popupWidth, height: popupHeight),
                viewport: proxy.size
            )
            let isViewportConstrained = panelSize.width < popupWidth || panelSize.height < popupHeight
            let resolvedTabContentHeight = max(
                64,
                PopupViewportPolicy.flexibleContentHeight(
                    preferred: tabContentHeight,
                    preferredPanelHeight: popupHeight,
                    resolvedPanelHeight: panelSize.height,
                    minimum: 64
                ) - (isViewportConstrained ? 32 : 0)
            )
            ZStack {
            chromeStyle.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    let changed = effectiveSettingsForSave.normalized != originalSettingsSnapshot?.normalized
                    if changed {
                        isSaveConfirmationPresented = true
                    } else {
                        onDismiss()
                    }
                }

            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(Color.clear)
                    .accessibilityIdentifier("panel.settings")

                VStack(alignment: .leading, spacing: isViewportConstrained ? 4 : 8) {
                    header

                    // Category Tab Selector
                    HStack(spacing: Metrics.categoryTabSpacing) {
                        ForEach(visibleCategories) { cat in
                            Button(action: {
                                selectedCategory = cat
                            }) {
                                VStack(spacing: 4) {
                                    Text(cat.localLabel(using: appUILocalization))
                                        .font(.system(
                                            size: TaptionTypographyMetrics.buttonFontSize,
                                            weight: activeCategory == cat ? .semibold : .regular
                                        ))
                                        .foregroundStyle(
                                            activeCategory == cat
                                                ? chromeStyle.primaryText
                                                : chromeStyle.mutedText
                                        )
                                        .frame(
                                            maxWidth: .infinity,
                                            minHeight: TaptionControlMetrics.minimumTouchTargetHeight
                                        )
                                        .background(
                                            activeCategory == cat
                                                ? chromeStyle.selectedControlFill
                                                : Color.clear
                                        )
                                        .clipShape(
                                            RoundedRectangle(
                                                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                                                style: .continuous
                                            )
                                        )
                                }
                            }
                            .buttonStyle(.plain)
                            .frame(minWidth: Metrics.categoryTabMinWidth, maxWidth: .infinity)
                            .accessibilityIdentifier("button.settings.category.\(cat.rawValue)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.bottom, 4)

                    ScrollView {
                        switch normalizedSelectedCategory {
                            case .control:
                                controlCategoryContent
                            case .display:
                                displayCategoryContent
                            case .speech:
                                speechCategoryContent
                            case .system:
                                systemCategoryContent
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .frame(height: resolvedTabContentHeight, alignment: .top)
                    .background(chromeStyle.scrollSurface(replacingDark: Color.clear))
                    .clipped()

                    /*
                     CORE UX HOLD: Silence Removal is intentionally disabled for now.
                     삭제 금지: keep the full settings row commented so the feature can return intact later.
                     silenceRemovalRow
                     */
                    Spacer(minLength: 0)
                    footer
                }
                .padding(isViewportConstrained ? 4 : 5)
            }
            .frame(width: panelSize.width, height: panelSize.height, alignment: .topLeading)
            .background(chromeStyle.popupBackground)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
                .stroke(chromeStyle.cardBorder, lineWidth: 1)
            )
            .shadow(
                color: chromeStyle.floatingCardShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )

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
                    .background(chromeStyle.floatingPopupSurface)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                            style: .continuous
                        )
                        .stroke(chromeStyle.cardBorder, lineWidth: 1)
                    )
                    .shadow(
                        color: chromeStyle.floatingCardShadow,
                        radius: TaptionDesignMetrics.popupShadowRadius,
                        y: TaptionDesignMetrics.popupShadowOffsetY
                    )
                }
                .zIndex(100)
            }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.settings")
        .onAppear {
            onRefreshTemporaryWorkspaceUsage()
            // No user-default auto-apply on entry: it silently overwrote LIVE
            // settings with the stored default whenever this popup
            // (re)appeared — device jsonl showed a fresh Subtitle Slice
            // apply reverting to the stored clip/en-US snapshot ~3s later on
            // a category re-appear. The stored default loads only through
            // the explicit Load button.
            if originalSettingsSnapshot == nil {
                originalSettingsSnapshot = settings.normalized
            }
            restoreWaveformVADDraft(from: settings)
            if !didApplyInitialNavigation {
                selectedCategory = initialCategory
                didApplyInitialNavigation = true
            }
            normalizeSelectedCategory()
        }
        .onChange(of: settings.normalized) { _, newValue in
            guard shouldResyncWaveformVADDraftFromSettings else { return }
            restoreWaveformVADDraft(from: newValue)
            shouldResyncWaveformVADDraftFromSettings = false
        }
        .onChange(of: showsVoiceSettings) { _, newValue in
            guard !newValue else { return }
            normalizeSelectedCategory()
        }
        #if DEBUG
        // The console is a full `NavigationStack` UI (not a small centered
        // panel like the internal-settings overlay), so it is presented as a
        // sheet — its grabber / swipe-down / tap-outside give the dismiss
        // affordance the console view itself does not carry. `TestConsoleRootView`
        // re-checks the internal channel and otherwise shows an unavailable card.
        .sheet(isPresented: $isTestConsolePresented) {
            TestConsoleRootView()
        }
        #endif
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
            Spacer(minLength: 0)

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsDefaultTitle),
                accessibilityID: "button.settings.default",
                isProminent: false,
                action: {
                    shouldResyncWaveformVADDraftFromSettings = true
                    onChange(EditorInterfaceSettings())
                }
            )

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsLoadTitle),
                accessibilityID: "button.settings.load_user_default",
                isProminent: false,
                action: {
                    shouldResyncWaveformVADDraftFromSettings = true
                    onLoadUserDefault()
                }
            )

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsSaveTitle),
                accessibilityID: "button.settings.save_user_default",
                isProminent: true
            ) {
                saveDraftSettingsAsUserDefault()
            }

            if internalBuildConfiguration != nil {
                #if DEBUG
                // KPD-151 Option 1: the "Taption Tests" console hosted inside the
                // main app. Gated IDENTICALLY to the beta-device-test runner
                // (`ContentViewModel.runBetaDeviceTestPlanFromConsole`):
                // compile-time `#if DEBUG` AND the runtime internal-channel check
                // (`channel == .internalBuild`). Because `TestConsoleRootView` is
                // itself `#if DEBUG`-only, a release build never compiles this
                // entry, so it can never leak to a non-internal user.
                if Self.shouldShowTestConsoleEntry(channel: AppEnvironment.current.channel) {
                    settingsFooterButton(
                        title: "Test Console",
                        accessibilityID: "button.settings.internal.test_console",
                        isProminent: false
                    ) {
                        isTestConsolePresented = true
                    }
                }
                #endif
            }

        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    func cancelAndDismiss() {
        if let original = originalSettingsSnapshot {
            onChange(original)
        }
        onDismiss()
    }

    var effectiveSettingsForSave: EditorInterfaceSettings {
        // Rebase the VAD draft onto the LATEST model settings, not this
        // view's prop: a stale prop at save/dismiss re-applied old values
        // over rows the user had just changed (device jsonl: the scissors
        // mode reverted subtitle→clip ~3s after apply, at the Save tap).
        settingsApplyingWaveformVADDraft(to: latestSettings?() ?? settings)
    }

    func applyDraftSettingsAndDismiss() {
        let applied = effectiveSettingsForSave.normalized
        if applied != settings.normalized {
            onChange(applied)
        }
        originalSettingsSnapshot = applied
        onDismiss()
    }

    func saveDraftSettingsAsUserDefault() {
        let applied = effectiveSettingsForSave.normalized
        if applied != settings.normalized {
            onChange(applied)
        }
        onSaveUserDefault(applied)
        originalSettingsSnapshot = applied
    }
}

#if DEBUG
extension EditorSettingsPopupView {
    /// Pure gating predicate for the internal-only "Test Console" entry
    /// (KPD-151 Option 1). Returns true exactly when the app channel is the
    /// internal build — the SAME runtime condition the beta-device-test runner
    /// (`ContentViewModel.runBetaDeviceTestPlanFromConsole`) uses to admit a run
    /// (`appEnvironment.channel == .internalBuild`). Paired with the compile-time
    /// `#if DEBUG` guard present at both the runner and this entry, the console
    /// can appear only where the runner can run, and never in a release build
    /// (where `TestConsoleRootView` is not even compiled).
    ///
    /// `nonisolated` because it is pure (no view state) — this lets the
    /// `@MainActor` view body and non-isolated unit tests both call it.
    nonisolated static func shouldShowTestConsoleEntry(channel: AppChannel) -> Bool {
        channel == .internalBuild
    }
}
#endif
