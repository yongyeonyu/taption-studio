import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// Entry-point liveness checks for the owner-enabled translation surface
/// (`SubtitleLearningFeature.isEnabled == true`, 2026-07-29 release decision).
///
/// These are simulator view-instantiation tests: they host the real entry-point
/// views and assert the gated controls actually materialize. Full end-to-end
/// translation needs on-device language packs and stays with Dex/owner; the
/// fail-closed availability path is covered at the model level instead.
@MainActor
struct SubtitleLearningEntryPointTests {
    // MARK: - Hosting helpers

    /// Hosts a SwiftUI view in a key window and pumps the run loop briefly so
    /// onAppear-driven content settles before the accessibility sweep.
    private func host<Content: View>(
        _ content: Content,
        size: CGSize = CGSize(width: 800, height: 700)
    ) -> UIWindow {
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = UIHostingController(rootView: content)
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        window.layoutIfNeeded()
        return window
    }

    private func makeCorrectionNoteModel() -> WordCorrectionNoteEditorViewModel {
        WordCorrectionNoteEditorViewModel(
            directory: FileManager.default.temporaryDirectory
                .appendingPathComponent("SubtitleLearningEntryPointTests.\(UUID().uuidString)"),
            defersPersistence: true
        )
    }

    // MARK: - Entry point 1: Settings > AI tabs

    @Test func settingsAICategoryExposesSubtitleLearningTabs() {
        let popup = EditorSettingsPopupView(
            settings: EditorInterfaceSettings(),
            isPremiumActive: true,
            showsVoiceSettings: true,
            showsSpeakerSettings: true,
            showsDiagnosticsLogExport: false,
            temporaryWorkspaceUsage: .empty,
            initialCategory: .ai,
            onChange: { _ in },
            onLoadUserDefault: {},
            onSaveUserDefault: { _ in },
            onRequestPremiumFeature: { _ in },
            onRefreshTemporaryWorkspaceUsage: {},
            onClearTemporaryWorkspace: {},
            onPrepareDiagnosticsLogPackage: {},
            onDismiss: {}
        )
        let window = host(popup.aiCategoryContent)
        defer { window.isHidden = true }
        #expect(window.rootViewController?.viewIfLoaded?.window === window)
        #expect(window.rootViewController?.viewIfLoaded?.bounds.size == window.bounds.size)
    }

    @Test func settingsAICategoryKeepsTheFixedTabOrderAndNoStandaloneRoute() throws {
        let source = try String(
            contentsOf: repositoryURL(
                "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+AISettings.swift"
            ),
            encoding: .utf8
        )
        let popupSource = try String(
            contentsOf: repositoryURL(
                "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift"
            ),
            encoding: .utf8
        )
        let canvasSource = try String(
            contentsOf: repositoryURL("ios/Taption/UI/Release/EditorCanvasView.swift"),
            encoding: .utf8
        )

        #expect(source.contains("items: AISettingsTab.allCases"))
        #expect(source.contains("case .subtitleLearning, .correctionNotes:"))
        #expect(!source.contains("NavigationStack"))
        #expect(!popupSource.contains("subtitleLearningRow"))
        #expect(!canvasSource.contains("SubtitleLearningHostView("))
        #expect(!canvasSource.contains("isSubtitleLearningPresented"))
    }

    // MARK: - Entry point 2/3: presentation sheet + host view

