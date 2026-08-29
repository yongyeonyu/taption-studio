import Foundation

nonisolated enum AIProviderID: String, CaseIterable, Hashable, Sendable {
    case appleFoundationModels = "apple-foundation-models"
    case downloadedLocalLLM = "downloaded-local-llm"
    case chatGPTOpenAI = "chatgpt-openai"
    case gemini
    case futureApproved = "future-approved"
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

    init(
        id: AIProviderID,
        capabilities: Set<AIProviderCapability>,
        availability: AIProviderAvailability,
        capabilityAvailability: [AIProviderCapability: AIProviderAvailability] = [:]
    ) {
        self.id = id
        self.capabilities = capabilities
        self.availability = availability
        self.capabilityAvailability = capabilityAvailability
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
        AIProviderDescriptor(
            id: .chatGPTOpenAI,
            capabilities: Set(AIProviderCapability.allCases),
            availability: .notAdmitted
        ),
        AIProviderDescriptor(
            id: .gemini,
            capabilities: Set(AIProviderCapability.allCases),
            availability: .notAdmitted
        ),
        AIProviderDescriptor(
            id: .futureApproved,
            capabilities: Set(AIProviderCapability.allCases),
            availability: .notAdmitted
        )
    ]
}
