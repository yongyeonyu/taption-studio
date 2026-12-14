import Foundation
import Security
import Testing
@testable import Taption

// FEAT-028 Phase 1. No test touches the network or a real key: the HTTP call
// goes through `FakeExternalAIHTTPClient`, and the key is a placeholder.
private let placeholderKey = "test-placeholder-key-not-real"

private final class InMemoryCredentialStore: ExternalAICredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var keys: [AIProviderID: String] = [:]
    var failSave = false
    var failRead = false

    func readKey(for provider: AIProviderID) throws -> String? {
        lock.lock(); defer { lock.unlock() }
        if failRead { throw ExternalAICredentialError.keychain(errSecInteractionNotAllowed) }
        return keys[provider]
    }

    func saveKey(_ key: String, for provider: AIProviderID) throws {
        lock.lock(); defer { lock.unlock() }
        if failSave { throw ExternalAICredentialError.keychain(errSecNotAvailable) }
        keys[provider] = key
    }

    func deleteKey(for provider: AIProviderID) throws {
        lock.lock(); defer { lock.unlock() }
        keys[provider] = nil
    }
}

private final class FakeExternalAIHTTPClient: ExternalAIHTTPClient, @unchecked Sendable {
    enum Reply {
        case status(Int, String)
        case error(Error)
    }

    private let lock = NSLock()
    private let reply: Reply
    private(set) var requests: [URLRequest] = []

    init(_ reply: Reply) {
        self.reply = reply
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lock.lock()
        requests.append(request)
        lock.unlock()
        switch reply {
        case .status(let code, let body):
            let response = HTTPURLResponse(
                url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil
            )!
            return (Data(body.utf8), response)
        case .error(let error):
            throw error
        }
    }
}

/// A transport whose check waits until the test releases it.
private actor GatedTransportGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    func wait() async {
        if released { return }
        await withCheckedContinuation { continuation = $0 }
    }
    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

private struct GatedTransport: ExternalAITransport {
    let provider: AIProviderID = .claude
    let gate: GatedTransportGate
    let outcome: ExternalAIConnectionCheckOutcome
    func checkConnection() async -> ExternalAIConnectionCheckOutcome {
        await gate.wait()
        return outcome
    }
}

private func errorBody(_ type: String) -> String {
    #"{"type":"error","error":{"type":"\#(type)","message":"provider text must not surface"}}"#
}

private func modelBody(_ id: String = ExternalAIClaudeTransport.defaultModelID) -> String {
    #"{"type":"model","id":"\#(id)","display_name":"Claude"}"#
}

