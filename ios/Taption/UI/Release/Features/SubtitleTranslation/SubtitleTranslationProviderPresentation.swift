import Foundation

nonisolated enum SubtitleTranslationPresentationProvider: String, CaseIterable, Identifiable, Sendable {
    case apple
    case downloadedLocalLLM
    case chatGPTManual

    var id: String { rawValue }
}

nonisolated enum SubtitleTranslationExternalAIPhase: Equatable, Sendable {
    case idle
    case requestPrepared
    case requestCopied
    case resultImported
    case proposalReady
    case failed
}

nonisolated struct SubtitleTranslationExternalAIExchangePresentation: Equatable, Sendable {
    let phase: SubtitleTranslationExternalAIPhase
    let requestID: String?
    let translatedCueCount: Int?
    let totalCueCount: Int?
    let errorMessage: String?
    let isAvailable: Bool
    let canPrepareRequest: Bool
    let canCopyRequest: Bool
    let canImportResult: Bool
    let canApplyProposal: Bool

    init(
        phase: SubtitleTranslationExternalAIPhase = .idle,
        requestID: String? = nil,
        translatedCueCount: Int? = nil,
        totalCueCount: Int? = nil,
        errorMessage: String? = nil,
        isAvailable: Bool = true,
        canPrepareRequest: Bool = true,
        canCopyRequest: Bool = false,
        canImportResult: Bool = true,
        canApplyProposal: Bool = false
    ) {
        self.phase = phase
        self.requestID = requestID
        self.translatedCueCount = translatedCueCount
        self.totalCueCount = totalCueCount
        self.errorMessage = errorMessage
        self.isAvailable = isAvailable
        self.canPrepareRequest = canPrepareRequest
        self.canCopyRequest = canCopyRequest
        self.canImportResult = canImportResult
        self.canApplyProposal = canApplyProposal
    }

    static let initial = Self()
}

nonisolated struct SubtitleTranslationProviderPresentation: Equatable, Sendable {
    let selectedProvider: SubtitleTranslationPresentationProvider
    let localModel: AISettingsLocalModelPresentation
    let externalExchange: SubtitleTranslationExternalAIExchangePresentation

    init(
        selectedProvider: SubtitleTranslationPresentationProvider = .apple,
        localModel: AISettingsLocalModelPresentation = .unavailable,
        externalExchange: SubtitleTranslationExternalAIExchangePresentation = .initial
    ) {
        self.selectedProvider = selectedProvider
        self.localModel = localModel
        self.externalExchange = externalExchange
    }

    static let initial = Self()
}
