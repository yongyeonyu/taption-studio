import SwiftUI
import UIKit
import UniformTypeIdentifiers
import PhotosUI

struct SubtitleStyleFileExportRequest: Identifiable, Equatable {
    let fileURL: URL

    var id: URL { fileURL }
}

enum SubtitleStyleFileImportRoute: String, Identifiable, Equatable {
    case avatar
    case customFont
    case brandKit

    var id: String { rawValue }
}

private struct SubtitleStyleDocumentPicker: UIViewControllerRepresentable {
    enum Mode {
        case importing(
            allowedContentTypes: [UTType],
            allowsMultipleSelection: Bool
        )
        case exporting(fileURL: URL)
    }

    let mode: Mode
    let onCompletion: (Result<[URL], Error>) -> Void
    let onCancellation: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker: UIDocumentPickerViewController
        switch mode {
        case .importing(let allowedContentTypes, let allowsMultipleSelection):
            picker = UIDocumentPickerViewController(
                forOpeningContentTypes: allowedContentTypes,
                asCopy: true
            )
            picker.allowsMultipleSelection = allowsMultipleSelection
        case .exporting(let fileURL):
            picker = UIDocumentPickerViewController(
                forExporting: [fileURL],
                asCopy: true
            )
        }
        picker.delegate = context.coordinator
        picker.view.accessibilityIdentifier = "picker.subtitle_style.files"
        return picker
    }

    func updateUIViewController(
        _ uiViewController: UIDocumentPickerViewController,
        context: Context
    ) {
        guard case .importing(_, let allowsMultipleSelection) = mode else {
            return
        }
        uiViewController.allowsMultipleSelection = allowsMultipleSelection
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onCompletion: onCompletion,
            onCancellation: onCancellation
        )
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onCompletion: (Result<[URL], Error>) -> Void
        let onCancellation: () -> Void

        init(
            onCompletion: @escaping (Result<[URL], Error>) -> Void,
            onCancellation: @escaping () -> Void
        ) {
            self.onCompletion = onCompletion
            self.onCancellation = onCancellation
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            onCompletion(.success(urls))
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancellation()
        }
    }
}

enum SubtitleStyleFontSelectionTarget: Equatable {
    case main
    case speakerPrefix(Int)
}

struct SubtitleStylePopupView: View {
    let settings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let showsUHD: Bool
    let showsSpeakerSettings: Bool
    let showsCustomFontImport: Bool
    let showsIconAlignment: Bool
    let onCancel: () -> Void
    let onRequestPremiumFeature: (PremiumFeature) -> Void
    let onChange: (SubtitleStyleSettings) -> Void
    let onApply: (SubtitleStyleSettings) -> Void
    /// Preset apply (`STYPRS1104`): the model registers an undoable style edit
    /// and commits through the same `applySubtitleStyleSettings` path as
    /// `onApply`. nil falls back to `onApply`.
    let onApplyPreset: ((SubtitleStylePreset) -> Void)?
    let onLoadUserDefault: () -> SubtitleStyleSettings
    let onSaveUserDefault: (SubtitleStyleSettings) -> Void
    /// The speaker tab owns subtitle presentation and the detailed voice-profile
    /// deletion action; recognition execution and its learning toggle remain in
    /// the merged Auto Caption menu.
    let onSetSubtitleSaveFormat: (EditorInterfaceSettings.SubtitleSaveFormat) -> Void
    /// Opening value used by the popup's shared save/cancel transaction. The
    /// SRT color-tag choice must not escape independently when every other
    /// style change is still only a draft.
    let subtitleSaveFormat: EditorInterfaceSettings.SubtitleSaveFormat
    /// Voice-profile deletion remains owned by ContentViewModel, while the
    /// detailed speaker-style surface owns the destructive action's placement.
    let isSpeakerRecognitionEnabled: Bool
    let isSpeakerLearningEnabled: Bool
    let onForgetLearnedSpeakerVoices: () -> Void
    let keyboardHeight: CGFloat
    /// TXTDCR1205: the Decoration tab; nil hides it.
    let decorTab: DecorTabBinding?

