import Combine
import Foundation

nonisolated struct ExternalAIConnectionProviderRow: Identifiable, Equatable, Sendable {
    let id: AIProviderID
    let isEnabled: Bool
}

nonisolated enum ExternalAIConnectionCheckState: Equatable, Sendable {
    case idle
    case checking
    case connected(modelID: String)
    case failed(ExternalAITransportFailure)
}

nonisolated enum ExternalAIKeyMessage: Equatable, Sendable {
    case invalidKey
    case saveFailed
    case deleteFailed
    /// The Keychain could not be read (for example a locked device), so
    /// whether a key is stored is unknown.
    case readFailed
}

/// Presentation owner for the AI settings connection section (`FEAT-028`
/// Phase 1): key entry/replace/delete, the user-started connection check and
/// this project's opt-in. Credentials, consent and transport are injected
/// owners; this coordinator keeps the key only as the in-progress draft and
/// never logs it. It is not `ContentViewModel` state.
@MainActor
final class ExternalAIConnectionCoordinator: ObservableObject {
    /// The provider the key and check apply to. Phase 1 admits only Claude.
    let provider: AIProviderID
    let providerRows: [ExternalAIConnectionProviderRow]

    @Published var keyDraft = ""
    @Published private(set) var hasStoredKey: Bool
    /// AITAB1213: mask and last four characters of the saved key; never the key.
    @Published private(set) var storedKeyHint: String?
    @Published private(set) var checkState: ExternalAIConnectionCheckState = .idle
    @Published private(set) var keyMessage: ExternalAIKeyMessage?
    @Published private(set) var projectID: UUID?
    @Published private(set) var isProjectConsentGranted: Bool

    private let credentials: any ExternalAICredentialStoring
    private let consent: any ExternalAIConsentStoring
    private let transport: any ExternalAITransport
    private var checkTask: Task<Void, Never>?
    /// Kept after a reset so `waitForCheck()` can await a superseded check.
    private var lastCheckTask: Task<Void, Never>?
    private var checkGeneration = 0

    init(
        registry: AIProviderCapabilityRegistry = .current,
        credentials: any ExternalAICredentialStoring = ExternalAIKeychainCredentialStore(),
        consent: any ExternalAIConsentStoring = ExternalAIUserDefaultsConsentStore(),
        transport: (any ExternalAITransport)? = nil,
        projectID: UUID?
    ) {
        let resolvedTransport = transport ?? ExternalAIClaudeTransport(credentials: credentials)
        self.provider = resolvedTransport.provider
        self.providerRows = registry.connectableProviders.map {
            ExternalAIConnectionProviderRow(id: $0.id, isEnabled: $0.connection == .userKeyEnabled)
        }
        self.credentials = credentials
        self.consent = consent
        self.transport = resolvedTransport
        self.projectID = projectID
        do {
            let storedKey = try credentials.readKey(for: resolvedTransport.provider)
            self.hasStoredKey = storedKey != nil
            self.storedKeyHint = AISettingsKeyMask.hint(for: storedKey)
        } catch {
            // A read error is not "no key": say so instead of inviting a re-entry.
            self.hasStoredKey = false
            self.keyMessage = .readFailed
        }
        self.isProjectConsentGranted = projectID.map { consent.isConsentGranted(projectID: $0) } ?? false
    }

    var canSaveKey: Bool {
        ExternalAICredentialKey.normalized(keyDraft) != nil
    }

    var canCheckConnection: Bool {
        hasStoredKey && checkState != .checking
    }

    /// Saves or replaces the key. The draft is cleared on success so the key
    /// does not stay in view state.
    func saveKey() {
        guard let key = ExternalAICredentialKey.normalized(keyDraft) else {
            keyMessage = .invalidKey
            return
        }
        do {
            try credentials.saveKey(key, for: provider)
        } catch {
            keyMessage = .saveFailed
            return
        }
        keyDraft = ""
        keyMessage = nil
        hasStoredKey = true
        storedKeyHint = AISettingsKeyMask.hint(for: key)
        resetCheck()
    }

    /// Deletes the key and leaves no check result or draft behind.
    func deleteKey() {
        do {
            try credentials.deleteKey(for: provider)
        } catch {
            keyMessage = .deleteFailed
            return
        }
        keyDraft = ""
        keyMessage = nil
        hasStoredKey = false
        storedKeyHint = nil
        resetCheck()
    }

    /// Starts the user's connection check. One request at a time.
    func checkConnection() {
        guard canCheckConnection else { return }
        checkGeneration += 1
        let generation = checkGeneration
        checkState = .checking
        let transport = transport
        checkTask = Task { [weak self] in
            let outcome = await transport.checkConnection()
            self?.finishCheck(outcome, generation: generation)
        }
        lastCheckTask = checkTask
    }

    /// Awaits the most recently started check, even one a reset superseded.
    func waitForCheck() async {
        await lastCheckTask?.value
    }

    func cancelCheck() {
        guard checkState == .checking else { return }
        resetCheck()
    }

    func setProjectConsent(_ granted: Bool) {
        guard let projectID else { return }
        consent.setConsent(granted, projectID: projectID)
        isProjectConsentGranted = consent.isConsentGranted(projectID: projectID)
    }

    func updateProject(_ projectID: UUID?) {
        guard projectID != self.projectID else { return }
        self.projectID = projectID
        isProjectConsentGranted = projectID.map { consent.isConsentGranted(projectID: $0) } ?? false
    }

    private func finishCheck(_ outcome: ExternalAIConnectionCheckOutcome, generation: Int) {
        guard generation == checkGeneration else { return }
        checkTask = nil
        switch outcome {
        case .connected(let modelID):
            checkState = .connected(modelID: modelID)
        case .failed(.missingCredential):
            hasStoredKey = false
            storedKeyHint = nil
            checkState = .failed(.missingCredential)
        case .failed(let failure):
            checkState = .failed(failure)
        }
    }

    private func resetCheck() {
        checkGeneration += 1
        checkTask?.cancel()
        checkTask = nil
        checkState = .idle
    }
}