private func isolatedDefaults() -> UserDefaults {
    let name = "ExternalAIConnectionTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

struct ExternalAIProviderRegistryTests {
    @Test func claudeIsTheOnlyConnectableProviderAndTheOthersAreListedDisabled() {
        let registry = AIProviderCapabilityRegistry()
        let rows = registry.connectableProviders.map { ($0.id, $0.connection) }

        #expect(rows.map(\.0) == [.claude, .chatGPTOpenAI, .gemini, .muse, .pickle])
        #expect(rows.filter { $0.1 == .userKeyEnabled }.map(\.0) == [.claude])
        #expect(rows.filter { $0.1 == .listedDisabled }.map(\.0) == [.chatGPTOpenAI, .gemini, .muse, .pickle])
    }

    @Test func claudeRegistersNoFeatureCapabilityInPhaseOne() throws {
        let claude = try #require(AIProviderCapabilityRegistry().provider(.claude))
        #expect(claude.capabilities.isEmpty)
        for capability in AIProviderCapability.allCases {
            #expect(claude.availability(for: capability) == .unavailable)
        }
    }

    @Test func everyProviderHasAnExplicitTranslationProvenanceMapping() {
        let mapped = Dictionary(uniqueKeysWithValues: AIProviderID.allCases.map {
            ($0, $0.subtitleTranslationProvider)
        })
        #expect(mapped[.downloadedLocalLLM] == .localLLM)
        #expect(mapped[.chatGPTOpenAI] == .openAI)
        #expect(mapped[.appleFoundationModels] == .some(nil))
        #expect(mapped[.claude] == .some(nil))
        #expect(mapped.count == AIProviderID.allCases.count)
    }
}

struct ExternalAIClaudeTransportTests {
    private func transport(
        _ reply: FakeExternalAIHTTPClient.Reply,
        key: String? = placeholderKey
    ) throws -> (ExternalAIClaudeTransport, FakeExternalAIHTTPClient) {
        let store = InMemoryCredentialStore()
        if let key { try store.saveKey(key, for: .claude) }
        let http = FakeExternalAIHTTPClient(reply)
        return (ExternalAIClaudeTransport(credentials: store, http: http), http)
    }

    @Test func connectionCheckSendsOneModelLookupWithTheUserKeyAndNoBody() async throws {
        let (transport, http) = try transport(.status(200, modelBody()))

        let outcome = await transport.checkConnection()

        #expect(outcome == .connected(modelID: "claude-opus-5-5"))
        #expect(http.requests.count == 1)
        let request = try #require(http.requests.first)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/models/claude-opus-5-5")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == placeholderKey)
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(request.httpBody == nil)
        #expect(request.httpShouldHandleCookies == false)
    }

    @Test func missingKeyFailsWithoutAnyRequest() async throws {
        let (transport, http) = try transport(.status(200, modelBody()), key: nil)

        #expect(await transport.checkConnection() == .failed(.missingCredential))
        #expect(http.requests.isEmpty)
    }

    @Test func unreadableKeyFailsWithoutAnyRequest() async {
        let store = InMemoryCredentialStore()
        store.failRead = true
        let http = FakeExternalAIHTTPClient(.status(200, modelBody()))
        let transport = ExternalAIClaudeTransport(credentials: store, http: http)

        #expect(await transport.checkConnection() == .failed(.credentialUnreadable))
        #expect(http.requests.isEmpty)
    }

    @Test(arguments: [
        (401, "authentication_error", ExternalAITransportFailure.invalidCredential),
        (402, "billing_error", .billing),
        (403, "permission_error", .permissionDenied),
        (404, "not_found_error", .modelUnavailable),
        (429, "rate_limit_error", .rateLimited),
        (529, "overloaded_error", .providerUnavailable),
        (500, "api_error", .providerUnavailable),
        (400, "invalid_request_error", .unexpectedResponse)
    ])
    func providerErrorsMapToReadableTypedFailures(
        status: Int, type: String, expected: ExternalAITransportFailure
    ) async throws {
        let (transport, _) = try transport(.status(status, errorBody(type)))
        #expect(await transport.checkConnection() == .failed(expected))
    }

    @Test func statusCodeDecidesWhenTheErrorBodyIsUnreadable() async throws {
        let (transport, _) = try transport(.status(401, "<html>gateway</html>"))
        #expect(await transport.checkConnection() == .failed(.invalidCredential))
    }

    @Test func successForAnotherModelIsNotReportedAsConnected() async throws {
        let (transport, _) = try transport(.status(200, modelBody("claude-other")))
        #expect(await transport.checkConnection() == .failed(.unexpectedResponse))
    }

    @Test(arguments: [
        (URLError.Code.notConnectedToInternet, ExternalAITransportFailure.offline),
        (.timedOut, .timedOut),
        (.cancelled, .cancelled),
        (.badServerResponse, .providerUnavailable)
    ])
    func networkErrorsMapToTypedFailures(
        code: URLError.Code, expected: ExternalAITransportFailure
    ) async throws {
        let (transport, _) = try transport(.error(URLError(code)))
        #expect(await transport.checkConnection() == .failed(expected))
    }
}

struct ExternalAICredentialKeyTests {
    @Test func keyIsTrimmedAndRejectedWhenEmptyOrSpaced() {
        #expect(ExternalAICredentialKey.normalized("  \(placeholderKey)\n") == placeholderKey)
        #expect(ExternalAICredentialKey.normalized("   ") == nil)
        #expect(ExternalAICredentialKey.normalized("two parts") == nil)
        #expect(ExternalAICredentialKey.normalized(String(repeating: "a", count: 513)) == nil)
    }
}

/// Real Keychain, isolated service name, placeholder key; cleaned up.
@Suite(.serialized)
struct ExternalAIKeychainCredentialStoreTests {
    @Test func keyIsSavedReplacedAndDeletedInTheKeychainOnly() throws {
        let service = "com.taption.studio.tests.external-ai.\(UUID().uuidString)"
        let store = ExternalAIKeychainCredentialStore(service: service)
        defer { try? store.deleteKey(for: .claude) }

        #expect(try store.readKey(for: .claude) == nil)
        try store.saveKey(placeholderKey, for: .claude)
        #expect(try store.readKey(for: .claude) == placeholderKey)
        #expect(try store.readKey(for: .gemini) == nil)

        try store.saveKey("\(placeholderKey)-replaced", for: .claude)
        #expect(try store.readKey(for: .claude) == "\(placeholderKey)-replaced")

        let preferences = UserDefaults.standard.dictionaryRepresentation()
        #expect(!preferences.values.contains { "\($0)".contains(placeholderKey) })

        try store.deleteKey(for: .claude)
        #expect(try store.readKey(for: .claude) == nil)
        try store.deleteKey(for: .claude)
    }

    @Test func invalidKeyIsNotWritten() throws {
        let service = "com.taption.studio.tests.external-ai.\(UUID().uuidString)"
        let store = ExternalAIKeychainCredentialStore(service: service)
        defer { try? store.deleteKey(for: .claude) }

        #expect(throws: ExternalAICredentialError.invalidKey) {
            try store.saveKey("has space", for: .claude)
        }
        #expect(try store.readKey(for: .claude) == nil)
    }
}

