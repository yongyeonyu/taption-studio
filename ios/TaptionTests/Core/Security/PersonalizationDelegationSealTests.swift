import CryptoKit
import Foundation
import Testing
@testable import Taption

/// PERS1201A01 section 6.3. The test plays the worker with keys it makes for
/// the run; no worker key exists yet and none is written here. Nothing is
/// sent anywhere.
@Suite struct PersonalizationDelegationSealTests {
    /// What a worker does with an envelope, with the same system primitives.
    private static func workerOpen(
        _ envelope: PersonalizationDelegationEnvelope, workerKey: Curve25519.KeyAgreement.PrivateKey
    ) throws -> Data {
        var recipient = try HPKE.Recipient(
            privateKey: workerKey,
            ciphersuite: PersonalizationDelegationSeal.ciphersuite,
            info: PersonalizationDelegationSeal.jobKeyInfo(jobID: envelope.jobID),
            encapsulatedKey: envelope.encapsulatedKey
        )
        let jobKey = SymmetricKey(
            data: try recipient.open(envelope.sealedJobKey, authenticating: envelope.replyPublicKey)
        )
        return try AES.GCM.open(
            AES.GCM.SealedBox(combined: envelope.payload), using: jobKey,
            authenticating: PersonalizationDelegationSeal.payloadContext(jobID: envelope.jobID)
        )
    }

    private static func workerReply(
        _ adapter: Data, to envelope: PersonalizationDelegationEnvelope, jobID: UUID? = nil
    ) throws -> PersonalizationDelegationReply {
        var sender = try HPKE.Sender(
            recipientKey: Curve25519.KeyAgreement.PublicKey(rawRepresentation: envelope.replyPublicKey),
            ciphersuite: PersonalizationDelegationSeal.ciphersuite,
            info: PersonalizationDelegationSeal.replyInfo(jobID: jobID ?? envelope.jobID)
        )
        let ciphertext = try sender.seal(adapter, authenticating: Data())
        return PersonalizationDelegationReply(
            jobID: envelope.jobID, encapsulatedKey: Data(sender.encapsulatedKey), ciphertext: Data(ciphertext)
        )
    }

    private static func payload() -> Data { Data("synthetic job rows \(UUID().uuidString)".utf8) }

    @Test func onlyTheNamedWorkerOpensTheJob() throws {
        let worker = Curve25519.KeyAgreement.PrivateKey()
        let otherWorker = Curve25519.KeyAgreement.PrivateKey()
        let payload = Self.payload()
        let jobID = UUID()
        let sealed = try PersonalizationDelegationSeal.seal(payload, jobID: jobID, workerPublicKey: worker.publicKey)
        let envelope = sealed.envelope

        #expect(envelope.schema == "taption.personalization_delegation.v1")
        #expect(envelope.workerKeyID == PersonalizationDelegationSeal.keyID(of: worker.publicKey))
        #expect(try Self.workerOpen(envelope, workerKey: worker) == payload)
        #expect(throws: (any Error).self) { _ = try Self.workerOpen(envelope, workerKey: otherWorker) }

        // What the relay stores shows neither the data nor a key.
        let stored = try JSONEncoder().encode(envelope)
        #expect(stored.range(of: payload) == nil)
        #expect(envelope.payload.range(of: payload) == nil)
        #expect(stored.range(of: Data(sealed.replyPrivateKey.rawRepresentation.base64EncodedString().utf8)) == nil)
    }

    @Test func everyJobHasItsOwnKeys() throws {
        let worker = Curve25519.KeyAgreement.PrivateKey()
        let payload = Self.payload()
        let jobID = UUID()
        let first = try PersonalizationDelegationSeal.seal(payload, jobID: jobID, workerPublicKey: worker.publicKey)
        let second = try PersonalizationDelegationSeal.seal(payload, jobID: jobID, workerPublicKey: worker.publicKey)
        #expect(first.envelope.payload != second.envelope.payload)
        #expect(first.envelope.sealedJobKey != second.envelope.sealedJobKey)
        #expect(first.envelope.encapsulatedKey != second.envelope.encapsulatedKey)
        #expect(first.envelope.replyPublicKey != second.envelope.replyPublicKey)
    }