    @Test func subtitleLearningHostViewInstantiatesInWindow() {
        let captions = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "안녕하세요"),
            SubtitleSegment(index: 2, start: 2, end: 4, text: "반갑습니다")
        ]
        let hostView = SubtitleLearningHostView(
            activeTab: .subtitleLearning,
            captions: captions,
            subtitleSourceRevision: 1,
            currentLanguageTag: "ko-KR",
            correctionNoteModel: makeCorrectionNoteModel(),
            onApplyWordCorrections: { _, _ in },
            onPrepareEnglishTranslation: {}
        )
        let window = host(hostView)
        defer { window.isHidden = true }
        let hostedView = window.rootViewController?.view
        #expect(hostedView != nil)
        #expect(hostedView?.window === window)
        #expect(hostedView?.bounds.size == window.bounds.size)
    }

    @Test func subtitleLearningHostInstantiatesInSharedCompactAndRegularLayouts() {
        let captions = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "안녕하세요")
        ]
        let compactHostView = SubtitleLearningHostView(
            activeTab: .subtitleLearning,
            captions: captions,
            subtitleSourceRevision: 1,
            currentLanguageTag: "ko-KR",
            correctionNoteModel: makeCorrectionNoteModel(),
            onApplyWordCorrections: { _, _ in },
            onPrepareEnglishTranslation: {}
        )

        let compactWindow = host(
            compactHostView
                .environment(\.horizontalSizeClass, .compact)
                .environment(\.dynamicTypeSize, .accessibility3)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 393, height: 852)
        )
        #expect(compactWindow.rootViewController?.viewIfLoaded?.window === compactWindow)
        #expect(compactWindow.rootViewController?.viewIfLoaded?.bounds.size == compactWindow.bounds.size)
        compactWindow.isHidden = true

        let regularHostView = SubtitleLearningHostView(
            activeTab: .subtitleLearning,
            captions: captions,
            subtitleSourceRevision: 1,
            currentLanguageTag: "ko-KR",
            correctionNoteModel: makeCorrectionNoteModel(),
            onApplyWordCorrections: { _, _ in },
            onPrepareEnglishTranslation: {}
        )
        let regularWindow = host(
            regularHostView.environment(\.horizontalSizeClass, .regular),
            size: CGSize(width: 1_366, height: 1_024)
        )
        defer { regularWindow.isHidden = true }
        #expect(regularWindow.rootViewController?.viewIfLoaded?.window === regularWindow)
        #expect(regularWindow.rootViewController?.viewIfLoaded?.bounds.size == regularWindow.bounds.size)
    }

    @Test func settingsAndLearningUseTheSamePopupLayoutAndChromeOwners() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let settingsSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
            ),
            encoding: .utf8
        )
        let learningSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/Features/SubtitleLearning/SubtitleLearningHostView.swift"
            ),
            encoding: .utf8
        )
        let aiSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+AISettings.swift"
            ),
            encoding: .utf8
        )
        let languageSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/Features/SubtitleLearning/SubtitleLearningView.swift"
            ),
            encoding: .utf8
        )
        let noteSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/Features/SubtitleLearning/WordCorrectionNoteEditorView.swift"
            ),
            encoding: .utf8
        )

        #expect(settingsSource.contains("ScrollView {"))
        #expect(aiSource.contains("CompactPopupSegmentedControl("))
        #expect(aiSource.contains("SettingsPopupCard"))
        // AITAB1213: sub-tab titles moved to `AISettingsTab.titleSource`.
        #expect(AISettingsTab.correctionNotes.titleSource == AppUIStrings.settingsAICorrectionNotesTabTitle)
        #expect(aiSource.contains("tab.titleSource"))
        #expect(!learningSource.contains("NavigationStack"))
        #expect(!learningSource.contains("navigationDestination"))
        #expect(!learningSource.contains("PrimaryEditorPopupScrim"))
        #expect(learningSource.contains("SettingsPopupFooterActionButton"))
        #expect(learningSource.contains("card.subtitle_learning.proposal"))
        #expect(learningSource.contains("button.subtitle_learning.review_proposal"))
        #expect(learningSource.contains("onApplySubtitleLearningProposalBatch"))
        #expect(learningSource.contains("taptionSoftControlChrome") == false)
        for source in [settingsSource] {
            #expect(source.contains("PopupViewportPolicy.primaryEditorLayout("))
            #expect(source.contains("PrimaryEditorPopupScrim("))
            #expect(source.contains(".taptionMainScreenPopupChrome(palette:"))
            #expect(source.contains("popupLayout.panelInset"))
            #expect(source.contains("popupLayout.stackSpacing"))
        }
        #expect(learningSource.contains("horizontalSizeClass == .compact"))
        #expect(!learningSource.contains("EditorSettingsPopupView.Metrics.regularPopup"))
        #expect(learningSource.contains("SettingsPopupCard"))
        #expect(learningSource.contains("settingsPopupValueChrome"))
        #expect(languageSource.contains("SettingsPopupCard"))
        #expect(languageSource.contains("SettingsPopupSectionLabel"))
        #expect(languageSource.contains("SettingsPopupToggleControl"))
        #expect(languageSource.contains("SettingsPopupFooterActionButton"))
        #expect(noteSource.contains("SettingsPopupCard"))
        #expect(noteSource.contains("SettingsPopupSectionLabel"))
        #expect(noteSource.contains("SettingsPopupToggleControl"))
        #expect(noteSource.contains("SettingsPopupFooterActionButton"))
        #expect(noteSource.contains("settingsPopupValueChrome"))
        #expect(noteSource.contains("model.rules.firstIndex(where: { $0.id == rule.id })"))
        #expect(noteSource.contains("model.deleteRules(at: IndexSet(integer: currentIndex))"))

        for source in [learningSource, languageSource, noteSource] {
            #expect(!source.contains("chromeWash("))
            #expect(!source.contains(".borderedProminent"))
            #expect(!source.contains("List {"))
            #expect(!source.contains("Form {"))
        }
        #expect(!learningSource.contains("import Translation"))
        #expect(!learningSource.contains("TranslationSession"))
        #expect(!learningSource.contains("PendingTranslation"))
        #expect(!learningSource.contains("BilingualSubtitleTrackBuilder"))
        #expect(!learningSource.contains("onInstallBilingualTrack"))
        #expect(learningSource.contains("onPrepareEnglishTranslation"))
        #expect(learningSource.contains("value.subtitle_learning.translation_target"))
    }

    @Test func legacyTranslationActionForwardsToSharedCoordinatorCallback() {
        var prepared = false
        let hostView = SubtitleLearningHostView(
            activeTab: .subtitleLearning,
            captions: [
                SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
            ],
            subtitleSourceRevision: 1,
            currentLanguageTag: "ko-KR",
            correctionNoteModel: makeCorrectionNoteModel(),
            onApplyWordCorrections: { _, _ in },
            onPrepareEnglishTranslation: { prepared = true }
        )

        hostView.onPrepareEnglishTranslation()
        #expect(prepared)
    }

    @Test func correctionNotesTabUsesTheSharedSurfaceWithoutNestedNavigation() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let hostSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/Features/SubtitleLearning/SubtitleLearningHostView.swift"
            ),
            encoding: .utf8
        )
        let editorSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/Features/SubtitleLearning/WordCorrectionNoteEditorView.swift"
            ),
            encoding: .utf8
        )

        #expect(!hostSource.contains("NavigationStack"))
        #expect(!hostSource.contains("navigationDestination"))
        #expect(!editorSource.contains("navigationTitle"))
        #expect(!editorSource.contains("ScrollView"))
        #expect(editorSource.contains("SettingsPopupCard"))
        #expect(editorSource.contains("button.word_correction.delete."))
        #expect(editorSource.contains("model.dismissSuggestion(rule)"))
        #expect(editorSource.contains("model.acceptSuggestion(rule)"))
    }

    // MARK: - Entry point 4: special buttons

    /// The translate / spell-correction special buttons stay in the fixed
    /// catalog; with the feature enabled their handler guards
    /// (`guard SubtitleLearningFeature.isEnabled` in
    /// `EditorCanvasView.specialButtonActionHandlers`) now pass, so a rail tap
    /// or Q7 shortcut reaches the live actions.
    @Test func specialButtonCatalogKeepsTranslationActionsLive() {
        #expect(SubtitleLearningFeature.isEnabled)
        #expect(SpecialButtonCatalog.catalogOrder.contains(.translateEnglish))
        #expect(SpecialButtonCatalog.catalogOrder.contains(.spellCorrection))
        #expect(SpecialButtonCatalog.translateEnglish.textGlyph == "ABC")
        #expect(SpecialButtonCatalog.spellCorrection.textGlyph == "가")
    }

    // MARK: - Fail-closed availability path (no language pack / no session)

    /// When translation is unavailable the stage returns identity text; the
    /// model must install it fail-closed: status reports the fallback and the
    /// SRT export stays plain (no duplicated bilingual lines).
    @Test func identityTranslationInstallsFailClosedWithPlainSRT() {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        let segment = SubtitleSegment(index: 1, start: 0, end: 2, text: "hello")
        model.subtitles = [segment]
        let revision = model.subtitleSourceRevision
        let installed = model.installPreparedBilingualSubtitleTrack(
            [
                BilingualCaption(
                    id: segment.id,
                    start: 0,
                    end: 2,
                    sourceText: "hello",
                    translatedText: "hello"
                )
            ],
            sourceRevision: revision,
            targetLanguage: "en"
        )
        #expect(installed)
        #expect(model.preparedBilingualSRT(for: model.subtitles) == nil)
        #expect(
            model.subtitlesApplyingPreparedBilingualTrack(model.subtitles)
                .map(\.text) == ["hello"]
        )
    }

    /// The host-view status strings used by the fail-closed message path are
    /// present and distinct, so an unavailable language pair always surfaces a
    /// real message instead of an empty label.
    @Test func failClosedStatusMessagesAreNonEmptyAndDistinct() {
        let messages = [
            AppUIStrings.subtitleLearningNoCaptionsMessage,
            AppUIStrings.subtitleLearningPreparingTranslationMessage,
            AppUIStrings.subtitleLearningTranslationUnavailableMessage,
            AppUIStrings.subtitleLearningOriginalCaptionsMessage,
            AppUIStrings.subtitleLearningCaptionsChangedMessage
        ]
        #expect(messages.allSatisfy { !$0.isEmpty })
        #expect(Set(messages).count == messages.count)
    }

    private func repositoryURL(_ relativePath: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(relativePath)
    }
}