struct ExternalAIConsentStoreTests {
    @Test func consentIsOffByDefaultAndPerProject() {
        let defaults = isolatedDefaults()
        let store = ExternalAIUserDefaultsConsentStore(defaults: defaults)
        let first = UUID()
        let second = UUID()

        #expect(!store.isConsentGranted(projectID: first))
        store.setConsent(true, projectID: first)
        #expect(store.isConsentGranted(projectID: first))
        #expect(!store.isConsentGranted(projectID: second))

        let reopened = ExternalAIUserDefaultsConsentStore(defaults: defaults)
        #expect(reopened.isConsentGranted(projectID: first))

        reopened.setConsent(false, projectID: first)
        #expect(!store.isConsentGranted(projectID: first))
        #expect(defaults.object(forKey: ExternalAIUserDefaultsConsentStore.defaultsKey) == nil)
    }
}

@MainActor
struct ExternalAIConnectionCoordinatorTests {
    /// AITAB1213: the API Keys list shows a mask and the last four characters.
    @Test func aSavedKeyIsShownOnlyAsAMaskAndItsLastFourCharacters() throws {
        let store = InMemoryCredentialStore()
        let coordinator = ExternalAIConnectionCoordinator(
            credentials: store,
            consent: ExternalAIUserDefaultsConsentStore(defaults: isolatedDefaults()),
            transport: GatedTransport(gate: GatedTransportGate(), outcome: .connected(modelID: "m")),
            projectID: nil
        )
        #expect(coordinator.storedKeyHint == nil)

        coordinator.keyDraft = placeholderKey
        coordinator.saveKey()
        #expect(coordinator.storedKeyHint == "••••real")
        #expect(coordinator.storedKeyHint?.contains("placeholder") == false)

        let reopened = ExternalAIConnectionCoordinator(
            credentials: store,
            consent: ExternalAIUserDefaultsConsentStore(defaults: isolatedDefaults()),
            transport: GatedTransport(gate: GatedTransportGate(), outcome: .connected(modelID: "m")),
            projectID: nil
        )
        #expect(reopened.storedKeyHint == "••••real")

        coordinator.deleteKey()
        #expect(coordinator.storedKeyHint == nil)
    }

    private func makeCoordinator(
        credentials: InMemoryCredentialStore = InMemoryCredentialStore(),
        reply: FakeExternalAIHTTPClient.Reply = .status(200, modelBody()),
        projectID: UUID? = UUID(),
        defaults: UserDefaults = isolatedDefaults()
    ) -> (ExternalAIConnectionCoordinator, InMemoryCredentialStore, FakeExternalAIHTTPClient) {
        let http = FakeExternalAIHTTPClient(reply)
        let coordinator = ExternalAIConnectionCoordinator(
            credentials: credentials,
            consent: ExternalAIUserDefaultsConsentStore(defaults: defaults),
            transport: ExternalAIClaudeTransport(credentials: credentials, http: http),
            projectID: projectID
        )
        return (coordinator, credentials, http)
    }

