import Foundation

/// The AI tab's sub-tabs, in display order (AITAB1213, owner 2026-12-13).
/// `agentConnection` keeps the raw value `providers`: it is the former
/// "AI Services" tab and its accessibility identifier stays stable.
enum AISettingsTab: String, CaseIterable, Identifiable {
    case apiKeys = "api_keys"
    case agentConnection = "providers"
    case apiConnection = "api_connection"
    case subtitleLearning
    case correctionNotes

    var id: String { rawValue }

    /// English source of the sub-tab's title.
    nonisolated var titleSource: String {
        switch self {
        case .apiKeys: return AppUIStrings.settingsAIAPIKeysTabTitle
        case .agentConnection: return AppUIStrings.settingsAIAgentConnectionTabTitle
        case .apiConnection: return AppUIStrings.settingsAIAPIConnectionTabTitle
        case .subtitleLearning: return "Subtitle Learning"
        case .correctionNotes: return AppUIStrings.settingsAICorrectionNotesTabTitle
        }
    }

    /// Which sub-tabs can be opened. Correction Notes is the only one open
    /// without the connection preview; the three connection sub-tabs follow
    /// the rule the former Providers tab had; Subtitle Learning stays closed.
    nonisolated func isEnabled(connectionPreviewEnabled: Bool) -> Bool {
        switch self {
        case .correctionNotes: return true
        case .apiKeys, .agentConnection, .apiConnection: return connectionPreviewEnabled
        case .subtitleLearning: return false
        }
    }
}

/// The keys the API Keys sub-tab lists, in order. All of them are the user's
/// own keys in the Keychain: the Claude key syncs through iCloud Keychain
/// (`ExternalAICredentialStore`), the speech keys stay on this device.
nonisolated enum AISettingsAPIKeyEntry: String, CaseIterable, Equatable, Sendable {
    case claude
    case cartesiaInk = "cartesia_ink"
    case elevenLabsScribe = "elevenlabs_scribe"

    /// The cloud speech provider behind the key, or `nil` for Claude.
    var cloudSTTProvider: CloudSTTProvider? {
        switch self {
        case .claude: return nil
        case .cartesiaInk: return .cartesiaInk
        case .elevenLabsScribe: return .elevenLabsScribe
        }
    }
}

/// What a saved key shows instead of itself: a mask and its last four
/// characters. A key too short to hide behind four characters shows the mask
/// only.
nonisolated enum AISettingsKeyMask {
    static let mask = "••••"
    static let visibleSuffixLength = 4
    static let minimumLengthToShowSuffix = 12

    static func hint(for key: String?) -> String? {
        guard let key, !key.isEmpty else { return nil }
        guard key.count >= minimumLengthToShowSuffix else { return mask }
        return mask + key.suffix(visibleSuffixLength)
    }
}

/// Where the cloud recognition key cards are shown (AITAB1213).
///
/// Owner 2026-12-14 ("API 키 탭에만"): the cards are in exactly one place.
/// While the AI tab can be opened they are in its API Keys sub-tab only.
/// While it is closed ("Coming soon", today's Release) they stay in
/// Settings > System, so there is always a place to enter a key.
nonisolated enum SettingsCloudKeySectionPlacement {
    enum Surface: String, Equatable, Sendable {
        case system
        case aiAPIKeys = "ai_api_keys"
    }

    static func surface(connectionPreviewEnabled: Bool) -> Surface {
        connectionPreviewEnabled ? .aiAPIKeys : .system
    }

    static func shows(_ surface: Surface, connectionPreviewEnabled: Bool) -> Bool {
        self.surface(connectionPreviewEnabled: connectionPreviewEnabled) == surface
    }
}

/// One read-only row of the AI API Connection sub-tab.
nonisolated struct AISettingsSpeechAPIRow: Identifiable, Equatable, Sendable {
    let engine: SpeechRecognitionCloudEngine
    let isConnected: Bool

    var id: String { engine.rawValue }

    var statusSource: String {
        isConnected
            ? AppUIStrings.sttModelCloudConnectedStatus
            : AppUIStrings.settingsAISpeechAPINotConnectedStatus
    }

    /// The speech APIs in the order of the Auto Caption list's Cloud group,
    /// with the same readiness that list uses.
    static func rows(status: SpeechRecognitionOptionalEngineStatus) -> [AISettingsSpeechAPIRow] {
        SpeechRecognitionModelList.cloudModelIDs.compactMap { modelID in
            modelID.cloudEngine.map {
                AISettingsSpeechAPIRow(engine: $0, isConnected: status.isReady(modelID))
            }
        }
    }
}

nonisolated struct AISettingsProviderRow: Identifiable, Equatable, Sendable {
    let id: AIProviderID
    let availability: AIProviderAvailability
    let capabilityAvailability: [AIProviderCapability: AIProviderAvailability]

    init(provider: AIProviderDescriptor) {
        id = provider.id
        availability = provider.availability
        capabilityAvailability = Dictionary(
            uniqueKeysWithValues: AIProviderCapability.allCases.map { capability in
                (capability, provider.availability(for: capability))
            }
        )
    }

    func availability(for capability: AIProviderCapability) -> AIProviderAvailability {
        capabilityAvailability[capability] ?? .unavailable
    }
}

nonisolated struct AISettingsState: Equatable, Sendable {
    let registry: AIProviderCapabilityRegistry
    let rows: [AISettingsProviderRow]

    init(registry: AIProviderCapabilityRegistry = .current) {
        self.registry = registry
        rows = registry.providers.map(AISettingsProviderRow.init(provider:))
    }

    var providerRows: [AISettingsProviderRow] {
        rows
    }
}