    @Test func aChangedEnvelopeDoesNotOpen() throws {
        let worker = Curve25519.KeyAgreement.PrivateKey()
        let sealed = try PersonalizationDelegationSeal.seal(
            Self.payload(), jobID: UUID(), workerPublicKey: worker.publicKey
        )
        var otherJob = sealed.envelope
        otherJob.jobID = UUID()
        #expect(throws: (any Error).self) { _ = try Self.workerOpen(otherJob, workerKey: worker) }

        var changedPayload = sealed.envelope
        changedPayload.payload[changedPayload.payload.count / 2] ^= 0x01
        #expect(throws: (any Error).self) { _ = try Self.workerOpen(changedPayload, workerKey: worker) }

        // A relay that swaps in its own reply key breaks the job key seal.
        var swappedReplyKey = sealed.envelope
        swappedReplyKey.replyPublicKey = Curve25519.KeyAgreement.PrivateKey().publicKey.rawRepresentation
        #expect(throws: (any Error).self) { _ = try Self.workerOpen(swappedReplyKey, workerKey: worker) }
    }

    @Test func replyOpensOnlyForItsJobAndItsKey() throws {
        let worker = Curve25519.KeyAgreement.PrivateKey()
        let jobID = UUID()
        let sealed = try PersonalizationDelegationSeal.seal(Self.payload(), jobID: jobID, workerPublicKey: worker.publicKey)
        let adapter = Data("synthetic adapter \(UUID().uuidString)".utf8)
        let reply = try Self.workerReply(adapter, to: sealed.envelope)
        #expect(reply.ciphertext.range(of: adapter) == nil)
        #expect(try PersonalizationDelegationSeal.open(
            reply, jobID: jobID, replyPrivateKey: sealed.replyPrivateKey
        ) == adapter)

        let cannotOpen = PersonalizationDelegationSeal.Failure.cannotOpen
        #expect(throws: cannotOpen) {
            _ = try PersonalizationDelegationSeal.open(
                reply, jobID: jobID, replyPrivateKey: Curve25519.KeyAgreement.PrivateKey()
            )
        }
        #expect(throws: cannotOpen) {
            _ = try PersonalizationDelegationSeal.open(
                reply, jobID: UUID(), replyPrivateKey: sealed.replyPrivateKey
            )
        }
        // A reply made for another job, relabelled as this one.
        let relabelled = try Self.workerReply(adapter, to: sealed.envelope, jobID: UUID())
        #expect(throws: cannotOpen) {
            _ = try PersonalizationDelegationSeal.open(
                relabelled, jobID: jobID, replyPrivateKey: sealed.replyPrivateKey
            )
        }
        var changed = reply
        changed.ciphertext[changed.ciphertext.startIndex] ^= 0x01
        #expect(throws: cannotOpen) {
            _ = try PersonalizationDelegationSeal.open(
                changed, jobID: jobID, replyPrivateKey: sealed.replyPrivateKey
            )
        }
    }

    @Test func aJobOverTheUploadLimitIsRefused() throws {
        let worker = Curve25519.KeyAgreement.PrivateKey()
        #expect(PersonalizationDelegationSeal.maximumPayloadByteCount == 4 * 1024 * 1024)
        #expect(throws: PersonalizationDelegationSeal.Failure.tooLarge) {
            _ = try PersonalizationDelegationSeal.seal(
                Data(count: PersonalizationDelegationSeal.maximumPayloadByteCount + 1),
                jobID: UUID(), workerPublicKey: worker.publicKey
            )
        }
    }

    /// The reply key waits under the master key while the job runs.
    @Test func replyKeyCanWaitUnderTheMasterKey() throws {
        let vault = try PersonalizationKeyVault(policy: PersonalizationKeyVaultPolicy(pinIterations: 2_000))
            .create(pin: String(format: "%06d", Int.random(in: 0 ... 999_999)))
        let worker = Curve25519.KeyAgreement.PrivateKey()
        let jobID = UUID()
        let sealed = try PersonalizationDelegationSeal.seal(Self.payload(), jobID: jobID, workerPublicKey: worker.publicKey)
        let context = PersonalizationEnvelopeCrypto.Context(userID: "user-a", kind: .jobReplyKey, id: jobID.uuidString)
        let kept = try PersonalizationEnvelopeCrypto.seal(
            sealed.replyPrivateKey.rawRepresentation, with: vault.masterKey, context: context
        )
        let restored = try Curve25519.KeyAgreement.PrivateKey(
            rawRepresentation: try PersonalizationEnvelopeCrypto.open(kept, with: vault.masterKey, context: context)
        )
        let adapter = Data("synthetic adapter".utf8)
        let reply = try Self.workerReply(adapter, to: sealed.envelope)
        #expect(try PersonalizationDelegationSeal.open(reply, jobID: jobID, replyPrivateKey: restored) == adapter)
    }
}
