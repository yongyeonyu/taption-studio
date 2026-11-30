import Foundation
import Security

/// Owns the user's own provider key (`FEAT-028`, owner decision 2026-11-25):
/// one Keychain generic-password item per provider, synchronized through
/// iCloud Keychain, readable only while the device is unlocked. No copy goes
/// to `UserDefaults`, a project package, an export, a log or a diagnostic.
nonisolated protocol ExternalAICredentialStoring: Sendable {
    func readKey(for provider: AIProviderID) throws -> String?
    func saveKey(_ key: String, for provider: AIProviderID) throws
    func deleteKey(for provider: AIProviderID) throws
}

extension ExternalAICredentialStoring {
    func hasKey(for provider: AIProviderID) -> Bool {
        ((try? readKey(for: provider)) ?? nil) != nil
    }
}

nonisolated enum ExternalAICredentialError: Error, Equatable, Sendable {
    case invalidKey
    /// Keychain status only; never the key.
    case keychain(OSStatus)
}

nonisolated enum ExternalAICredentialKey {
    static let maximumLength = 512

    /// Trims surrounding whitespace and rejects an empty key, a key with
    /// whitespace or control characters inside it, or an implausibly long
    /// one. The provider decides whether the key itself is valid.
    static func normalized(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maximumLength else { return nil }
        let forbidden = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        guard trimmed.unicodeScalars.allSatisfy({ !forbidden.contains($0) }) else {
            return nil
        }
        return trimmed
    }
}

nonisolated struct ExternalAIKeychainCredentialStore: ExternalAICredentialStoring {
    static let defaultService = "com.taption.studio.external-ai.provider-key"

    let service: String

    init(service: String = Self.defaultService) {
        self.service = service
    }

    func readKey(for provider: AIProviderID) throws -> String? {
        var query = baseQuery(for: provider)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let key = String(data: data, encoding: .utf8) else {
                return nil
            }
            return key
        case errSecItemNotFound:
            return nil
        default:
            throw ExternalAICredentialError.keychain(status)
        }
    }

    func saveKey(_ key: String, for provider: AIProviderID) throws {
        guard let normalized = ExternalAICredentialKey.normalized(key) else {
            throw ExternalAICredentialError.invalidKey
        }
        let data = Data(normalized.utf8)
        let query = baseQuery(for: provider)
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw ExternalAICredentialError.keychain(addStatus)
            }
        default:
            throw ExternalAICredentialError.keychain(updateStatus)
        }
    }

    func deleteKey(for provider: AIProviderID) throws {
        let status = SecItemDelete(baseQuery(for: provider) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ExternalAICredentialError.keychain(status)
        }
    }

    private func baseQuery(for provider: AIProviderID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.rawValue,
            // iCloud Keychain item; queries must name it explicitly or they
            // would miss it.
            kSecAttrSynchronizable as String: kCFBooleanTrue as Any
        ]
    }
}
