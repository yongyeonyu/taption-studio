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

    @Test func categorySourceIsReadOnlyAndUsesStableAccessibilityIdentifiers() throws {
        let source = try String(contentsOf: repositoryURL(
            "ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+AISettings.swift"
        ), encoding: .utf8)

        #expect(source.contains("AISettingsCategoryView"))
        #expect(source.contains("section.settings.ai"))
        #expect(source.contains("row.settings.ai.provider."))
        #expect(source.contains("capability."))
        #expect(!source.contains("Button("))
        #expect(!source.contains("URLSession"))
        #expect(!source.contains("downloadModel"))
        #expect(!source.contains("connectProvider"))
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
            "settingsAIAvailabilityErrorTitle"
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
