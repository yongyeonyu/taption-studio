import CryptoKit
import Foundation

// PERS1201A01 section 6.3: the delegation envelope for one training job.
//
// On-device training never needs this: the master key stays on the device.
// A remote worker has to read the pairs to train on them, so for that one
// job, and only after the user agreed to it, the app:
//
//   1. makes a one-time job key (256 random bits),
//   2. encrypts the job's data with it (AES-256-GCM),
//   3. seals the job key to the worker's public key (HPKE, RFC 9180),
//   4. adds a one-time public key the worker seals the adapter back to.
//
// The relay stores and forwards the envelope and cannot open it. The worker
// opens only this job and drops the job key when the job ends. The master
// key, the PIN and the recovery key are not part of any of this and never
// leave the device.
//
// This file only builds and opens the format. It sends nothing and nothing
// in the app calls it yet. The worker's public key is a parameter: the app
// will pin it in its bundle when a worker exists (a key fetched at run time
// is not trusted), and no key is written in this repository.

nonisolated struct PersonalizationDelegationEnvelope: Codable, Equatable, Sendable {
    static let schema = "taption.personalization_delegation.v1"
    /// DHKEM(X25519, HKDF-SHA256), HKDF-SHA256, ChaCha20-Poly1305.
    static let suite = "hpke-x25519-hkdf-sha256-chacha20poly1305"

    var schema: String
    var suite: String
    var jobID: UUID
    /// SHA-256 of the worker public key the job key was sealed to.
    var workerKeyID: String
    /// HPKE encapsulated key for the job key.
    var encapsulatedKey: Data
    var sealedJobKey: Data
    /// The job's data under the job key: AES-256-GCM, nonce and tag included.
    var payload: Data
    /// One-time public key for the worker's reply.
    var replyPublicKey: Data
}

/// What the worker sends back: the adapter sealed to the job's reply key.
nonisolated struct PersonalizationDelegationReply: Codable, Equatable, Sendable {
    var jobID: UUID
    var encapsulatedKey: Data
    var ciphertext: Data
}

nonisolated enum PersonalizationDelegationSeal {
    enum Failure: Error, Equatable, Sendable {
        case tooLarge
        case unsupportedEnvelope
        case sealingFailed
        /// Wrong key, wrong job, or changed bytes; not told apart on purpose.
        case cannotOpen
    }

    /// A job's upload limit in the directive (section 4.2).
    static let maximumPayloadByteCount = 4 * 1024 * 1024
    static let ciphersuite = HPKE.Ciphersuite.Curve25519_SHA256_ChachaPoly

    struct Sealed: Sendable {
        let envelope: PersonalizationDelegationEnvelope
        /// Opens the worker's reply. The caller keeps it encrypted under the
        /// master key until the job ends, then drops it.
        let replyPrivateKey: Curve25519.KeyAgreement.PrivateKey
    }

    static func keyID(of publicKey: Curve25519.KeyAgreement.PublicKey) -> String {
        SHA256.hash(data: publicKey.rawRepresentation).map { String(format: "%02x", $0) }.joined()
    }

    static func jobKeyInfo(jobID: UUID) -> Data {
        Data("taption-pers-v1|job-key|\(jobID.uuidString.lowercased())".utf8)
    }

    static func payloadContext(jobID: UUID) -> Data {
        Data("taption-pers-v1|job|\(jobID.uuidString.lowercased())".utf8)
    }

    static func replyInfo(jobID: UUID) -> Data {
        Data("taption-pers-v1|reply|\(jobID.uuidString.lowercased())".utf8)
    }

    /// Seals one job's data for one worker. Every call makes a new job key
    /// and a new reply key.
    static func seal(
        _ payload: Data, jobID: UUID, workerPublicKey: Curve25519.KeyAgreement.PublicKey
    ) throws -> Sealed {
        guard payload.count <= maximumPayloadByteCount else { throw Failure.tooLarge }
        do {
            let jobKey = SymmetricKey(size: .bits256)
            let sealedPayload = try AES.GCM.seal(
                payload, using: jobKey, authenticating: payloadContext(jobID: jobID)
            )
            guard let combined = sealedPayload.combined else { throw Failure.sealingFailed }
            var sender = try HPKE.Sender(
                recipientKey: workerPublicKey, ciphersuite: ciphersuite, info: jobKeyInfo(jobID: jobID)
            )
            let replyPrivateKey = Curve25519.KeyAgreement.PrivateKey()
            let replyPublicKey = replyPrivateKey.publicKey.rawRepresentation
            // The reply key is authenticated with the job key, so the relay
            // cannot swap in a key of its own.
            let sealedJobKey = try sender.seal(
                jobKey.withUnsafeBytes { Data($0) }, authenticating: replyPublicKey
            )
            return Sealed(
                envelope: PersonalizationDelegationEnvelope(
                    schema: PersonalizationDelegationEnvelope.schema,
                    suite: PersonalizationDelegationEnvelope.suite,
                    jobID: jobID,
                    workerKeyID: keyID(of: workerPublicKey),
                    encapsulatedKey: Data(sender.encapsulatedKey),
                    sealedJobKey: Data(sealedJobKey),
                    payload: combined,
                    replyPublicKey: replyPublicKey
                ),
                replyPrivateKey: replyPrivateKey
            )
        } catch let failure as Failure {
            throw failure
        } catch {
            throw Failure.sealingFailed
        }
    }

    /// Opens the worker's reply for this job with the job's reply key.
    static func open(
        _ reply: PersonalizationDelegationReply,
        jobID: UUID,
        replyPrivateKey: Curve25519.KeyAgreement.PrivateKey
    ) throws -> Data {
        guard reply.jobID == jobID else { throw Failure.cannotOpen }
        do {
            var recipient = try HPKE.Recipient(
                privateKey: replyPrivateKey, ciphersuite: ciphersuite,
                info: replyInfo(jobID: jobID), encapsulatedKey: reply.encapsulatedKey
            )
            return try recipient.open(reply.ciphertext, authenticating: Data())
        } catch {
            throw Failure.cannotOpen
        }
    }
}
