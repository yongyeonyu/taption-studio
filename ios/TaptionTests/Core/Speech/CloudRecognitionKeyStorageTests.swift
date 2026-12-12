import Foundation
import Security
import Testing
@testable import Taption

/// ELB1212A01: a user's cloud recognition key is kept encrypted in this
/// device's Keychain only: never iCloud Keychain, never another device.
@Suite(.serialized)
struct CloudRecognitionKeyStorageTests {
    @Test func savedKeyStaysOnThisDeviceAndOutOfICloudKeychain() throws {
        let store = CartesiaInkKeychainCredentialStore(provider: .elevenLabsScribe)
        let previous = store.readKey()
        defer {
            try? store.deleteKey()
            if let previous { try? store.saveKey(previous) }
        }

        try store.saveKey("  test-key-ELB1212A01  ")
        #expect(store.readKey() == "test-key-ELB1212A01")

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: CloudSTTProvider.elevenLabsScribe.keychainService,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        let items = try #require(result as? [[String: Any]])
        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(item[kSecAttrAccessible as String] as? String
            == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
        #expect((item[kSecAttrSynchronizable as String] as? Bool ?? false) == false)

        try store.deleteKey()
        #expect(store.readKey() == nil)
    }
}