    @Test func savingTheKeyStoresItAndClearsTheDraft() throws {
        let (coordinator, store, _) = makeCoordinator()
        #expect(!coordinator.hasStoredKey)
        #expect(!coordinator.canCheckConnection)

        coordinator.keyDraft = " \(placeholderKey) "
        coordinator.saveKey()

        #expect(try store.readKey(for: .claude) == placeholderKey)
        #expect(coordinator.keyDraft.isEmpty)
        #expect(coordinator.hasStoredKey)
        #expect(coordinator.keyMessage == nil)
    }

    @Test func unreadableKeychainIsReportedInsteadOfShownAsNoKey() {
        let store = InMemoryCredentialStore()
        store.failRead = true
        let (coordinator, _, _) = makeCoordinator(credentials: store)
        #expect(coordinator.keyMessage == .readFailed)
        #expect(!coordinator.canCheckConnection)
        #expect(ExternalAIKeyMessage.readFailed.settingsMessageSource
            == AppUIStrings.settingsAIConnectionFailureUnreadableKeyMessage)
    }

    @Test func invalidOrFailedSaveKeepsTheStoreUnchangedAndReportsIt() throws {
        let (coordinator, store, _) = makeCoordinator()
        coordinator.keyDraft = "has space"
        coordinator.saveKey()
        #expect(coordinator.keyMessage == .invalidKey)
        #expect(try store.readKey(for: .claude) == nil)

        store.failSave = true
        coordinator.keyDraft = placeholderKey
        coordinator.saveKey()
        #expect(coordinator.keyMessage == .saveFailed)
        #expect(!coordinator.hasStoredKey)
        #expect(coordinator.keyDraft == placeholderKey)
    }

    @Test func userStartedCheckReportsConnectedAfterOneRequest() async throws {
        let (coordinator, _, http) = makeCoordinator()
        coordinator.keyDraft = placeholderKey
        coordinator.saveKey()
        #expect(http.requests.isEmpty)

        coordinator.checkConnection()
        #expect(coordinator.checkState == .checking)
        await coordinator.waitForCheck()

        #expect(coordinator.checkState == .connected(modelID: "claude-opus-5-5"))
        #expect(http.requests.count == 1)
    }

    @Test func rejectedKeyReportsReadableFailure() async throws {
        let (coordinator, _, _) = makeCoordinator(reply: .status(401, errorBody("authentication_error")))
        coordinator.keyDraft = placeholderKey
        coordinator.saveKey()

        coordinator.checkConnection()
        await coordinator.waitForCheck()

        #expect(coordinator.checkState == .failed(.invalidCredential))
        #expect(
            ExternalAITransportFailure.invalidCredential.settingsMessageSource
                == AppUIStrings.settingsAIConnectionFailureInvalidKeyMessage
        )
    }

    @Test func replacingOrDeletingTheKeyClearsTheEarlierCheckResult() async throws {
        let (coordinator, store, _) = makeCoordinator()
        coordinator.keyDraft = placeholderKey
        coordinator.saveKey()
        coordinator.checkConnection()
        await coordinator.waitForCheck()
        #expect(coordinator.checkState == .connected(modelID: "claude-opus-5-5"))

        coordinator.keyDraft = "\(placeholderKey)-2"
        coordinator.saveKey()
        #expect(coordinator.checkState == .idle)
        #expect(try store.readKey(for: .claude) == "\(placeholderKey)-2")

        coordinator.checkConnection()
        await coordinator.waitForCheck()
        coordinator.deleteKey()
        #expect(coordinator.checkState == .idle)
        #expect(!coordinator.hasStoredKey)
        #expect(try store.readKey(for: .claude) == nil)
        #expect(!coordinator.canCheckConnection)
    }

    @Test func deletingTheKeyDuringACheckDropsItsLateResult() async throws {
        let store = InMemoryCredentialStore()
        try store.saveKey(placeholderKey, for: .claude)
        let gate = GatedTransportGate()
        let coordinator = ExternalAIConnectionCoordinator(
            credentials: store,
            consent: ExternalAIUserDefaultsConsentStore(defaults: isolatedDefaults()),
            transport: GatedTransport(gate: gate, outcome: .connected(modelID: "claude-opus-5-5")),
            projectID: nil
        )

        coordinator.checkConnection()
        #expect(coordinator.checkState == .checking)
        coordinator.checkConnection()
        coordinator.deleteKey()
        await gate.release()
        await coordinator.waitForCheck()

        #expect(coordinator.checkState == .idle)
    }

    @Test func projectOptInIsOffByDefaultAndScopedToTheOpenProject() {
        let defaults = isolatedDefaults()
        let first = UUID()
        let second = UUID()
        let (coordinator, _, http) = makeCoordinator(projectID: first, defaults: defaults)

        #expect(!coordinator.isProjectConsentGranted)
        coordinator.setProjectConsent(true)
        #expect(coordinator.isProjectConsentGranted)

        coordinator.updateProject(second)
        #expect(!coordinator.isProjectConsentGranted)
        coordinator.updateProject(first)
        #expect(coordinator.isProjectConsentGranted)

        coordinator.updateProject(nil)
        coordinator.setProjectConsent(true)
        #expect(!coordinator.isProjectConsentGranted)
        #expect(http.requests.isEmpty)
    }

    @Test func providerRowsComeFromTheRegistryWithOnlyClaudeEnabled() {
        let (coordinator, _, _) = makeCoordinator()
        #expect(coordinator.providerRows.map(\.id) == [.claude, .chatGPTOpenAI, .gemini, .muse, .pickle])
        #expect(coordinator.providerRows.filter(\.isEnabled).map(\.id) == [.claude])
    }
}

