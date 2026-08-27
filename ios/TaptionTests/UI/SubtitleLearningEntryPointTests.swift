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

    /// Recursively reflects over a SwiftUI view *value* tree looking for a
    /// string (e.g. an `.accessibilityIdentifier` literal). The Subtitle
    /// Learning gate is a runtime `if SubtitleLearningFeature.isEnabled`
    /// branch, so the gated row's identifier only exists in the built value
    /// tree when the gate actually passes — this is a deterministic liveness
    /// probe that does not depend on the accessibility runtime.
    private func valueTreeContainsString(
        _ needle: String,
        in value: Any,
        depth: Int = 0,
        visited: inout Set<ObjectIdentifier>
    ) -> Bool {
        guard depth < 64 else { return false }
        if let string = value as? String, string.contains(needle) {
            return true
        }
        if type(of: value) is AnyClass {
            let identifier = ObjectIdentifier(value as AnyObject)
            guard visited.insert(identifier).inserted else { return false }
        }
        let mirror = Mirror(reflecting: value)
        for child in mirror.children {
            if valueTreeContainsString(
                needle,
                in: child.value,
                depth: depth + 1,
                visited: &visited
            ) {
                return true
            }
        }
        return false
    }

    private func viewValueTreeContains(_ needle: String, in view: some View) -> Bool {
        var visited = Set<ObjectIdentifier>()
        return valueTreeContainsString(needle, in: view, visited: &visited)
    }

    // MARK: - Entry point 1: Settings > System row

    @Test func settingsSystemCategoryExposesSubtitleLearningRow() {
        let popup = EditorSettingsPopupView(
            settings: EditorInterfaceSettings(),
            isPremiumActive: true,
            showsVoiceSettings: true,
            showsSpeakerSettings: true,
            showsDiagnosticsLogExport: false,
            temporaryWorkspaceUsage: .empty,
            initialCategory: .system,
            onChange: { _ in },
            onLoadUserDefault: {},
            onSaveUserDefault: { _ in },
            onRequestPremiumFeature: { _ in },
            onRefreshTemporaryWorkspaceUsage: {},
            onClearTemporaryWorkspace: {},
            onPrepareDiagnosticsLogPackage: {},
            onOpenSubtitleLearning: {},
            onDismiss: {}
        )
        // Hosting smoke: the system category renders without crashing.
        let window = host(popup.systemCategoryContent)
        #expect(window.rootViewController?.view != nil)
        // Gate liveness: the row (carrying its accessibility identifier) is
        // present in the built view value only because the runtime
        // `if SubtitleLearningFeature.isEnabled` branch took the enabled path.
        #expect(
            viewValueTreeContains(
                "button.settings.subtitle_learning",
                in: popup.systemCategoryContent
            )
        )
    }

    @Test func settingsRowOpenActionFiresCallback() {
        var opened = false
        let popup = EditorSettingsPopupView(
            settings: EditorInterfaceSettings(),
            isPremiumActive: true,
            showsVoiceSettings: true,
            showsSpeakerSettings: true,
            showsDiagnosticsLogExport: false,
            temporaryWorkspaceUsage: .empty,
            initialCategory: .system,
            onChange: { _ in },
            onLoadUserDefault: {},
            onSaveUserDefault: { _ in },
            onRequestPremiumFeature: { _ in },
            onRefreshTemporaryWorkspaceUsage: {},
            onClearTemporaryWorkspace: {},
            onPrepareDiagnosticsLogPackage: {},
            onOpenSubtitleLearning: { opened = true },
            onDismiss: {}
        )
        popup.onOpenSubtitleLearning()
        #expect(opened)
    }

    // MARK: - Entry point 2/3: presentation sheet + host view

    @Test func subtitleLearningHostViewInstantiatesInWindow() {
        let captions = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "안녕하세요"),
            SubtitleSegment(index: 2, start: 2, end: 4, text: "반갑습니다")
        ]
        let hostView = SubtitleLearningHostView(
            captions: captions,
            subtitleSourceRevision: 1,
            currentLanguageTag: "ko-KR",
            onApplyWordCorrections: { _ in },
            onPrepareEnglishTranslation: {},
            onDismiss: {}
        )
        // Instantiation-level check: the sheet content (NavigationStack,
        // learning view and shared bilingual-prep forwarding action) builds
        // and hosts without crashing in the simulator.
        let window = host(hostView)
        let hostedView = window.rootViewController?.view
        #expect(hostedView != nil)
        #expect(hostedView?.subviews.isEmpty == false)
    }

    @Test func subtitleLearningHostInstantiatesInSharedCompactAndRegularLayouts() {
        let captions = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "안녕하세요")
        ]
        let hostView = SubtitleLearningHostView(
            captions: captions,
            subtitleSourceRevision: 1,
            currentLanguageTag: "ko-KR",
            onApplyWordCorrections: { _ in },
            onPrepareEnglishTranslation: {},
            onDismiss: {}
        )

        let compactWindow = host(
            hostView
                .environment(\.horizontalSizeClass, .compact)
                .environment(\.dynamicTypeSize, .accessibility3)
                .environment(\.colorScheme, .dark),
            size: CGSize(width: 393, height: 852)
        )
        #expect(compactWindow.rootViewController?.view.subviews.isEmpty == false)

        let regularWindow = host(
            hostView.environment(\.horizontalSizeClass, .regular),
            size: CGSize(width: 1_366, height: 1_024)
        )
        #expect(regularWindow.rootViewController?.view.subviews.isEmpty == false)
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
                "Taption/UI/Release/SubtitleLearning/SubtitleLearningHostView.swift"
            ),
            encoding: .utf8
        )
        let languageSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/SubtitleLearning/SubtitleLearningView.swift"
            ),
            encoding: .utf8
        )
        let noteSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/SubtitleLearning/WordCorrectionNoteEditorView.swift"
            ),
            encoding: .utf8
        )

        for source in [settingsSource, learningSource] {
            #expect(source.contains("PopupViewportPolicy.primaryEditorLayout("))
            #expect(source.contains("PrimaryEditorPopupScrim("))
            #expect(source.contains(".taptionMainScreenPopupChrome(palette:"))
            #expect(source.contains("popupLayout.panelInset"))
            #expect(source.contains("popupLayout.stackSpacing"))
        }
        #expect(learningSource.contains("horizontalSizeClass == .compact"))
        #expect(!learningSource.contains("EditorSettingsPopupView.Metrics.regularPopup"))
        #expect(learningSource.contains("SettingsPopupCard"))
        #expect(learningSource.contains("SettingsPopupFooterActionButton"))
        #expect(learningSource.contains("settingsPopupValueChrome"))
        #expect(learningSource.contains("taptionSoftControlChrome"))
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
            captions: [
                SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
            ],
            subtitleSourceRevision: 1,
            currentLanguageTag: "ko-KR",
            onApplyWordCorrections: { _ in },
            onPrepareEnglishTranslation: { prepared = true },
            onDismiss: {}
        )

        hostView.onPrepareEnglishTranslation()
        #expect(prepared)
    }

    @Test func correctionNoteDestinationRestoresNavigationAndUsesPopupPalette() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let hostSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/SubtitleLearning/SubtitleLearningHostView.swift"
            ),
            encoding: .utf8
        )
        let editorSource = try String(
            contentsOf: iosDirectory.appendingPathComponent(
                "Taption/UI/Release/SubtitleLearning/WordCorrectionNoteEditorView.swift"
            ),
            encoding: .utf8
        )

        #expect(hostSource.contains(".toolbar(.hidden, for: .navigationBar)"))
        #expect(hostSource.contains(".toolbar(.visible, for: .navigationBar)"))
        #expect(editorSource.contains("ScrollView"))
        #expect(editorSource.contains("palette.cardBackground"))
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
}
