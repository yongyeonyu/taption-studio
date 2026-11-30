import Foundation

nonisolated enum AIProviderID: String, CaseIterable, Hashable, Sendable {
    case appleFoundationModels = "apple-foundation-models"
    case downloadedLocalLLM = "downloaded-local-llm"
    case claude
    case chatGPTOpenAI = "chatgpt-openai"
    case gemini
    case muse
    case pickle
    case futureApproved = "future-approved"
}

/// Whether a provider can be connected with a key the user enters
/// (`FEAT-028` Phase 1). It says nothing about features: a provider gains a
/// capability only in the phase that ships it.
nonisolated enum AIProviderConnectionAdmission: String, Equatable, Sendable {
    /// On-device provider; there is nothing to connect.
    case notApplicable
    /// Listed so the user sees it is planned; it cannot be connected yet.
    case listedDisabled
    /// The user may enter their own key and run the connection check.
    case userKeyEnabled
}

nonisolated enum AIProviderCapability: String, CaseIterable, Hashable, Sendable {
    case translation
    case proofreading
    case training
}

nonisolated enum AIProviderAvailability: String, Equatable, Sendable {
    case available
    case unavailable
    case notAdmitted
    case modelRequired
    case downloadInProgress
    case connected
    case consentRequired
    case error
}

nonisolated struct AIProviderDescriptor: Identifiable, Equatable, Sendable {
    let id: AIProviderID
    let capabilities: Set<AIProviderCapability>
    let availability: AIProviderAvailability
    let capabilityAvailability: [AIProviderCapability: AIProviderAvailability]
    let connection: AIProviderConnectionAdmission

    init(
        id: AIProviderID,
        capabilities: Set<AIProviderCapability>,
        availability: AIProviderAvailability,
        capabilityAvailability: [AIProviderCapability: AIProviderAvailability] = [:],
        connection: AIProviderConnectionAdmission = .notApplicable
    ) {
        self.id = id
        self.capabilities = capabilities
        self.availability = availability
        self.capabilityAvailability = capabilityAvailability
        self.connection = connection
    }

    func availability(for capability: AIProviderCapability) -> AIProviderAvailability {
        guard capabilities.contains(capability) else { return .unavailable }
        return capabilityAvailability[capability] ?? availability
    }
}

/// UI-free provider and capability truth. This registry declares what a
/// provider could expose, without executing a provider or owning credentials,
/// model files, transport, or project state.
nonisolated struct AIProviderCapabilityRegistry: Equatable, Sendable {
    let providers: [AIProviderDescriptor]

    init(providers: [AIProviderDescriptor]) {
        var seen: Set<AIProviderID> = []
        self.providers = providers.filter { seen.insert($0.id).inserted }
    }

    init() {
        self.init(providers: Self.defaultProviders)
    }

    static let current = AIProviderCapabilityRegistry()

    func provider(_ id: AIProviderID) -> AIProviderDescriptor? {
        providers.first { $0.id == id }
    }

    func availability(
        for provider: AIProviderID,
        capability: AIProviderCapability
    ) -> AIProviderAvailability {
        self.provider(provider)?.availability(for: capability) ?? .unavailable
    }

    func availability(
        for capability: AIProviderCapability,
        provider: AIProviderID
    ) -> AIProviderAvailability {
        availability(for: provider, capability: capability)
    }

    /// Providers shown in the external AI connection section, in order.
    var connectableProviders: [AIProviderDescriptor] {
        providers.filter { $0.connection != .notApplicable }
    }

    private static let defaultProviders: [AIProviderDescriptor] = [
        AIProviderDescriptor(
            id: .appleFoundationModels,
            capabilities: [.proofreading],
            availability: .unavailable
        ),
        AIProviderDescriptor(
            id: .downloadedLocalLLM,
            capabilities: Set(AIProviderCapability.allCases),
            availability: .notAdmitted
        ),
        // FEAT-028 Phase 1: Claude connects with the user's own key. No
        // feature capability is registered until the phase that ships it.
        AIProviderDescriptor(
            id: .claude,
            capabilities: [],
            availability: .notAdmitted,
            connection: .userKeyEnabled
        ),
        AIProviderDescriptor(
            id: .chatGPTOpenAI,
            capabilities: Set(AIProviderCapability.allCases),
            availability: .notAdmitted,
            connection: .listedDisabled
        ),
        AIProviderDescriptor(
            id: .gemini,
            capabilities: Set(AIProviderCapability.allCases),
            availability: .notAdmitted,
            connection: .listedDisabled
        ),
        AIProviderDescriptor(
            id: .muse,
            capabilities: [],
            availability: .notAdmitted,
            connection: .listedDisabled
        ),
        AIProviderDescriptor(
            id: .pickle,
            capabilities: [],
            availability: .notAdmitted,
            connection: .listedDisabled
        ),
        AIProviderDescriptor(
            id: .futureApproved,
            capabilities: Set(AIProviderCapability.allCases),
            availability: .notAdmitted
        )
    ]
}

extension AIProviderID {
    /// The one place that joins the provider identity to the persisted
    /// translation provenance vocabulary. `nil` means the provider has no
    /// translation provenance yet; values on disk are added, never renamed.
    var subtitleTranslationProvider: SubtitleTranslationProviderID? {
        switch self {
        case .downloadedLocalLLM:
            return .localLLM
        case .chatGPTOpenAI:
            return .openAI
        // `.apple` provenance is Apple Translation, not Foundation Models.
        case .appleFoundationModels, .claude, .gemini, .muse, .pickle, .futureApproved:
            return nil
        }
    }
}