    @State var draft: SubtitleStyleSettings
    @State var draftSubtitleSaveFormat: EditorInterfaceSettings.SubtitleSaveFormat
    @State var selectedTab: StyleTab = .text
    @State var selectedEffectTab: SubtitleStyleEffectTab = .text
    @State var importedAvatarPackManifests: [SpeakerAvatarPackManifest] = []
    @State var activeAvatarLibrarySpeakerIndex: Int?
    /// Owner ("화자 부분에 내용이 많은데 스크롤이 되는 영역 축소되야 할 듯"):
    /// the speaker tab edits one slot at a time instead of stacking four full
    /// cards, so its scroll region stays inside the panel's content budget.
    @State var selectedSpeakerIndex: Int = 0
    @State var activePrefixStyleSpeakerIndex: Int?
    @State var activeAvatarBorderStyleSpeakerIndex: Int?
    @State var previewAnimationStartDate = Date()
    @State var pendingAvatarImportSpeakerIndex: Int?
    @State var isAvatarImportSourceChooserPresented = false
    @State var isAvatarPhotoPickerPresented = false
    @State var selectedAvatarPhotoItems: [PhotosPickerItem] = []
    @State var avatarImportMessage: String?
    @State var activeAvatarReferenceTemplateExportRequest: SubtitleStyleFileExportRequest?
    @State var customFontLibrarySnapshot = CustomFontLibrarySnapshot()
    @State var activeFileImportRoute: SubtitleStyleFileImportRoute?
    @State var activeFontSelectionTarget: SubtitleStyleFontSelectionTarget?
    @State var customFontImportMessage: String?
    @State var isSaveConfirmationPresented = false
    @StateObject var presetCoordinator = StylePresetLibraryCoordinator()
    @State var isPresetOverlayPresented = false
    @State var activeBrandKitExportRequest: SubtitleStyleFileExportRequest?
    @Environment(\.editorInterfaceSettings) var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) var accessibilityReduceMotion
    @Environment(\.appUILocalization) var appUILocalization
    @Environment(\.layoutDirection) var layoutDirection

    init(
        settings: SubtitleStyleSettings,
        isPremiumActive: Bool = false,
        showsSpeakerSettings: Bool = false,
        showsCustomFontImport: Bool = true,
        showsIconAlignment: Bool = true,
        showsUHD: Bool? = nil,
        onCancel: @escaping () -> Void,
        onRequestPremiumFeature: @escaping (PremiumFeature) -> Void = { _ in },
        onChange: @escaping (SubtitleStyleSettings) -> Void = { _ in },
        onApply: @escaping (SubtitleStyleSettings) -> Void,
        onApplyPreset: ((SubtitleStylePreset) -> Void)? = nil,
        onLoadUserDefault: @escaping () -> SubtitleStyleSettings = { .desktopDefault },
        onSaveUserDefault: @escaping (SubtitleStyleSettings) -> Void = { _ in },
        subtitleSaveFormat: EditorInterfaceSettings.SubtitleSaveFormat = .plain,
        onSetSubtitleSaveFormat: @escaping (EditorInterfaceSettings.SubtitleSaveFormat) -> Void = { _ in },
        isSpeakerRecognitionEnabled: Bool = true,
        isSpeakerLearningEnabled: Bool = true,
        onForgetLearnedSpeakerVoices: @escaping () -> Void = {},
        keyboardHeight: CGFloat = 0,
        decorTab: DecorTabBinding? = nil
    ) {
        self.decorTab = decorTab
        self.settings = settings
        self.isPremiumActive = isPremiumActive
        // Paid app, no feature gating (owner 2026-07-29): UHD subtitle-video
        // export is open to every user. This used to read
        // `isInternalBuild || isPremiumActive` — an admin/premium gate that
        // contradicted the paid-upfront policy.
        self.showsUHD = showsUHD ?? true
        self.showsSpeakerSettings = showsSpeakerSettings
        self.showsCustomFontImport = showsCustomFontImport
        self.showsIconAlignment = showsIconAlignment
        self.onCancel = onCancel
        self.onRequestPremiumFeature = onRequestPremiumFeature
        self.onChange = onChange
        self.onApply = onApply
        self.onApplyPreset = onApplyPreset
        self.onLoadUserDefault = onLoadUserDefault
        self.onSaveUserDefault = onSaveUserDefault
        self.onSetSubtitleSaveFormat = onSetSubtitleSaveFormat
        self.subtitleSaveFormat = subtitleSaveFormat
        self.isSpeakerRecognitionEnabled = isSpeakerRecognitionEnabled
        self.isSpeakerLearningEnabled = isSpeakerLearningEnabled
        self.onForgetLearnedSpeakerVoices = onForgetLearnedSpeakerVoices
        self.keyboardHeight = keyboardHeight
        _draft = State(initialValue: settings.normalized)
        _draftSubtitleSaveFormat = State(
            initialValue: subtitleSaveFormat
        )
        if KeyboardConfig.shared.forceSubtitleStylePopup,
           let forcedTab = Self.forcedInitialStyleTab() {
            _selectedTab = State(initialValue: forcedTab)
        }
        #if DEBUG
        if HelpScreenshotForceState.value(
            "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB",
            environment: ProcessInfo.processInfo.environment,
            channelEligible: HelpScreenshotForceState.isChannelEligible
        ) == "effect" {
            _selectedEffectTab = State(initialValue: .border)
        }
        #endif
    }

    static func availableTabIDs(showsSpeakerSettings: Bool) -> [String] {
        availableTabs(showsSpeakerSettings: showsSpeakerSettings).map(\.rawValue)
    }

    /// Internal-build force-state seam. The style popup
    /// always opens on the Text tab; the `help_style_background_effect_tabs` and
    /// Release physical automation may select a tab with
    /// `AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB`. The central channel gate keeps the
    /// environment value inert in App Store builds.
    static func forcedInitialStyleTab(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        channelEligible: Bool = HelpScreenshotForceState.isChannelEligible
    ) -> StyleTab? {
        guard let raw = HelpScreenshotForceState.value(
            "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB",
            environment: environment,
            channelEligible: channelEligible
        ) else { return nil }
        return raw == "effect" ? .text : StyleTab(rawValue: raw)
    }

    static func availableTabs(showsSpeakerSettings: Bool, showsDecor: Bool = false) -> [StyleTab] {
        StyleTab.allCases.filter {
            ($0 != .speaker || showsSpeakerSettings) && ($0 != .decor || showsDecor)
        }
    }

    /// Owner (07-25): the "Icon Alignment" row belongs to the speaker menu
    /// only — it must not render while the text/effect/background/export tab
    /// is selected. Pure decision logic so it is unit-testable.
    static func showsIconAlignmentRow(
        featureVisible: Bool,
        selectedTab: StyleTab
    ) -> Bool {
        featureVisible && selectedTab == .speaker
    }

    static func hasPendingChanges(
        settings: SubtitleStyleSettings,
        draft: SubtitleStyleSettings,
        subtitleSaveFormat: EditorInterfaceSettings.SubtitleSaveFormat,
        draftSubtitleSaveFormat: EditorInterfaceSettings.SubtitleSaveFormat
    ) -> Bool {
        return draft.normalized != settings.normalized
            || draftSubtitleSaveFormat != subtitleSaveFormat
    }

    static func userDefaultSettings(
        draft: SubtitleStyleSettings,
        subtitleSaveFormat: EditorInterfaceSettings.SubtitleSaveFormat
    ) -> SubtitleStyleSettings {
        var result = draft.normalized
        result.usesSpeakerColorTags = subtitleSaveFormat == .speakerColorTags
        return result
    }

    var body: some View {
        GeometryReader { proxy in
            let placement = TouchWidgetPopupPlacementPolicy(
                containerSize: proxy.size,
                keyboardHeight: keyboardHeight
            )
            let layout = PopupViewportPolicy.primaryEditorLayout(
                compact: horizontalSizeClass == .compact,
                viewport: placement.availableRect.size,
                phoneSheet: UIDevice.current.userInterfaceIdiom == .phone
            )
            let panelSize = layout.panelSize
            let isViewportConstrained = panelSize.width < popupWidth || panelSize.height < popupHeight
            let isCompact = horizontalSizeClass == .compact
            let showsFixedSpeakerSlots = selectedTab == .speaker && isPremiumActive
            let resolvedTabContentHeight = PopupViewportPolicy.scrollViewportHeight(
                panelHeight: panelSize.height,
                reservedHeight: Self.tabContentReservedHeight(
                    isViewportConstrained: isViewportConstrained,
                    isCompact: isCompact,
                    showsFixedSpeakerSlots: showsFixedSpeakerSlots
                )
            )
            ZStack {
            PrimaryEditorPopupScrim(
                color: editorInterfaceSettings.palette.overlayScrim,
                onDismiss: requestDismiss
            )

            VStack(
                alignment: .leading,
                spacing: layout.stackSpacing
            ) {
                header
                styleTabs
                preview
                    .frame(
                        height: Self.previewHeight(
                            isViewportConstrained: isViewportConstrained,
                            isCompact: isCompact
                        )
                    )
                    .clipped()
                if showsFixedSpeakerSlots {
                    speakerSlotSelector
                        .frame(height: Self.speakerSlotSelectorRowHeight)
                    speakerEnabledToggle
                }
                tabContentContainer(
                    bottomInset: PopupViewportPolicy.scrollContentBottomInset(
                        overlaidFooterHeight: isViewportConstrained ? Self.footerBandHeight : 0,
                        baseMargin: isViewportConstrained
                            ? PopupViewportPolicy.primaryEditorConstrainedPanelInset
                            : 12
                    )
                )
                    .frame(height: resolvedTabContentHeight, alignment: .top)
                Spacer(minLength: 0)
                if !isViewportConstrained {
                    footer
                }
            }
            .padding(
                Self.panelPadding(
                    isViewportConstrained: isViewportConstrained,
                    isCompact: isCompact
                )
            )
            .frame(width: panelSize.width, height: panelSize.height, alignment: .topLeading)
            .overlay(alignment: .bottom) {
                if isViewportConstrained {
                    // IPHN019A1: the overlaid footer sits on an opaque band
                    // with a top hairline, so scrolled rows never show
                    // through or collide with its buttons.
                    VStack(spacing: 0) {
                        Divider()
                            .overlay(editorInterfaceSettings.palette.decorativeDivider)
                        footer
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                    }
                    .background(editorInterfaceSettings.palette.cardBackground)
                }
            }
            .background {
                Color.clear
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(uiText("Subtitle style panel"))
                    .accessibilityIdentifier("panel.subtitle_style")
            }
            .clipped()
            .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
            .taptionPhoneSheetPlacement(
                isActive: UIDevice.current.userInterfaceIdiom == .phone,
                palette: editorInterfaceSettings.palette,
                onDismiss: { requestDismiss() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .offset(y: -placement.sanitizedKeyboardHeight / 2)

            if let activeAvatarLibrarySpeakerIndex {
                speakerAvatarLibraryOverlay(for: activeAvatarLibrarySpeakerIndex)
                    .offset(y: -placement.sanitizedKeyboardHeight / 2)
            }

            if let activePrefixStyleSpeakerIndex {
                speakerPrefixStyleOverlay(for: activePrefixStyleSpeakerIndex)
                    .zIndex(80)
                    .offset(y: -placement.sanitizedKeyboardHeight / 2)
            }

            if let activeAvatarBorderStyleSpeakerIndex {
                speakerAvatarBorderStyleOverlay(
                    for: activeAvatarBorderStyleSpeakerIndex
                )
                    .zIndex(85)
                    .offset(y: -placement.sanitizedKeyboardHeight / 2)
            }

            if isPresetOverlayPresented {
                presetLibraryOverlay
                    .zIndex(90)
                    .offset(y: -placement.sanitizedKeyboardHeight / 2)
            }

            if let activeFontSelectionTarget {
                fontSelectionOverlay(target: activeFontSelectionTarget)
                    .zIndex(95)
                    .offset(y: -placement.sanitizedKeyboardHeight / 2)
            }

            if isSaveConfirmationPresented {
                ZStack {
                    editorInterfaceSettings.palette.overlayScrim
                        .ignoresSafeArea()
                        .onTapGesture {
                            cancelAndDismiss()
                        }
                        // CMP015C-D A11Y-18: the scrim tap that discards is
                        // for touch only; the card exposes it as a named action.
                        .accessibilityHidden(true)

                    VStack(spacing: 20) {
                        Text(uiText("Save changes?"))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                            .accessibilityAddTraits(.isHeader)

                        Button(action: {
                            onSetSubtitleSaveFormat(draftSubtitleSaveFormat)
                            onApply(draft.normalized)
                            isSaveConfirmationPresented = false
                        }) {
                            Text(uiText("Save"))
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                                .background(editorInterfaceSettings.palette.accentPrimary)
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
                    .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                    // Discard (what the scrim does) and keep editing have no
                    // visible button, so assistive technology gets them as
                    // actions instead. Escape keeps the edits: it never
                    // discards.
                    .accessibilityElement(children: .contain)
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(
                        named: Text(
                            appUILocalization.subtitleEditorA11yText(.saveConfirmDiscard)
                        )
                    ) {
                        cancelAndDismiss()
                    }
                    .accessibilityAction(
                        named: Text(
                            appUILocalization.subtitleEditorA11yText(.saveConfirmKeepEditing)
                        )
                    ) {
                        isSaveConfirmationPresented = false
                    }
                    .accessibilityAction(.escape) {
                        isSaveConfirmationPresented = false
                    }
                }
                .zIndex(100)
                .offset(y: -placement.sanitizedKeyboardHeight / 2)
            }
            }
        }
        .task {
            reloadAvatarLibrarySnapshot()
            reloadCustomFontLibrarySnapshot()
            reloadPresetLibrary()
            onChange(draft.normalized)
        }
        .onChange(of: activeAvatarLibrarySpeakerIndex) { _, speakerIndex in
            if speakerIndex != nil {
                reloadAvatarLibrarySnapshot()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.didBecomeActiveNotification
            )
        ) { _ in
            reloadAvatarLibrarySnapshot()
        }
        .onChange(of: draft) { _, newValue in
            onChange(newValue.normalized)
        }
        .onChange(of: shouldAnimateSpeakerPreview) { _, isAnimating in
            // Selecting Speaker > Default mode > Talking must visibly begin a
            // fresh preview cycle instead of inheriting an old, off-screen
            // animation clock.
            if isAnimating {
                previewAnimationStartDate = Date()
            }
        }
        .taptionConfirmationMenu(
            uiText(AppUIStrings.speakerAvatarImportSourceTitle),
            isPresented: $isAvatarImportSourceChooserPresented,
            titleVisibility: .visible
        ) {
            Button(uiText(AppUIStrings.speakerAvatarImportFromAlbumTitle)) {
                selectedAvatarPhotoItems = []
                isAvatarPhotoPickerPresented = true
            }
            Button(uiText(AppUIStrings.speakerAvatarImportFromFilesTitle)) {
                presentFileImporter(.avatar)
            }
            Button(uiText(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {
                pendingAvatarImportSpeakerIndex = nil
            }
        }
        .photosPicker(
            isPresented: $isAvatarPhotoPickerPresented,
            selection: $selectedAvatarPhotoItems,
            maxSelectionCount: 2,
            matching: .images
        )
        .onChange(of: selectedAvatarPhotoItems) { _, items in
            guard !items.isEmpty else { return }
            handleAvatarPhotoSelection(items)
        }
        .sheet(item: $activeFileImportRoute) { route in
            SubtitleStyleDocumentPicker(
                mode: .importing(
                    allowedContentTypes: fileImportContentTypes(for: route),
                    allowsMultipleSelection: route == .avatar
                ),
                onCompletion: { result in
                    handleFileImportResult(route: route, result)
                },
                onCancellation: {
                    activeFileImportRoute = nil
                    if route == .avatar {
                        pendingAvatarImportSpeakerIndex = nil
                    }
                }
            )
            .ignoresSafeArea()
        }
        .sheet(item: $activeAvatarReferenceTemplateExportRequest) { request in
            SubtitleStyleDocumentPicker(
                mode: .exporting(fileURL: request.fileURL),
                onCompletion: { result in
                    handleAvatarReferenceTemplateExportResult(
                        result.map { $0.first ?? request.fileURL }
                    )
                    discardAvatarReferenceTemplateExport(request)
                },
                onCancellation: {
                    avatarImportMessage = nil
                    discardAvatarReferenceTemplateExport(request)
                }
            )
            .ignoresSafeArea()
        }
        .sheet(item: $activeBrandKitExportRequest) { request in
            DiagnosticsLogShareSheet(fileURL: request.fileURL)
                .onDisappear {
                    presetCoordinator.discardExportFile(request.fileURL)
                }
        }
        .onDisappear {
            discardAvatarReferenceTemplateExport(
                activeAvatarReferenceTemplateExportRequest
            )
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.subtitle_style")
    }

    /// Scrim tap and the header close button share one path: an unchanged
    /// draft closes immediately, a changed one asks "Save changes?" first.
    private func requestDismiss() {
        let changed = Self.hasPendingChanges(
            settings: settings,
            draft: draft,
            subtitleSaveFormat: subtitleSaveFormat,
            draftSubtitleSaveFormat: draftSubtitleSaveFormat
        )
        if changed {
            isSaveConfirmationPresented = true
        } else {
            onCancel()
        }
    }

    private var header: some View {
        HStack {
            Text(uiText(AppUIStrings.subtitleStyleTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
            Spacer()
            // UXD015H C14: the 44-pt close control the project/export popups
            // already have. The row keeps its budgeted 22-pt height; the
            // button's hit area overflows into the panel inset.
            Button(action: requestDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(
                width: TaptionControlMetrics.minimumTouchTargetHeight,
                height: Self.headerRowHeight
            )
            .accessibilityLabel(uiText(AppUIStrings.chapterExportCloseTitle))
            .accessibilityIdentifier("button.subtitle_style.close")
        }
        .frame(height: Self.headerRowHeight)
    }

    private var styleTabs: some View {
        CompactPopupSegmentedControl(
            items: Self.availableTabs(showsSpeakerSettings: showsSpeakerSettings, showsDecor: decorTab != nil),
            selectedItem: selectedTab,
            title: { uiText($0.title) },
            showsPremiumBadge: {
                premiumFeature(for: $0) != nil && !isPremiumActive
            },
            accessibilityIdentifier: {
                "button.subtitle_style.tab.\($0.rawValue)"
            },
            onSelect: { tab in
                if let gatedFeature = premiumFeature(for: tab), !isPremiumActive {
                    onRequestPremiumFeature(gatedFeature)
                    return
                }
                selectedTab = tab
            }
        )
        .zIndex(1)
    }

    /// Two speaker lines of clearly different length. The long second line is what
    /// makes Alignment and Icon Alignment produce a visible difference in the
    /// preview instead of two equally sized rows that look identical in every mode.
    var previewSampleText: String {
        uiText(AppUIStrings.subtitleStylePreviewSpeaker1Sample)
            + "\n"
            + uiText(AppUIStrings.subtitleStylePreviewSpeaker2Sample)
    }

    private var preview: some View {
        ZStack(alignment: .topLeading) {
            TransparentCheckerboardView(squareSize: horizontalSizeClass == .compact ? 9 : 12)
            GeometryReader { proxy in
                TimelineView(
                    .animation(
                        minimumInterval: 1.0 / 30.0,
                        paused: !shouldAnimateSpeakerPreview
                    )
                ) { timeline in
                    let previewFrame = accessibilityReduceMotion
                        ? 0
                        : max(
                            0,
                            Int(
                                timeline.date.timeIntervalSince(previewAnimationStartDate)
                                    * 30.0
                            )
                        )
                    let secondarySpeakerIndex = selectedSpeakerIndex == 0 ? 1 : 0
                    StyledSubtitleTextView(
                        text: previewSampleText,
                        settings: draft,
                        compact: horizontalSizeClass == .compact,
                        speaker: SpeakerPresentation.slots[selectedSpeakerIndex].id,
                        speakerLineAssignments: [
                            SpeakerPresentation.slots[selectedSpeakerIndex].id,
                            SpeakerPresentation.slots[secondarySpeakerIndex].id
                        ],
                        isPremiumActive: isPremiumActive,
                        backgroundFitReferenceWidth: max(0, proxy.size.width - 44),
                        presentationContainerWidth: max(0, proxy.size.width - 44),
                        presentationContainerHeight: max(0, proxy.size.height - 12),
                        presentationUsesFullscreenReference: true,
                        avatarTokensByLine: [
                            previewAvatarToken(
                                for: selectedSpeakerIndex,
                                frame: previewFrame,
                                animates: shouldAnimateSpeakerPreview
                            ),
                            previewAvatarToken(
                                for: secondarySpeakerIndex,
                                frame: 0,
                                animates: false
                            )
                        ]
                    )
                    .padding(.horizontal, 22)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }

            if selectedTab == .speaker {
                speakerPreviewOutputOptions
                    .padding(8)
                    .zIndex(2)
            }
        }
        .frame(height: horizontalSizeClass == .compact ? 92 : 126)
        .clipped()
        .taptionSoftCardChrome(
            border: editorInterfaceSettings.palette.border
        )
    }

    private var shouldAnimateSpeakerPreview: Bool {
        guard selectedTab == .speaker,
              isPremiumActive,
              draft.isSpeakerEnabled,
              !accessibilityReduceMotion else { return false }
        let behavior = draft.normalized.speakerAvatarProjectConfiguration
            .behavior(for: selectedSpeakerIndex)
        guard behavior.mode == .automatic,
              let character = behavior.character else { return false }
        return SpeakerAvatarPackCapabilityRegistry.shared
            .capabilities(for: character)
            .supportsAutomaticTalking
    }

    private func previewAvatarToken(
        for speakerIndex: Int,
        frame: Int,
        animates: Bool
    ) -> String? {
        let configuration = draft.normalized.speakerAvatarProjectConfiguration
        let behavior = configuration.behavior(for: speakerIndex)
        guard let character = behavior.character else { return nil }
        if animates,
           let presentation = SpeakerAvatarFrameResolver.previewPresentation(
               settings: draft,
               speakerIndex: speakerIndex,
               previewFrame: frame,
               fps: 30
           ) {
            return presentation.token
        }
        return SpeakerAvatarFrameToken.make(
            character: character,
            selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
        )
    }

    private var speakerPreviewOutputOptions: some View {
        GeometryReader { geometry in
            let showsIconAlignmentButton = Self.showsIconAlignmentRow(
                featureVisible: showsIconAlignment,
                selectedTab: selectedTab
            )
            let buttonCount = showsIconAlignmentButton ? 3 : 2
            let buttonWidth = max(
                0,
                (geometry.size.width - CGFloat(buttonCount - 1) * TaptionDesignMetrics.compactSpacing)
                    / CGFloat(buttonCount)
            )

            HStack(alignment: .top, spacing: TaptionDesignMetrics.compactSpacing) {
                if showsIconAlignmentButton {
                    previewOptionButton(
                        title: uiText(AppUIStrings.subtitleStyleIconAlignmentTitle),
                        value: draft.iconAlignmentMode == .off
                            ? uiText(AppUIStrings.subtitleStyleIconAlignmentOffTitle)
                            : uiText(AppUIStrings.subtitleStyleIconAlignmentLongestLineTitle),
                        isActive: draft.iconAlignmentMode != .off
                    ) {
                        draft.iconAlignmentMode = draft.iconAlignmentMode == .off
                            ? .longestLine
                            : .off
                    }
                    .accessibilityIdentifier("button.subtitle_style.icon_alignment")
                    .disabled(!draft.isSpeakerEnabled)
                    .taptionDisabledAppearance(!draft.isSpeakerEnabled)
                    .frame(width: buttonWidth)
                }

                previewOptionButton(
                    title: uiText(AppUIStrings.subtitleStyleSRTColorTagsTitle),
                    value: draftSubtitleSaveFormat == .speakerColorTags
                        ? uiText(AppUIStrings.subtitleStyleSRTColorTagsOnTitle)
                        : uiText(AppUIStrings.subtitleStyleSRTColorTagsOffTitle),
                    isActive: draftSubtitleSaveFormat == .speakerColorTags
                ) {
                    setSpeakerColorTagsEnabled(draftSubtitleSaveFormat != .speakerColorTags)
                }
                .accessibilityIdentifier("button.subtitle_style.srt_color_tags")
                .disabled(!draft.isSpeakerEnabled)
                .taptionDisabledAppearance(!draft.isSpeakerEnabled)
                .frame(width: buttonWidth)

                backgroundPreviewFitOption
                    .disabled(!draft.isBackgroundEnabled)
                    .taptionDisabledAppearance(!draft.isBackgroundEnabled)
                    .frame(width: buttonWidth)
            }
            .frame(
                width: geometry.size.width,
                height: TaptionControlMetrics.minimumTouchTargetHeight,
                alignment: .topLeading
            )
        }
        .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
        .environment(\.layoutDirection, .leftToRight)
    }

    private var backgroundPreviewFitOption: some View {
        // Persistence predates the labels: `.manual` is the content-fit path,
        // while `.fit` owns the fixed-percentage width controls.
        let usesAutomaticFit = draft.backgroundWidthMode == .manual
        return previewOptionButton(
            title: uiText(AppUIStrings.subtitleStyleBackgroundFitModeTitle),
            value: usesAutomaticFit
                ? uiText(AppUIStrings.subtitleStyleBackgroundFitAutomaticTitle)
                : uiText(AppUIStrings.subtitleStyleBackgroundFitManualTitle),
            isActive: usesAutomaticFit
        ) {
            draft.backgroundWidthMode = usesAutomaticFit ? .fit : .manual
        }
        .accessibilityIdentifier("button.subtitle_style.background_fit")
    }

    private func previewOptionButton(
        title: String,
        value: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(appUILocalization.text(
                    AppUIStrings.subtitleStylePreviewOptionTitleTemplate,
                    replacements: ["{title}": title]
                ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text(value)
                    .fontWeight(.semibold)
                    .foregroundStyle(
                        isActive
                            ? editorInterfaceSettings.palette.destructiveAccent
                            : editorInterfaceSettings.palette.primaryText
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .medium
            ))
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .background(editorInterfaceSettings.palette.subtleControlFill)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.subtleControlStroke
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .environment(\.layoutDirection, layoutDirection)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityHint(uiText(AppUIStrings.subtitleStylePreviewToggleAccessibilityHint))
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    func setSpeakerColorTagsEnabled(_ isEnabled: Bool) {
        draft.usesSpeakerColorTags = isEnabled
        draftSubtitleSaveFormat = isEnabled ? .speakerColorTags : .plain
    }

    /// Keep the tab switch type-erased at the popup boundary.  The previous
    /// single opaque result type contained five large tab trees (including the
    /// speaker/avatar editor); on iPadOS SwiftUI could recursively instantiate
    /// that metadata while opening the popup and overflow the main-thread
    /// stack.  Each tab remains the same view, but the popup no longer asks the
    /// runtime to materialize one enormous generic switch type.
    var tabContent: AnyView {
        switch selectedTab {
        case .text:
            return AnyView(effectControls)
        case .background:
            return AnyView(backgroundControls)
        case .speaker:
            return AnyView(speakerControls)
        case .system:
            return AnyView(systemControls)
        case .decor:
            // Decoration is edited in place and undone with Undo; it is not
            // part of this popup's style draft.
            return decorTab.map { AnyView(DecorTabView(binding: $0)) } ?? AnyView(EmptyView())
        }
    }

    /// Height the footer occupies when it is drawn *over* the panel instead of
    /// below it (viewport-constrained layouts). The scrolling tab content has to
    /// reserve it, or its last row stays under the footer buttons forever.
    static let footerBandHeight: CGFloat =
        TaptionControlMetrics.minimumTouchTargetHeight + 8

    // MARK: - Panel column budget
    //
    // Owner (build 39, "화자 선택시 하단 잘림", after the bottom-inset repair did
    // not hold): the scroll region used to be sized from `popupHeight` alone, so
    // it stayed the same height whether or not the speaker tab inserted the
    // icon-alignment row above it. On the speaker tab the column then wanted
    // ~34pt (regular) / ~40pt (compact, unconstrained) more than the panel frame,
    // and `.clipped()` removed that band together with the footer and the tail of
    // the scroll viewport — content the user can never scroll to, because the
    // viewport itself is cut. The budget below therefore derives the scroll
    // height from the panel minus the rows that actually surround it, and the
    // stack reads the very same padding/spacing/preview numbers so the two can
    // never drift apart again.

    static func panelPadding(isViewportConstrained: Bool, isCompact: Bool) -> CGFloat {
        _ = isCompact
        return isViewportConstrained
            ? PopupViewportPolicy.primaryEditorConstrainedPanelInset
            : PopupViewportPolicy.primaryEditorPanelInset
    }

    static func stackSpacing(isViewportConstrained: Bool) -> CGFloat {
        isViewportConstrained
            ? PopupViewportPolicy.primaryEditorConstrainedStackSpacing
            : PopupViewportPolicy.primaryEditorStackSpacing
    }

    static func previewHeight(isViewportConstrained: Bool, isCompact: Bool) -> CGFloat {
        if isViewportConstrained { return 52 }
        return isCompact ? 92 : 126
    }

    /// One line of `screenTitleFontSize`, rounded up (18pt SF line height 21.5).
    /// Over-reserving a fraction leaves a hairline of unused panel; under-
    /// reserving clips, so this rounds up.
    static let headerRowHeight: CGFloat = 22

    /// Tab buttons are one touch target tall inside the control's 3pt inset.
    static let styleTabsRowHeight: CGFloat =
        TaptionControlMetrics.minimumTouchTargetHeight + 6

    static let speakerSlotSelectorRowHeight: CGFloat =
        TaptionControlMetrics.minimumTouchTargetHeight
    static let speakerEnabledToggleRowHeight: CGFloat =
        TaptionControlMetrics.minimumTouchTargetHeight

    /// Everything in the panel column that is not the scrolling tab content:
    /// outer padding, header, tab bar, preview, the inline footer row, and every
    /// VStack gap between them — including the two gaps around the trailing
    /// `Spacer`. Speaker output options are part of the scrolling content.
    ///
    /// The footer is excluded while it is drawn as a bottom overlay; that band is
    /// reserved inside the scroll content by `scrollContentBottomInset` instead,
    /// so it is never counted twice.
    static func tabContentReservedHeight(
        isViewportConstrained: Bool,
        isCompact: Bool,
        showsFixedSpeakerSlots: Bool = false
    ) -> CGFloat {
        let spacing = stackSpacing(isViewportConstrained: isViewportConstrained)
        let padding = panelPadding(
            isViewportConstrained: isViewportConstrained,
            isCompact: isCompact
        )
        // header, tab bar, preview, scroll content, trailing Spacer. Speaker
        // output options now live inside the scroll region, so they consume no
        // fixed panel height and can never collide with a software keyboard.
        var childCount = 5
        var rows = headerRowHeight
            + styleTabsRowHeight
            + previewHeight(
                isViewportConstrained: isViewportConstrained,
                isCompact: isCompact
            )
        if showsFixedSpeakerSlots {
            rows += speakerSlotSelectorRowHeight + speakerEnabledToggleRowHeight
            childCount += 2
        }
        if !isViewportConstrained {
            rows += TaptionControlMetrics.minimumTouchTargetHeight
            childCount += 1
        }
        return padding * 2 + rows + spacing * CGFloat(childCount - 1)
    }

    /// Owner ("자막 스타일에 하단 메뉴가 잘림. 마진 추가"): the tab content is a
    /// fixed-height scroll region, so its last row needs a bottom inset to clear
    /// the footer band and the panel's own bottom edge.
    func tabContentContainer(bottomInset: CGFloat) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            tabContent
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.top, 8)
            .padding(.horizontal, TaptionDesignMetrics.hairlineSpacing)
            .padding(.bottom, bottomInset)
        }
        .background(editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear))
        .clipped()
    }

    func colorSelector(
        title: String,
        selection: Binding<String>,
        recommendations: [String],
        includeTransparent: Bool = false
    ) -> some View {
        return controlRow(title: title) {
            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                ColorPicker(
                    "",
                    selection: colorPickerBinding(selection),
                    supportsOpacity: false
                )
                .labelsHidden()
                .frame(width: 30, height: 30)
                .taptionButtonFamilyLayoutNeutralHitTarget(.compactStep, visibleHeight: 30)
                // CMP015C-D A11Y-17: the hidden picker label is the row title,
                // and the current color is its value.
                .accessibilityLabel(title)
                .accessibilityValue(selection.wrappedValue.uppercased())
                .accessibilityIdentifier("picker.subtitle_style.color.palette")

                Text(selection.wrappedValue.uppercased())
                    .font(.system(
                        size: TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold,
                        design: .monospaced
                    ))
                    .foregroundStyle(SpeakerPalette.color(hex: selection.wrappedValue))
                    .frame(width: 70, alignment: .leading)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if includeTransparent {
                    Button {
                        selection.wrappedValue = ""
                    } label: {
                        Image(systemName: "circle.slash")
                            .font(.system(
                                size: TaptionTypographyMetrics.buttonFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(
                                selection.wrappedValue.isEmpty
                                    ? editorInterfaceSettings.palette.accentOnPrimary
                                    : editorInterfaceSettings.palette.chromeInk(0.78)
                            )
                            .frame(width: 28, height: 28)
                            .background(
                                selection.wrappedValue.isEmpty
                                    ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                    : editorInterfaceSettings.palette.chromeWash(0.045)
                            )
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                                    style: .continuous
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .taptionButtonFamilyLayoutNeutralHitTarget(.compactStep, visibleHeight: 28)
                    .accessibilityLabel(uiText(AppUIStrings.subtitleStyleSpeakerAvatarBackgroundTransparentTitle))
                    .accessibilityIdentifier("button.subtitle_style.avatar_background.transparent")
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        ForEach(recommendations, id: \.self) { hex in
                            Button {
                                selection.wrappedValue = hex
                            } label: {
                                SpeakerPalette.color(hex: hex)
                                    .frame(width: 28, height: 28)
                                    .clipShape(
                                        RoundedRectangle(
                                            cornerRadius: TaptionDesignMetrics.microCornerRadius,
                                            style: .continuous
                                        )
                                    )
                                    .overlay(
                                        RoundedRectangle(
                                            cornerRadius: TaptionDesignMetrics.microCornerRadius,
                                            style: .continuous
                                        )
                                        .stroke(
                                            editorInterfaceSettings.palette.chromeOutline(
                                                selection.wrappedValue.uppercased() == hex.uppercased()
                                                    ? 0.92
                                                    : 0.22
                                            ),
                                            lineWidth: selection.wrappedValue.uppercased() == hex.uppercased()
                                                ? 2
                                                : 1
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                            .contentShape(Rectangle())
                            // The ring that marks the current swatch is a stroke
                            // change only; the trait carries it for everyone else.
                            .accessibilityLabel(
                                appUILocalization.subtitleEditorA11yText(
                                    .swatchLabel,
                                    ["hex": hex.replacingOccurrences(of: "#", with: "").uppercased()]
                                )
                            )
                            .accessibilityAddTraits(
                                selection.wrappedValue.uppercased() == hex.uppercased()
                                    ? .isSelected
                                    : []
                            )
                            .accessibilityIdentifier("button.subtitle_style.color.\(hex.replacingOccurrences(of: "#", with: ""))")
                        }
                    }
                    .padding(.horizontal, TaptionDesignMetrics.hairlineSpacing)
                    .padding(.vertical, 1)
                }
                // IPHN019A1: the swatch strip scrolls inside whatever width is
                // left. Its ideal width (every swatch) used to widen the whole
                // style column on iPhone, clipping the bold toggle and the
                // shadow tab at the panel's right edge.
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    func colorPickerBinding(_ selection: Binding<String>) -> Binding<Color> {
        Binding<Color>(
            get: {
                SpeakerPalette.color(hex: selection.wrappedValue)
            },
            set: { color in
                selection.wrappedValue = Self.hexString(from: color)
            }
        )
    }

    /// UXD015H T7: one control-label style (14 pt semibold, the Settings
    /// popup's label role) instead of an 11 pt muted regular caption.
    func controlLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(
                size: TaptionTypographyMetrics.panelTitleFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .fixedSize(horizontal: false, vertical: true)
    }

    func controlRow<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            controlLabel(title)
                .frame(width: horizontalSizeClass == .compact ? 112 : 170, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }

    /// Project Save and app-level defaults are deliberately separate. Reset and
    /// Load only replace the draft; Save as My Default only writes the app
    /// default; the trailing Save applies the project and closes the popup.
    var footer: some View {
        HStack(spacing: TaptionDesignMetrics.compactSpacing) {
            Button(uiText(
                key: "subtitle_style.load_defaults",
                source: AppUIStrings.subtitleStyleResetTitle
            )) {
                draft = SubtitleStyleSettings.desktopDefault.normalized
                draftSubtitleSaveFormat = .plain
            }
            .buttonStyle(.plain)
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
            .taptionButtonFamilyHitTarget(.touchWidgetAction)
            .accessibilityIdentifier("button.subtitle_style.reset")

            TaptionPopupMenu(title: uiText(AppUIStrings.subtitleStyleMyDefaultsTitle), systemImage: "slider.horizontal.3") {
                Button(uiText(
                    key: "subtitle_style.load_saved_default",
                    source: AppUIStrings.subtitleStyleLoadUserDefaultTitle
                )) {
                    let loaded = onLoadUserDefault().normalized
                    draft = loaded
                    draftSubtitleSaveFormat = loaded.usesSpeakerColorTags
                        ? .speakerColorTags
                        : .plain
                }
                Button(uiText(AppUIStrings.subtitleStyleSaveAsUserDefaultTitle)) {
                    onSaveUserDefault(Self.userDefaultSettings(
                        draft: draft, subtitleSaveFormat: draftSubtitleSaveFormat
                    ))
                }
                Button(uiText(AppUIStrings.subtitleStylePresetsOverlayTitle)) {
                    openPresetLibrary()
                }
                .accessibilityIdentifier("button.subtitle_style.presets.open")
            } label: {
                HStack(spacing: TaptionDesignMetrics.microSpacing) {
                    Text(uiText(AppUIStrings.subtitleStyleMyDefaultsTitle))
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
            .accessibilityIdentifier("menu.subtitle_style.my_defaults")

            Spacer()

            // UXD015H C15: this Save applies the draft and closes the popup,
            // unlike Settings/Auto Caption Save, so the label says so.
            Button(uiText(
                key: "uxd.c3.style.save_and_close",
                source: "Save & Close"
            )) {
                onSetSubtitleSaveFormat(draftSubtitleSaveFormat)
                onApply(draft.normalized)
            }
            .buttonStyle(.plain)
            .font(TaptionButtonFamily.listRowAction.metrics.font())
            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
            .frame(height: TaptionButtonFamily.touchWidgetAction.metrics.visibleHeight)
            .padding(
                .horizontal,
                TaptionButtonFamily.listRowAction.metrics.horizontalPadding
            )
            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
            .taptionSoftControlChrome(
                border: editorInterfaceSettings.palette.chromeOutline(0.16)
            )
            .taptionButtonFamilyHitTarget(.touchWidgetAction)
            .accessibilityIdentifier("button.subtitle_style.save")
        }
    }

    nonisolated static let textColorRecommendations = [
        "#FFFFFF",
        "#00B7FF",
        "#39FF14",
        "#FFCC00",
        "#FF5C8A",
        "#FF3B30",
        "#B8E986",
        "#FFD6A5",
        "#CDB4DB",
        "#000000"
    ]

    nonisolated static let effectColorRecommendations = [
        "#000000",
        "#1F2937",
        "#FFFFFF",
        "#00B7FF",
        "#39FF14",
        "#FFCC00",
        "#FF3B30",
        "#8E44AD",
        "#2ECC71",
        "#F39C12"
    ]

    nonisolated static let backgroundColorRecommendations = [
        "#FFF3B0",
        "#FFD6A5",
        "#FFCAD4",
        "#F4C2C2",
        "#F6D6AD",
        "#F7C6C7",
        "#CDE7BE",
        "#BFE3EC",
        "#D8C4F2",
        "#C9D6FF"
    ]

    nonisolated static let avatarBackgroundColorRecommendations = [
        "#FFFFFF",
        "#000000",
        "#579DFF",
        "#75C76B",
        "#FF9F2F",
        "#D682FF",
        "#FF5C8A",
        "#FFD166",
        "#2EC4B6"
    ]

    static let srtColorRecommendations = [
        "#579DFF",
        "#75C76B",
        "#FF9F2F",
        "#D682FF",
        "#FFFFFF",
        "#00B7FF",
        "#39FF14",
        "#FFCC00",
        "#FF3B30",
        "#FF5C8A",
        "#B8E986",
        "#FFD6A5",
        "#CDB4DB",
        "#2EC4B6",
        "#F72585",
        "#000000"
    ]

    private static func hexString(from color: Color) -> String {
        let uiColor = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "#FFFFFF"
        }
        return String(
            format: "#%02X%02X%02X",
            Int(round(red * 255)),
            Int(round(green * 255)),
            Int(round(blue * 255))
        )
    }

    var popupWidth: CGFloat {
        PopupViewportPolicy.primaryEditorPreferredSize(
            compact: horizontalSizeClass == .compact
        ).width
    }

    var popupHeight: CGFloat {
        PopupViewportPolicy.primaryEditorPreferredSize(
            compact: horizontalSizeClass == .compact
        ).height
    }

    func cancelAndDismiss() {
        onChange(settings.normalized)
        onCancel()
    }

    @ViewBuilder
    func sliderRow(
        _ title: String,
        value: Binding<Int>,
        range: ClosedRange<Int>,
        step: Int,
        valueLabel: ((Int) -> String)? = nil
    ) -> some View {
        let decreaseAccessibilityLabel = title + ", "
            + uiText(AppUIStrings.settingsSliderDecreaseAccessibilityTitle)
        let increaseAccessibilityLabel = title + ", "
            + uiText(AppUIStrings.settingsSliderIncreaseAccessibilityTitle)

        let control = SettingsPopupSliderValueControl(
            value: Binding<Double>(
                get: { Double(value.wrappedValue) },
                set: { value.wrappedValue = Int($0.rounded()) }
            ),
            range: Double(range.lowerBound)...Double(range.upperBound),
            step: Double(step),
            valueText: valueLabel?(value.wrappedValue) ?? "\(value.wrappedValue)",
            minLabel: "\(range.lowerBound)",
            maxLabel: "\(range.upperBound)",
            decreaseAccessibilityLabel: decreaseAccessibilityLabel,
            increaseAccessibilityLabel: increaseAccessibilityLabel,
            accessibilityID: "slider.subtitle_style.\(title)"
        )

        // The shared slider control is 140 pt wide with 44 pt bound buttons, so
        // the compact popup stacks the title above it instead of clipping it.
        if horizontalSizeClass == .compact {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                controlLabel(title)
                control
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            controlRow(title: title) { control }
        }
    }

    func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    // Key-based localization for controls whose English source is (or may be)
    // shared with other controls, so they must not collide in the flat .strings
    // source keyspace. English falls back to `source`.
    func uiText(key: String, source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }
}

enum StyleTab: String, CaseIterable {
    case text
    case background
    case speaker
    case system
    case decor

    var title: String {
        switch self {
        case .text:
            return AppUIStrings.subtitleStyleTextTabTitle
        case .background:
            return AppUIStrings.subtitleStyleBackgroundTabTitle
        case .speaker:
            return AppUIStrings.subtitleStyleSpeakerTabTitle
        case .system:
            return AppUIStrings.subtitleStyleSystemTabTitle
        case .decor:
            return AppUIStrings.decorTabTitle
        }
    }
}

enum SubtitleStyleEffectTab: String, CaseIterable {
    case text
    case border
    case shadow

    var title: String {
        switch self {
        case .text:
            return AppUIStrings.subtitleStyleTextTabTitle
        case .border:
            return AppUIStrings.subtitleStyleBorderTabTitle
        case .shadow:
            return AppUIStrings.subtitleStyleShadowTitle
        }
    }
}

private struct TransparentCheckerboardView: View {
    let squareSize: CGFloat

    var body: some View {
        Canvas { context, size in
            let tileSize = max(4, squareSize)
            let columns = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.08, green: 0.085, blue: 0.09)))

            for row in 0...rows {
                for column in 0...columns {
                    let isLightTile = (row + column).isMultiple(of: 2)
                    let rect = CGRect(
                        x: CGFloat(column) * tileSize,
                        y: CGFloat(row) * tileSize,
                        width: tileSize,
                        height: tileSize
                    )
                    let color = isLightTile
                        ? Color.white.opacity(0.20)
                        : Color.black.opacity(0.18)
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .overlay(
            LinearGradient(
                colors: [
                    Color.black.opacity(0.22),
                    Color.black.opacity(0.04),
                    Color.black.opacity(0.24)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .accessibilityHidden(true)
    }
}
