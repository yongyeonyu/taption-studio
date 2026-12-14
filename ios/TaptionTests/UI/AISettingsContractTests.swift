import Foundation
import Testing
@testable import Taption

struct AISettingsContractTests {
    @Test @MainActor func reapplyCorrectionsUsesCurrentDraftWithoutSavingIt() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsReapplyDraft.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let editor = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        #expect(editor.addRule(from: "teh", to: "the", scopeLanguage: "en"))
        let note = editor.applicationNote
        let model = ContentViewModel(previewMode: true)
        model.subtitles = [SubtitleSegment(index: 1, start: 1, end: 2, text: "say teh word")]
        let before = model.subtitles
        let emptyOutcome = WordCorrectionSubtitleApplier.apply(
            WordCorrectionNoteStore(directory: directory).load(), to: before, language: "en")
        #expect(!emptyOutcome.didChange, "Saved-note negative control must not see the draft")
        #expect(await model.applyWordCorrectionsAsync(language: "en", note: note) == 1)
        #expect(model.subtitles[0].text == "say the word")
        #expect(model.subtitles[0].id == before[0].id)
        #expect(model.subtitles[0].start == 1 && model.subtitles[0].end == 2)
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.isEmpty)
        #expect(editor.hasUnsavedChanges)
        editor.discard()
        #expect(editor.rules.isEmpty && note.rules.count == 1, "Captured input must be an immutable value")
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == before)
    }

    @Test @MainActor func applicationSnapshotReflectsDisabledAndDeletedDraftRules() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsReapplyDisabled.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let editor = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        #expect(editor.addRule(from: "teh", to: "the"))
        let saved = editor.applicationNote
        let id = try #require(editor.rules.first?.id)
        editor.setEnabled(false, ruleID: id)
        #expect(editor.applicationNote.rules.first?.enabled == false)
        #expect(saved.rules.first?.enabled == true)
        editor.deleteRules(at: IndexSet(integer: 0))
        #expect(editor.applicationNote.rules.isEmpty)
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.isEmpty)
    }

    @Test func registryListsOnlyTheApprovedProviderIdentities() {
        let registry = AIProviderCapabilityRegistry()

        #expect(
            registry.providers.map(\.id) == [
                .appleFoundationModels,
                .downloadedLocalLLM,
                .claude,
                .chatGPTOpenAI,
                .gemini,
                .muse,
                .pickle,
                .futureApproved
            ]
        )

        for provider in registry.providers {
            let expectedAvailability: AIProviderAvailability =
                provider.id == .appleFoundationModels ? .unavailable : .notAdmitted
            #expect(provider.availability == expectedAvailability)
            for capability in AIProviderCapability.allCases {
                // A provider without the capability reports `.unavailable`.
                let expected = provider.capabilities.contains(capability)
                    ? expectedAvailability
                    : .unavailable
                #expect(provider.availability(for: capability) == expected)
            }
        }
    }

    @Test @MainActor func stateAndCoordinatorExposeImmutableRegistryRows() {
        let registry = AIProviderCapabilityRegistry()
        let state = AISettingsState(registry: registry)
        let coordinator = AISettingsCoordinator(registry: registry)

        #expect(state.rows.count == registry.providers.count)
        #expect(state.providerRows == state.rows)
        #expect(coordinator.state == state)
        #expect(state.rows.map(\.id) == registry.providers.map(\.id))
    }

    @Test func settingsCategoryKeepsAIAfterSpeech() {
        #expect(
            Array(EditorSettingsPopupView.SettingsCategory.allCases) == [
                .control,
                .display,
                .speech,
                .ai,
                .system
            ]
        )
        #expect(EditorSettingsPopupView.SettingsCategory.ai.localizationKey == "settings.category.ai")
    }

    @Test func aiSettingsKeepsTheFixedInnerTabOrder() {
        #expect(
            AISettingsTab.allCases == [
                .apiKeys,
                .agentConnection,
                .apiConnection,
                .subtitleLearning,
                .correctionNotes
            ]
        )
    }

    /// AITAB1213 (owner 2026-12-13): five sub-tabs, named as approved.
    @Test @MainActor func aiSubTabsCarryTheApprovedTitlesInEnglishAndKorean() {
        let english = AppUILocalization(language: .english)
        let korean = AppUILocalization(language: .korean)
        #expect(AISettingsTab.allCases.map { english.text($0.titleSource) } == [
            "API Keys", "AI Agent Connection", "AI API Connection",
            "Subtitle Learning", "Correction Notes"
        ])
        #expect(Array(AISettingsTab.allCases.map { korean.text($0.titleSource) }.prefix(3)) == [
            "API 키", "AI 에이전트 연결", "AI API 연결"
        ])
        // The former "AI Services" tab keeps its identifier.
        #expect(AISettingsTab.agentConnection.rawValue == "providers")
    }

    @Test @MainActor func onlyCorrectionNotesOpensWithoutTheConnectionPreview() {
        #expect(AISettingsTab.allCases.filter { $0.isEnabled(connectionPreviewEnabled: false) }
            == [.correctionNotes])
        #expect(AISettingsTab.allCases.filter { $0.isEnabled(connectionPreviewEnabled: true) }
            == [.apiKeys, .agentConnection, .apiConnection, .correctionNotes])
    }

    /// Owner 2026-12-14 ("API 키 탭에만"): exactly one place.
    @Test @MainActor func cloudKeyCardsAreInAPIKeysWhileTheAITabIsOpenAndInSystemWhileItIsClosed() {
        // AI tab open: API Keys only, System no longer shows them.
        #expect(SettingsCloudKeySectionPlacement.shows(.aiAPIKeys, connectionPreviewEnabled: true))
        #expect(!SettingsCloudKeySectionPlacement.shows(.system, connectionPreviewEnabled: true))
        #expect(AISettingsTab.apiKeys.isEnabled(connectionPreviewEnabled: true))
        // AI tab closed: System keeps them; API Keys cannot be reached.
        #expect(SettingsCloudKeySectionPlacement.shows(.system, connectionPreviewEnabled: false))
        #expect(!SettingsCloudKeySectionPlacement.shows(.aiAPIKeys, connectionPreviewEnabled: false))
        #expect(!AISettingsTab.apiKeys.isEnabled(connectionPreviewEnabled: false))
        // Never both, never neither.
        for enabled in [false, true] {
            let shown = [SettingsCloudKeySectionPlacement.Surface.system, .aiAPIKeys].filter {
                SettingsCloudKeySectionPlacement.shows($0, connectionPreviewEnabled: enabled)
            }
            #expect(shown.count == 1)
        }
        #expect(AISettingsAPIKeyEntry.allCases == [.claude, .cartesiaInk, .elevenLabsScribe])
        #expect(AISettingsAPIKeyEntry.allCases.map(\.cloudSTTProvider)
            == [nil, .cartesiaInk, .elevenLabsScribe])
    }

    /// AIKEYC1214: the API Keys header must not tell the user every key
    /// stays on this device: the Claude key is stored synchronizable and syncs
    /// through iCloud Keychain; only the speech keys are this-device-only.
    @Test func apiKeysHeaderSaysTheClaudeKeySyncsAndSpeechKeysStayOnDevice() throws {
        let english = AppUIStrings.settingsAIAPIKeysDetail
        #expect(!english.contains("on this device only"))
        #expect(english.contains("iCloud Keychain"))
        #expect(english.contains("speech recognition keys stay on this device"))
        let koPath = try #require(Bundle.main.path(forResource: "ko", ofType: "lproj"))
        let korean = try #require(Bundle(path: koPath))
            .localizedString(forKey: "settingsAIAPIKeysDetail", value: nil, table: nil)
        #expect(!korean.contains("이 기기의 키체인에만"))
        #expect(korean.contains("iCloud 키체인"))
        #expect(korean.contains("음성 인식 키는 이 기기에만"))
    }

    @Test func aSavedKeyIsMaskedToItsLastFourCharacters() {
        #expect(AISettingsKeyMask.hint(for: nil) == nil)
        #expect(AISettingsKeyMask.hint(for: "") == nil)
        #expect(AISettingsKeyMask.hint(for: "sk_abcdefgh1234") == "••••1234")
        // Too short to hide behind four characters: nothing of it is shown.
        #expect(AISettingsKeyMask.hint(for: "abc12345") == "••••")
    }

    @Test func speechAPIRowsReportTheSameConnectionTheAutoCaptionListUses() {
        let none = AISettingsSpeechAPIRow.rows(status: SpeechRecognitionOptionalEngineStatus())
        #expect(none.map(\.engine) == [.deepgram, .elevenLabsScribe, .cartesiaInk])
        #expect(none.allSatisfy { !$0.isConnected })
        #expect(none.allSatisfy { $0.statusSource == AppUIStrings.settingsAISpeechAPINotConnectedStatus })

        let some = AISettingsSpeechAPIRow.rows(
            status: SpeechRecognitionOptionalEngineStatus(connectedCloudEngines: [.cartesiaInk])
        )
        #expect(some.map(\.isConnected) == [false, false, true])
        #expect(some[2].statusSource == AppUIStrings.sttModelCloudConnectedStatus)
    }

    @Test @MainActor func correctionNoteDraftWaitsForParentApplyOrCancel() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsContractTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let model = WordCorrectionNoteEditorViewModel(
            directory: directory,
            defersPersistence: true
        )
        let store = WordCorrectionNoteStore(directory: directory)

        model.addRule(from: "teh", to: "the")
        #expect(model.hasUnsavedChanges)
        #expect(store.load().rules.isEmpty)

        model.discard()
        #expect(!model.hasUnsavedChanges)
        #expect(model.rules.isEmpty)

        model.addRule(from: "colour", to: "color")
        #expect(model.commit())
        #expect(store.load().rules.map(\.from) == ["colour"])
    }

    @Test @MainActor func immediatePreferenceModeDoesNotReportAnUnsavedDraft() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsImmediateTests.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let originalPreference = SubtitleLearningPreferences
            .autoApplyWordCorrectionsAfterRecognition
        defer {
            SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition =
                originalPreference
        }

        let model = WordCorrectionNoteEditorViewModel(directory: directory)
        model.setAutoApplyAfterRecognition(!model.autoApplyAfterRecognition)

        #expect(!model.hasUnsavedChanges)
    }

    @Test @MainActor func failedDeferredSaveKeepsTheDraftOpen() throws {
        let blockingDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsBlockedSave.\(UUID().uuidString)")
        try Data("not-a-directory".utf8).write(to: blockingDirectory)
        defer { try? FileManager.default.removeItem(at: blockingDirectory) }

        let model = WordCorrectionNoteEditorViewModel(
            directory: blockingDirectory,
            defersPersistence: true
        )
        model.addRule(from: "draft", to: "saved")

        #expect(!model.commit())
        #expect(model.hasUnsavedChanges)
        #expect(model.rules.map(\.from) == ["draft"])
    }

    @Test @MainActor func blankCorrectionSourceIsRejectedWithoutMutatingTheDraft() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsBlankRule.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let model = WordCorrectionNoteEditorViewModel(
            directory: directory,
            defersPersistence: true
        )

        #expect(!model.addRule(from: " \n\t", to: "replacement"))
        #expect(model.rules.isEmpty)
        #expect(!model.hasUnsavedChanges)
        #expect(model.lastMessage == AppUIStrings.settingsWordCorrectionEnterSourceMessage)
    }

    @Test @MainActor func acceptedSuggestionDraftSurvivesParentCancel() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsAcceptedCancel.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let rule = try await seedSuggestion(in: directory)
        let evidenceURL = directory.appendingPathComponent("correction-suggestions-v1.json")
        let evidence = try Data(contentsOf: evidenceURL)
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        try await waitForSuggestions { model.suggestions.count == 1 }

        model.acceptSuggestion(rule)
        try await waitForSuggestions { model.suggestions.isEmpty }
        #expect(model.hasUnsavedChanges)
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.isEmpty)
        #expect(try Data(contentsOf: evidenceURL) == evidence)

        model.discard()
        try await waitForSuggestions { model.suggestions.count == 1 }
        #expect(model.rules.isEmpty)
        #expect(!model.hasUnsavedChanges)
        #expect(try Data(contentsOf: evidenceURL) == evidence)
    }

    @Test @MainActor func acceptedSuggestionIsHiddenOnlyAfterParentCommit() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsAcceptedCommit.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let rule = try await seedSuggestion(in: directory)
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        try await waitForSuggestions { model.suggestions.count == 1 }
        model.acceptSuggestion(rule)
        try await waitForSuggestions { model.suggestions.isEmpty }

        #expect(model.commit())
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.map(\.contentKey) == [rule.contentKey])
        try await waitForSuggestions {
            (try? self.persistedSuggestions(in: directory).isEmpty) == true
        }
        #expect(!model.hasUnsavedChanges)
    }

    @Test @MainActor func deletedAcceptanceDraftDoesNotHideTheRecommendation() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsAcceptedDelete.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let rule = try await seedSuggestion(in: directory)
        let evidenceURL = directory.appendingPathComponent("correction-suggestions-v1.json")
        let evidence = try Data(contentsOf: evidenceURL)
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        try await waitForSuggestions { model.suggestions.count == 1 }
        model.acceptSuggestion(rule)
        try await waitForSuggestions { model.suggestions.isEmpty }
        model.deleteRules(at: IndexSet(integer: 0))

        #expect(model.commit())
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.isEmpty)
        #expect(try Data(contentsOf: evidenceURL) == evidence)
        let reopened = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        try await waitForSuggestions { reopened.suggestions.count == 1 }
    }

    @Test @MainActor func failedAcceptedSuggestionCommitPreservesEvidenceAndDraft() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AISettingsAcceptedFailure.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let rule = try await seedSuggestion(in: directory)
        let evidenceURL = directory.appendingPathComponent("correction-suggestions-v1.json")
        let evidence = try Data(contentsOf: evidenceURL)
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        try await waitForSuggestions { model.suggestions.count == 1 }
        model.acceptSuggestion(rule)
        try await waitForSuggestions { model.suggestions.isEmpty }
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent(WordCorrectionNoteStore.fileName),
            withIntermediateDirectories: true
        )

        #expect(!model.commit())
        #expect(model.hasUnsavedChanges)
        #expect(model.rules.map(\.contentKey) == [rule.contentKey])
        #expect(try Data(contentsOf: evidenceURL) == evidence)
        model.discard()
        try await waitForSuggestions { model.suggestions.count == 1 }
    }

    @MainActor private func seedSuggestion(in directory: URL) async throws -> WordCorrectionRule {
        _ = await CorrectionSuggestionPersistence.shared.record([
            WordCorrectionLearningObservation(before: "say teh", after: "say the",
                cueIdentity: UUID().uuidString, language: "eng")
        ], directory: directory)
        let suggestions = await CorrectionSuggestionPersistence.shared.suggestions(
            existingNote: WordCorrectionNote(), language: "eng", directory: directory
        )
        return try #require(suggestions.first)
    }

    @MainActor private func waitForSuggestions(_ condition: () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        try #require(condition(), "Suggestion refresh did not settle")
    }

    private func persistedSuggestions(in directory: URL) throws -> [WordCorrectionRule] {
        let evidence = try Data(contentsOf: directory.appendingPathComponent("correction-suggestions-v1.json"))
        return try JSONDecoder().decode(CorrectionSuggestionAccumulator.self, from: evidence)
            .suggestions(minOccurrences: 1, existingNote: WordCorrectionNote(), language: "eng")
    }

    @Test func categorySourceIsReadOnlyAndUsesStableAccessibilityIdentifiers() throws {
        let source = try String(contentsOf: repositoryURL(
            "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+AISettings.swift"
        ), encoding: .utf8)

        #expect(source.contains("AISettingsCategoryView"))
        #expect(source.contains("items: AISettingsTab.allCases"))
        #expect(source.contains("button.settings.ai.tab."))
        #expect(!source.contains(".accessibilityIdentifier(\"tabs.settings.ai\")"))
        #expect(source.contains("SubtitleLearningHostView("))
        #expect(source.contains("section.settings.ai"))
        #expect(source.contains("row.settings.ai.provider."))
        #expect(source.contains("capability."))
        #expect(!source.contains("Button("))
        #expect(!source.contains("URLSession"))
        #expect(!source.contains("downloadModel"))
        #expect(!source.contains("connectProvider"))
        #expect(!source.contains("NavigationStack"))
        #expect(!source.contains("navigationDestination"))

        let popupSource = try String(contentsOf: repositoryURL(
            "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
        ), encoding: .utf8)
        #expect(popupSource.contains("correctionNoteModel.commit() else"))

        let correctionEditorSource = try String(contentsOf: repositoryURL(
            "ios/Taption/UI/Release/Features/SubtitleLearning/WordCorrectionNoteEditorView.swift"
        ), encoding: .utf8)
        #expect(correctionEditorSource.contains("if model.addRule"))
        #expect(correctionEditorSource.contains(".whitespacesAndNewlines"))
    }

    @Test func settingsCatalogContainsEnglishAndKoreanAIEntries() throws {
        let data = try Data(contentsOf: repositoryURL("Language/screens/settings.json"))
        let payload = try #require(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let entries = try #require(payload["entries"] as? [[String: Any]])
        let byVariable: [String: [String: Any]] = Dictionary(
            uniqueKeysWithValues: entries.compactMap { entry in
                guard let variable = entry["variable"] as? String else { return nil }
                return (variable, entry)
            }
        )

        let requiredVariables = [
            "settingsCategoryAITitle",
            "settingsAIAvailabilitySectionTitle",
            "settingsAIAvailabilitySectionDetail",
            "settingsAIProvidersSectionTitle",
            "settingsAICorrectionNotesTabTitle",
            "settingsAIProviderAppleFoundationModelsTitle",
            "settingsAIProviderAppleFoundationModelsDetail",
            "settingsAIProviderDownloadedLocalLLMTitle",
            "settingsAIProviderDownloadedLocalLLMDetail",
            "settingsAIProviderChatGPTOpenAITitle",
            "settingsAIProviderChatGPTOpenAIDetail",
            "settingsAIProviderGeminiTitle",
            "settingsAIProviderGeminiDetail",
            "settingsAIProviderFutureApprovedTitle",
            "settingsAIProviderFutureApprovedDetail",
            "settingsAICapabilityTranslationTitle",
            "settingsAICapabilityProofreadingTitle",
            "settingsAICapabilityTrainingTitle",
            "settingsAIAvailabilityAvailableTitle",
            "settingsAIAvailabilityUnavailableTitle",
            "settingsAIAvailabilityNotAdmittedTitle",
            "settingsAIAvailabilityModelRequiredTitle",
            "settingsAIAvailabilityDownloadInProgressTitle",
            "settingsAIAvailabilityConnectedTitle",
            "settingsAIAvailabilityConsentRequiredTitle",
            "settingsAIAvailabilityErrorTitle",
            "settingsSubtitleLearningMyTrainingSourceTitle",
            "settingsSubtitleLearningBuiltinSourceTitle",
            "settingsSubtitleLearningGenericSourceTitle",
            "settingsSubtitleLearningTrainingMessage",
            "settingsSubtitleLearningCaptionsChangedMessage",
            "settingsSubtitleLearningSaveFailedMessage",
            "settingsSubtitleLearningCompleteActiveTemplate",
            "settingsSubtitleLearningValidationFailedMessage",
            "settingsSubtitleLearningMoreSamplesMessage",
            "settingsSubtitleLearningExportDatasetTitle",
            "settingsSubtitleLearningImportArtifactTitle",
            "settingsSubtitleLearningVerifyArtifactTitle",
            "settingsSubtitleLearningActivateArtifactTitle",
            "settingsSubtitleLearningRemoveArtifactTitle",
            "settingsSubtitleLearningProposalTitle",
            "settingsSubtitleLearningProposalDetail",
            "settingsSubtitleLearningGenerateProposalTitle",
            "settingsSubtitleLearningReviewChangesTitle",
            "settingsSubtitleLearningProposalIdleTitle",
            "settingsSubtitleLearningProposalRunningTemplate",
            "settingsSubtitleLearningProposalReadyTemplate",
            "settingsSubtitleLearningProposalNoChangesMessage",
            "settingsSubtitleLearningProposalAppliedMessage",
            "settingsSubtitleLearningProposalCancelledMessage",
            "settingsSubtitleLearningProposalFailedMessage",
            "settingsSubtitleLearningProposalFramesTemplate",
            "settingsWordCorrectionEnterSourceMessage",
            "settingsWordCorrectionSaveFailedMessage"
        ]

        for variable in requiredVariables {
            let entry = try #require(byVariable[variable])
            #expect(entry["eng"] as? String == entry["source"] as? String)
            #expect((entry["kor"] as? String)?.isEmpty == false)
        }

        let categoryEntry = try #require(byVariable["settingsCategoryAITitle"])
        #expect(categoryEntry["key"] as? String == "settings.category.ai")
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
