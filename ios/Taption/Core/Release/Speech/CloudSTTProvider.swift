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
                transcribingDetail: AppUIStrings.cartesiaTranscribingDetail,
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
                transcribingDetail: AppUIStrings.elevenLabsTranscribingDetail,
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
    let transcribingDetail: String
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

// MARK: - Connection (STTUNI1213)

/// Whether the provider accepted the user's key. Owner 2026-12-13: a cloud
/// engine can be picked in the Auto Caption list only when its key is saved
/// AND the connection was checked. This is that second fact.
///
/// It is a flag in app preferences on this device, next to the engine choice;
/// the key itself stays in the Keychain. Settings sets it after a connection
/// check the provider answered, and clears it when the key is replaced or
/// deleted. A run the provider refuses as unauthorized clears it too, and a
/// run it accepts sets it.
nonisolated final class CloudSTTConnectionStore: @unchecked Sendable {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func verifiedDefaultsKey(for provider: CloudSTTProvider) -> String {
        "finalier.cloudSTT.\(provider.rawValue).connectionVerified.v1"
    }

    func isVerified(_ provider: CloudSTTProvider) -> Bool {
        defaults.bool(forKey: Self.verifiedDefaultsKey(for: provider))
    }

    func setVerified(_ verified: Bool, provider: CloudSTTProvider) {
        let key = Self.verifiedDefaultsKey(for: provider)
        if verified {
            defaults.set(true, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

/// What a connection check found.
nonisolated enum CloudSTTConnectionCheckOutcome: Equatable, Sendable {
    /// The provider answered and accepted the key.
    case connected
    /// The provider answered and refused the key.
    case keyRejected
    /// No answer that says either way (offline, timeout, server error).
    case unreachable

    /// Stable, non-localized token for `logAutomation`.
    var logToken: String {
        switch self {
        case .connected: return "connected"
        case .keyRejected: return "key_rejected"
        case .unreachable: return "unreachable"
        }
    }
}

/// One small authenticated GET to the provider the key belongs to. It carries
/// the key and nothing else: no audio, no subtitle text, no project data.
///
/// The endpoints are each provider's documented list call, named by the
/// provider's own transport owner. Measured on 2026-12-13 with a made-up key:
/// both answer 401. The 200 for a real key is the documented response and
/// still has to be seen once with a real key.
nonisolated enum CloudSTTConnectionCheck {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    static let requestTimeout: TimeInterval = 20

    static func request(provider: CloudSTTProvider, apiKey: String) -> URLRequest {
        let request: URLRequest
        switch provider {
        case .cartesiaInk:
            var cartesia = URLRequest(url: CartesiaInkAPI.connectionCheckEndpoint)
            cartesia.setValue(apiKey, forHTTPHeaderField: CartesiaInkAPI.keyHeader)
            cartesia.setValue(CartesiaInkAPI.version, forHTTPHeaderField: CartesiaInkAPI.versionHeader)
            request = cartesia
        case .elevenLabsScribe:
            var elevenLabs = URLRequest(url: ElevenLabsScribeAPI.connectionCheckEndpoint)
            elevenLabs.setValue(apiKey, forHTTPHeaderField: ElevenLabsScribeAPI.keyHeader)
            request = elevenLabs
        }
        var configured = request
        configured.httpMethod = "GET"
        configured.timeoutInterval = requestTimeout
        configured.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        return configured
    }

    /// A key the provider knows but that may not list this resource is still
    /// a key it accepted; whether it may transcribe is decided by the run.
    static func outcome(status: Int, body: Data) -> CloudSTTConnectionCheckOutcome {
        switch status {
        case 200 ..< 300:
            return .connected
        case 401, 403:
            let text = String(data: body.prefix(2_048), encoding: .utf8) ?? ""
            return text.contains("missing_permissions") ? .connected : .keyRejected
        default:
            return .unreachable
        }
    }

    static let urlSessionTransport: Transport = { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    static func run(
        provider: CloudSTTProvider,
        apiKey: String,
        transport: Transport = urlSessionTransport
    ) async -> CloudSTTConnectionCheckOutcome {
        do {
            let (data, response) = try await transport(request(provider: provider, apiKey: apiKey))
            return outcome(status: response.statusCode, body: data)
        } catch {
            return .unreachable
        }
    }
}
