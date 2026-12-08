import CryptoKit
import Foundation

/// File encryption for personalization data (PERS1201A01 section 6.2):
/// AES-256-GCM under the master key, a fresh random nonce for every file, and
/// the file's identity bound in as authenticated data. A file moved to
/// another user, another kind or another id does not open.
nonisolated enum PersonalizationEnvelopeCrypto {
    enum Kind: String, CaseIterable, Sendable {
        case pair
        case dictionary
        case adapter
        case profile
        /// The one-time key that opens a remote job's reply, kept until the
        /// job ends.
        case jobReplyKey = "job-reply-key"
    }

    /// What a file is: bound into the encryption, never written in the file.
    struct Context: Equatable, Sendable {
        let userID: String
        let kind: Kind
        let id: String

        /// `taption-pers-v1|data|{userID}|{kind}|{id}`. A component that is
        /// empty or holds the separator would make two contexts collide.
        var authenticatedData: Data? {
            guard !userID.isEmpty, !id.isEmpty, !userID.contains("|"), !id.contains("|") else { return nil }
            return Data("taption-pers-v1|data|\(userID)|\(kind.rawValue)|\(id)".utf8)
        }
    }

    enum Failure: Error, Equatable, Sendable {
        case invalidContext
        case tooLarge
        case notAnEnvelope
        /// Wrong key, wrong context, or changed bytes. The three are not told
        /// apart on purpose.
        case cannotOpen
    }

    /// The adapter archive limit of the learning package.
    static let maximumPlaintextByteCount = 512 * 1024 * 1024
    static let magic = Data("TPE1".utf8)

    static func seal(_ plaintext: Data, with masterKey: PersonalizationMasterKey, context: Context) throws -> Data {
        guard let authenticated = context.authenticatedData else { throw Failure.invalidContext }
        guard plaintext.count <= maximumPlaintextByteCount else { throw Failure.tooLarge }
        guard let combined = try? AES.GCM.seal(
            plaintext, using: masterKey.key, nonce: AES.GCM.Nonce(), authenticating: authenticated
        ).combined else {
            throw Failure.cannotOpen
        }
        return magic + combined
    }

    static func open(_ envelope: Data, with masterKey: PersonalizationMasterKey, context: Context) throws -> Data {
        guard let authenticated = context.authenticatedData else { throw Failure.invalidContext }
        guard envelope.count >= magic.count + 28, envelope.prefix(magic.count) == magic else {
            throw Failure.notAnEnvelope
        }
        guard let box = try? AES.GCM.SealedBox(combined: envelope.dropFirst(magic.count)),
              let plaintext = try? AES.GCM.open(box, using: masterKey.key, authenticating: authenticated) else {
            throw Failure.cannotOpen
        }
        return plaintext
    }
}
