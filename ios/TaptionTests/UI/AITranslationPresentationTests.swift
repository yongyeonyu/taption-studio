import Foundation
import Testing
@testable import Taption

struct AITranslationPresentationTests {
    @Test func localModelInstallActionsFollowLifecycleAndAdmission() {
        let model = AISettingsModelOption(
            id: "qwen3-1.7b",
            title: "Qwen3 1.7B",
            detail: "Pinned candidate",
            sizeBytes: 1_000
        )
        let pending = AISettingsLocalModelPresentation(
            installState: .notInstalled,
            models: [model],
            selectedModelID: model.id,
            canManage: true
        )
        #expect(pending.selectedModel == model)
        #expect(pending.canInstall)
        #expect(!pending.canCancel)
        #expect(!pending.canDelete)

        let downloading = AISettingsLocalModelPresentation(
            installState: .downloading(progress: 0.5),
            models: [model],
            selectedModelID: model.id,
            canManage: true
        )
        #expect(!downloading.canInstall)
        #expect(downloading.canCancel)
        #expect(!downloading.canDelete)

        let installed = AISettingsLocalModelPresentation(
            installState: .installed,
            models: [model],
            selectedModelID: model.id,
            canManage: true
        )
        #expect(installed.canDelete)
    }

    @Test func manualExchangeNeverEnablesApplyBeforeValidation() {
        let initial = SubtitleTranslationExternalAIExchangePresentation.initial
        #expect(initial.phase == .idle)
        #expect(initial.canPrepareRequest)
        #expect(!initial.canCopyRequest)
        #expect(initial.canImportResult)
        #expect(!initial.canApplyProposal)

        let proposal = SubtitleTranslationExternalAIExchangePresentation(
            phase: .proposalReady,
            requestID: "request-1",
            translatedCueCount: 2,
            totalCueCount: 2,
            canPrepareRequest: false,
            canCopyRequest: false,
            canImportResult: false,
            canApplyProposal: true
        )
        #expect(proposal.canApplyProposal)
        #expect(proposal.translatedCueCount == proposal.totalCueCount)
    }

    @Test func presentationSourceExposesManualExchangeAndModelActions() throws {
        let translationSource = try String(contentsOf: repositoryURL(
            "ios/Taption/UI/Release/Features/SubtitleTranslation/SubtitleTranslationTabView.swift"
        ), encoding: .utf8)
        #expect(translationSource.contains("chatgpt_manual"))
        #expect(translationSource.contains("chatgpt.prepare"))
        #expect(translationSource.contains("chatgpt.import"))
        #expect(translationSource.contains("local_llm_model"))
        #expect(translationSource.contains("field.auto_caption_menu.translation.language_search"))
        #expect(translationSource.contains(".foregroundStyle(editorInterfaceSettings.palette.primaryText)"))
        #expect(translationSource.contains(".tint(editorInterfaceSettings.palette.accentPrimary)"))

        let settingsSource = try String(contentsOf: repositoryURL(
            "ios/Taption/UI/Release/Features/AISettings/AISettingsProviderModelActionsView.swift"
        ), encoding: .utf8)
        #expect(settingsSource.contains("local_llm.install"))
        #expect(settingsSource.contains("local_llm.cancel"))
        #expect(settingsSource.contains("local_llm.delete"))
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
