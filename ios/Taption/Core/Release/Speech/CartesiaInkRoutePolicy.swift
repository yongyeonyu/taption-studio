import Foundation
import Security

// FNR1207A01: who may send audio to the cloud engine, and when.
//
// The frame is the one the owner set for the relay's Deepgram route: project
// consent, a summary confirmed before each send, extracted audio only, and
// on-device recognition when anything is missing or fails.

/// The user's own Cartesia key (BYOK). Kept in the Keychain on this device
/// only: never in the project, preferences, logs or the app bundle.
nonisolated protocol CartesiaInkCredentialStoring: Sendable {
    func readKey() -> String?
    func saveKey(_ key: String) throws
    func deleteKey() throws
}

extension CartesiaInkCredentialStoring {
    var hasKey: Bool { readKey() != nil }
}

nonisolated enum CartesiaInkCredentialError: Error, Equatable, Sendable {
    case invalidKey
    case keychain(status: Int32)
}

nonisolated struct CartesiaInkKeychainCredentialStore: CartesiaInkCredentialStoring {
    static let service = CloudSTTProvider.cartesiaInk.keychainService
    static let account = "user-key"
    static let maximumLength = 512

    /// ELB1209A01: one store per provider, each under its own service name.
    let service: String

    init(provider: CloudSTTProvider = .cartesiaInk) {
        service = provider.keychainService
    }

    static func normalized(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maximumLength,
              !trimmed.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        return trimmed
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: Self.account
        ]
    }

    func readKey() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let key = String(data: data, encoding: .utf8) else { return nil }
        return Self.normalized(key)
    }

    func saveKey(_ key: String) throws {
        guard let normalized = Self.normalized(key) else { throw CartesiaInkCredentialError.invalidKey }
        SecItemDelete(baseQuery as CFDictionary)
        var attributes = baseQuery
        attributes[kSecValueData as String] = Data(normalized.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        // ELB1212A01: never iCloud Keychain; the key stays encrypted on this device.
        attributes[kSecAttrSynchronizable as String] = kCFBooleanFalse
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw CartesiaInkCredentialError.keychain(status: status) }
    }

    func deleteKey() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw CartesiaInkCredentialError.keychain(status: status)
        }
    }
}

/// The engine choice and the per-project consent. Both are off until the user
/// turns them on; both live in app preferences on this device, never in the
/// project package, so a shared project arrives without consent.
nonisolated final class CartesiaInkSelectionStore: @unchecked Sendable {
    static let selectedKey = CloudSTTProvider.cartesiaInk.selectedDefaultsKey
    static let consentKey = CloudSTTProvider.cartesiaInk.consentDefaultsKey

    /// ELB1209A01: each provider keeps its own choice and consent, so consent
    /// given for one provider never covers another.
    let provider: CloudSTTProvider
    private let selectedKey: String
    private let consentKey: String
    private let defaults: UserDefaults
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard, provider: CloudSTTProvider = .cartesiaInk) {
        self.defaults = defaults
        self.provider = provider
        selectedKey = provider.selectedDefaultsKey
        consentKey = provider.consentDefaultsKey
    }

    /// False on a fresh install and in every build configuration.
    var isCloudEngineSelected: Bool {
        get { defaults.bool(forKey: selectedKey) }
        set {
            if newValue {
                defaults.set(true, forKey: selectedKey)
            } else {
                defaults.removeObject(forKey: selectedKey)
            }
        }
    }

    func isConsentGranted(projectID: UUID) -> Bool {
        lock.withLock { ids().contains(projectID.uuidString) }
    }

    func setConsent(_ granted: Bool, projectID: UUID) {
        lock.withLock {
            var all = ids()
            if granted { all.insert(projectID.uuidString) } else { all.remove(projectID.uuidString) }
            if all.isEmpty {
                defaults.removeObject(forKey: consentKey)
            } else {
                defaults.set(all.sorted(), forKey: consentKey)
            }
        }
    }

    private func ids() -> Set<String> {
        Set(defaults.stringArray(forKey: consentKey) ?? [])
    }
}

nonisolated enum CartesiaInkRoutePolicy {
    enum OnDeviceReason: String, Equatable, Sendable {
        case notSelected = "not_selected"
        case keyRequired = "key_required"
        case noProject = "no_project"
        case sendNotConfirmed = "send_not_confirmed"
    }

    enum Route: Equatable, Sendable {
        case onDevice(OnDeviceReason)
        /// Ask the user to confirm the send summary (and, the first time in a
        /// project, to consent). Nothing is sent yet.
        case askBeforeSending(needsProjectConsent: Bool)
        case cloud
    }

    /// What the engine picker shows.
    enum Availability: String, Equatable, Sendable {
        case keyRequired = "key_required"
        case ready
    }

    static func availability(hasKey: Bool) -> Availability {
        hasKey ? .ready : .keyRequired
    }

    /// `sendConfirmed` is true only for the run the user just confirmed. A
    /// run that is not confirmed never reaches `.cloud`, whatever is stored.
    static func route(
        isSelected: Bool,
        hasKey: Bool,
        projectID: UUID?,
        hasProjectConsent: Bool,
        sendConfirmed: Bool
    ) -> Route {
        guard isSelected else { return .onDevice(.notSelected) }
        guard hasKey else { return .onDevice(.keyRequired) }
        guard projectID != nil else { return .onDevice(.noProject) }
        guard sendConfirmed else {
            return .askBeforeSending(needsProjectConsent: !hasProjectConsent)
        }
        return .cloud
    }

    /// Choosing the cloud engine in Settings is allowed only with a key and
    /// after the user confirmed that audio is sent to Cartesia.
    static func canSelect(hasKey: Bool, transferConfirmed: Bool) -> Bool {
        hasKey && transferConfirmed
    }
}

/// What the confirmation before a send states. Counts and durations only.
nonisolated struct CartesiaInkSendSummary: Equatable, Sendable {
    let audioDurationSeconds: TimeInterval
    let languageCode: String?

    /// Fixed facts of every send, for the confirmation text and for tests.
    static let sendsExtractedAudioOnly = true
    static let sendsVideo = false
    static let sendsFileOrProjectName = false
    static let destinationName = "Cartesia"
}
