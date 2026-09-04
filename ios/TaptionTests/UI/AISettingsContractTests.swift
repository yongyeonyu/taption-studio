import Foundation
import Testing
@testable import Taption

struct AISettingsContractTests {
    @Test func registryListsOnlyTheApprovedProviderIdentities() {
        let registry = AIProviderCapabilityRegistry()

        #expect(
            registry.providers.map(\.id) == [
                .appleFoundationModels,
                .downloadedLocalLLM,
                .chatGPTOpenAI,
                .gemini,
                .futureApproved
            ]
        )

        for provider in registry.providers {
            let expectedAvailability: AIProviderAvailability =
                provider.id == .appleFoundationModels ? .unavailable : .notAdmitted
            #expect(provider.availability == expectedAvailability)
            for capability in AIProviderCapability.allCases {
                #expect(provider.availability(for: capability) == expectedAvailability)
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
                .providers,
                .subtitleLearning,
                .correctionNotes
            ]
        )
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
            "ios/Taption/UI/Release/SubtitleLearning/WordCorrectionNoteEditorView.swift"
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