struct ExternalAIConnectionCatalogTests {
    @Test func everyConnectionStringHasEnglishSourceAndAuthoredKorean() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Language/screens/settings.json")
        let payload = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        )
        let entries = try #require(payload["entries"] as? [[String: Any]])
        let bySource = Dictionary(
            entries.compactMap { entry -> (String, [String: Any])? in
                guard let source = entry["source"] as? String else { return nil }
                return (source, entry)
            },
            uniquingKeysWith: { first, _ in first }
        )
        let sources = ExternalAITransportFailure.allCases.map(\.settingsMessageSource)
            + [ExternalAIKeyMessage.invalidKey, .saveFailed, .deleteFailed, .readFailed].map(\.settingsMessageSource)
            + [
                AppUIStrings.settingsAIProviderClaudeDetail,
                AppUIStrings.settingsAIProviderPlannedDetail,
                AppUIStrings.settingsAIConnectionSectionTitle,
                AppUIStrings.settingsAIConnectionSectionDetail,
                AppUIStrings.settingsAIConnectionPhaseDetail,
                AppUIStrings.settingsAIConnectionKeyStorageDetail,
                AppUIStrings.settingsAIConnectionComingLaterTitle,
                AppUIStrings.settingsAIConnectionKeySavedTitle,
                AppUIStrings.settingsAIConnectionNoKeyTitle,
                AppUIStrings.settingsAIConnectionKeyFieldTitle,
                AppUIStrings.settingsAIConnectionSaveKeyTitle,
                AppUIStrings.settingsAIConnectionReplaceKeyTitle,
                AppUIStrings.settingsAIConnectionDeleteKeyTitle,
                AppUIStrings.settingsAIConnectionCheckTitle,
                AppUIStrings.settingsAIConnectionCheckingMessage,
                AppUIStrings.settingsAIConnectionConnectedTemplate,
                AppUIStrings.settingsAIConnectionProjectConsentTitle,
                AppUIStrings.settingsAIConnectionProjectConsentDetail,
                AppUIStrings.settingsAIConnectionNoProjectMessage
            ]
        for source in sources {
            let entry = try #require(bySource[source], "missing catalog entry: \(source)")
            #expect(entry["eng"] as? String == source)
            let korean = try #require(entry["kor"] as? String)
            #expect(!korean.isEmpty && korean != "N/A" && korean != source)
        }
    }
}
