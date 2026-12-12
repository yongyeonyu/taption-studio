import Foundation

// ELB1209A01 (owner 2026-12-09, again 2026-12-12): ElevenLabs Scribe joins
// Cartesia Ink as a second opt-in cloud recognition provider. The frame stays
// the one FNR1207A01 set: on-device recognition is the default, the user's own
// key, project consent, a confirmed send, extracted audio only, and on-device
// recognition when anything is missing or fails. Only the provider varies.
//
// At most one provider is chosen at a time; choosing one turns the other off
// (`CloudSTTProviderSelection`).

nonisolated enum CloudSTTProvider: String, CaseIterable, Equatable, Sendable {
    case cartesiaInk = "cartesia"
    case elevenLabsScribe = "elevenlabs"

    /// Service name of the provider; never localized.
    var serviceName: String {
        switch self {
        case .cartesiaInk: return "Cartesia Ink"
        case .elevenLabsScribe: return "ElevenLabs Scribe"
        }
    }

    var backend: AppleSpeechAutoCaptionBackend {
        switch self {
        case .cartesiaInk: return .cartesiaInk
        case .elevenLabsScribe: return .elevenLabsScribe
        }
    }

    /// Keychain service of the user's key. Cartesia keeps the name it shipped
    /// with in 389 so a saved key still reads.
    var keychainService: String {
        "com.taption.studio.cloud-stt.\(rawValue)-key"
    }

    var selectedDefaultsKey: String {
        "finalier.cloudSTT.\(rawValue).selected.v1"
    }

    var consentDefaultsKey: String {
        "finalier.cloudSTT.\(rawValue).projectConsent.v1"
    }

    /// Prefix of the temporary WAV written for the send.
    var temporaryAudioExtension: String {
        "\(rawValue).wav"
    }

    var copy: CloudSTTProviderCopy {
        switch self {
        case .cartesiaInk:
            return CloudSTTProviderCopy(
                fallbackMissingKey: AppUIStrings.cartesiaFallbackMissingKey,
                fallbackUnauthorized: AppUIStrings.cartesiaFallbackUnauthorized,
                fallbackRateLimited: AppUIStrings.cartesiaFallbackRateLimited,
                fallbackTimedOut: AppUIStrings.cartesiaFallbackTimedOut,
                fallbackServer: AppUIStrings.cartesiaFallbackServer,
                sendingDetail: AppUIStrings.cartesiaSendingDetail,
                sendPromptTitle: AppUIStrings.cartesiaSendPromptTitle,
                sendPromptMessage: AppUIStrings.cartesiaSendPromptMessage,
                settingsKeyFieldTitle: AppUIStrings.cartesiaSettingsKeyFieldTitle,
                settingsKeyStorageDetail: AppUIStrings.cartesiaSettingsKeyStorageDetail,
                settingsUseTitle: AppUIStrings.cartesiaSettingsUseTitle,
                settingsUseDetail: AppUIStrings.cartesiaSettingsUseDetail,
                transferConfirmTitle: AppUIStrings.cartesiaTransferConfirmTitle,
                transferConfirmMessage: AppUIStrings.cartesiaTransferConfirmMessage
            )
        case .elevenLabsScribe:
            return CloudSTTProviderCopy(
                fallbackMissingKey: AppUIStrings.elevenLabsFallbackMissingKey,
                fallbackUnauthorized: AppUIStrings.elevenLabsFallbackUnauthorized,
                fallbackRateLimited: AppUIStrings.elevenLabsFallbackRateLimited,
                fallbackTimedOut: AppUIStrings.elevenLabsFallbackTimedOut,
                fallbackServer: AppUIStrings.elevenLabsFallbackServer,
                sendingDetail: AppUIStrings.elevenLabsSendingDetail,
                sendPromptTitle: AppUIStrings.elevenLabsSendPromptTitle,
                sendPromptMessage: AppUIStrings.elevenLabsSendPromptMessage,
                settingsKeyFieldTitle: AppUIStrings.elevenLabsSettingsKeyFieldTitle,
                settingsKeyStorageDetail: AppUIStrings.elevenLabsSettingsKeyStorageDetail,
                settingsUseTitle: AppUIStrings.elevenLabsSettingsUseTitle,
                settingsUseDetail: AppUIStrings.elevenLabsSettingsUseDetail,
                transferConfirmTitle: AppUIStrings.elevenLabsTransferConfirmTitle,
                transferConfirmMessage: AppUIStrings.elevenLabsTransferConfirmMessage
            )
        }
    }
}

/// English sources of one provider's copy; the UI localizes them.
nonisolated struct CloudSTTProviderCopy: Equatable, Sendable {
    let fallbackMissingKey: String
    let fallbackUnauthorized: String
    let fallbackRateLimited: String
    let fallbackTimedOut: String
    let fallbackServer: String
    let sendingDetail: String
    let sendPromptTitle: String
    let sendPromptMessage: String
    let settingsKeyFieldTitle: String
    let settingsKeyStorageDetail: String
    let settingsUseTitle: String
    let settingsUseDetail: String
    let transferConfirmTitle: String
    let transferConfirmMessage: String
}

/// Which provider, if any, the user chose. Turning one on turns the others
/// off, so a run never has to pick between two confirmed providers.
nonisolated enum CloudSTTProviderSelection {
    static func select(
        _ provider: CloudSTTProvider,
        stores: [CloudSTTProvider: CartesiaInkSelectionStore]
    ) {
        for (other, store) in stores where other != provider {
            store.isCloudEngineSelected = false
        }
        stores[provider]?.isCloudEngineSelected = true
    }

    /// The chosen provider. If preferences from an older build somehow hold
    /// two choices, the first in `allCases` order wins and nothing else runs.
    static func selectedProvider(
        stores: [CloudSTTProvider: CartesiaInkSelectionStore]
    ) -> CloudSTTProvider? {
        CloudSTTProvider.allCases.first { stores[$0]?.isCloudEngineSelected == true }
    }
}
