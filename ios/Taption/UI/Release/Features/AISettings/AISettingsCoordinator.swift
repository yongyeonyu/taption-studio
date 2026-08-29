import Combine
import Foundation

/// Owns only the ephemeral AI Settings presentation state. Provider execution,
/// credentials, model lifecycle, transport and project persistence stay outside
/// this coordinator until separately admitted.
@MainActor
final class AISettingsCoordinator: ObservableObject {
    let state: AISettingsState

    init(registry: AIProviderCapabilityRegistry = .current) {
        state = AISettingsState(registry: registry)
    }
}
