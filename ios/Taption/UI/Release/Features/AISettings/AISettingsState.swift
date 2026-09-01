import Foundation

enum AISettingsTab: String, CaseIterable, Identifiable {
    case providers
    case subtitleLearning
    case correctionNotes

    var id: String { rawValue }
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
