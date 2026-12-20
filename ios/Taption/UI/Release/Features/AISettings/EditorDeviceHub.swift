import BOKKIBYOA
import Foundation
import Security
import SwiftUI
import UIKit

/// Installation identity and App Attest key identifiers stay in this device's keychain.
private actor EditorDeviceVault {
    static let shared = EditorDeviceVault()
    struct Entry: Codable, Sendable {
        let account: UUID
        var key: String?
    }

    private func query(_ host: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "FINALiER.BYOA.device.v1." + host.lowercased(),
         kSecAttrAccount as String: "installation"]
    }

    private func load(_ host: String) throws -> Entry? {
        var request = query(host)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw BYOAHub.Failure.blocked }
        return try JSONDecoder().decode(Entry.self, from: data)
    }

    private func save(_ entry: Entry, host: String) throws {
        let fields: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(entry)]
        let item = query(host).merging(fields) { _, new in new }
            .merging([kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { _, new in new }
        var status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem { status = SecItemUpdate(query(host) as CFDictionary, fields as CFDictionary) }
        guard status == errSecSuccess else { throw BYOAHub.Failure.blocked }
    }

    func account(_ host: String) throws -> UUID {
        if let entry = try load(host) { return entry.account }
        let entry = Entry(account: UUID(), key: nil)
        try save(entry, host: host)
        return entry.account
    }

    func key(_ host: String, account: UUID) async throws -> String {
        guard let entry = try load(host), entry.account == account else { throw BYOAHub.Failure.blocked }
        if let key = entry.key { return key }
        let key = try await BYOAHub.makeDeviceKey()
        try Task.checkCancellation()
        guard var latest = try load(host), latest.account == account else { throw BYOAHub.Failure.blocked }
        if let existing = latest.key { return existing }
        latest.key = key
        try save(latest, host: host)
        return key
    }
}

struct EditorDeviceHubView: View {
    let connection: AgentConnection
    let dispatch: (String, String?) -> Bool
    @Environment(\.appUILocalization) private var loc
    @Environment(\.scenePhase) private var phase
    @State private var identity: EditorHubIdentity?
    @State private var confirm = false
    @State private var failed = false

    var body: some View {
        if let identity {
            EditorHubPanel(identity: identity, connection: connection, dispatch: dispatch)
                .id(identity.account)
        } else {
            EditorAgentSettingsForm(hub: nil) {
                Button(loc.text(AppUIStrings.agentConnect)) { confirm = true }
                    .confirmationDialog(loc.text(AppUIStrings.agentAllowRequests), isPresented: $confirm) {
                        Button(loc.text(AppUIStrings.agentConnect)) { prepare() }
                    }
                if failed { Text(loc.text(AppUIStrings.agentFailed)) }
            }
        }
    }

    private func prepare() {
        guard phase == .active else { return }
        Task {
            do {
                let account = try await EditorDeviceVault.shared.account(connection.host)
                guard UIApplication.shared.applicationState == .active else { return }
                // Enable preview only after the product issuer grants this tool.
                // The hub still enforces its own signed scope.
                var tools: Set<String> = [EditorAgentTool.helpTour.rawValue]
                if Bundle.main.object(forInfoDictionaryKey: "FINALIER_BYOA_PREVIEW_ENABLED") as? String == "YES" {
                    tools.insert(EditorAgentActions.preview)
                }
                identity = EditorHubIdentity(account: account, allowedTools: tools, deliver: nil) {
                    let key = try await EditorDeviceVault.shared.key(connection.host, account: account)
                    let ticket = try await BYOAHub.deviceTicket(to: connection, product: "finalier", keyID: key) {
                        await MainActor.run { UIApplication.shared.applicationState == .active }
                    }
                    return try JSONEncoder().encode(DeviceReply(account: account, product: "finalier",
                        ticket: ticket, tools: Array(tools)))
                }
                failed = false
            } catch { failed = true }
        }
    }

    private struct DeviceReply: Encodable {
        let account: UUID
        let product, ticket: String
        let tools: [String]
    }
}
