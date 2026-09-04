import CryptoKit
import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

struct SubtitleLearningArtifactStoreTests {
    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "subtitle-learning-artifacts-\(UUID().uuidString)",
            isDirectory: true
        )
    }

    private func descriptor(
        id: UUID = UUID(),
        datasetID: UUID = UUID(),
        payload: Data,
        kind: SubtitleLearningArtifactKind = .packagingPolicy
    ) -> SubtitleLearningArtifactDescriptor {
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        return SubtitleLearningArtifactDescriptor(
            artifactID: id,
            datasetID: datasetID,
            language: "kor",
            kind: kind,
            sourceRevision: 4,
            byteCount: Int64(payload.count),
            sha256: digest,
            createdAtMillis: 1
        )
    }

    private func trustReceipt(
        payload: Data,
        kind: SubtitleLearningArtifactKind
    ) -> SubtitleLearningArtifactTrustReceipt {
        let hash = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let role: String
        switch kind {
        case .boundaryTimingModel: role = "boundary_timing"
        case .packagingPolicy: role = "style_policy"
        case .llmAdapter: role = "llm_adapter"
        case .correctionPolicy: role = "correction_policy"
        case .dataset: role = "dataset"
        }
        return SubtitleLearningArtifactTrustReceipt(
            manifestSHA256: String(repeating: "a", count: 64),
            signatureAlgorithm: "openssl-sha256-rsa-or-ecdsa",
            modelID: "qwen3-1.7b-4bit",
            modelRevision: "revision",
            promotionEligible: true,
            role: role,
            rolePayloadSHA256: hash,
            signatureStatus: "verified_signed",
            model: .init(id: "qwen3-1.7b-4bit", revision: "revision"),
            rolePayload: .init(sha256: hash, byteCount: Int64(payload.count)),
            rolePayloadByteCount: Int64(payload.count),
            promotionEligibility: [role: true],
            networkAccess: false,
            externalTransfer: false
        )
    }

    @Test func activatePublishesVerifiedArtifactAndReadback() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        let payload = Data("policy-v1".utf8)
        let item = descriptor(payload: payload)
        defer { try? store.reset() }

        try store.activate(descriptor: item, payload: payload)
        #expect(store.evaluate(item.artifactID) == .valid(item))
        #expect(store.activeArtifact == item)
        #expect(store.previousArtifact == nil)
    }

    @Test func activationAndRollbackSwapOneActivationRecord() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        let firstPayload = Data("policy-v1".utf8)
        let secondPayload = Data("policy-v2".utf8)
        let first = descriptor(payload: firstPayload)
        let second = descriptor(payload: secondPayload)
        defer { try? store.reset() }

        try store.activate(descriptor: first, payload: firstPayload)
        try store.activate(descriptor: second, payload: secondPayload)
        #expect(store.activeArtifact == second)
        #expect(store.previousArtifact == first)

        let rolledBack = try store.rollback()
        #expect(rolledBack == first)
        #expect(store.activeArtifact == first)
        #expect(store.previousArtifact == second)
    }

    @Test func payloadTamperingFailsClosed() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        let payload = Data("policy".utf8)
        let item = descriptor(payload: payload)
        defer { try? store.reset() }
        try store.activate(descriptor: item, payload: payload)

        let payloadURL = store.managedDirectoryURL
            .appendingPathComponent("versions", isDirectory: true)
            .appendingPathComponent(item.artifactID.uuidString, isDirectory: true)
            .appendingPathComponent(SubtitleLearningArtifactStore.payloadFileName)
        try Data("policx".utf8).write(to: payloadURL, options: [.atomic])
        #expect(store.evaluate(item.artifactID) == .digestMismatch)
        #expect(store.activeArtifact == nil)
    }

    @Test func removeActiveFallsBackToPreviousAndClearsRollbackPointer() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        let firstPayload = Data("first".utf8)
        let secondPayload = Data("second".utf8)
        let first = descriptor(payload: firstPayload)
        let second = descriptor(payload: secondPayload)
        defer { try? store.reset() }
        try store.activate(descriptor: first, payload: firstPayload)
        try store.activate(descriptor: second, payload: secondPayload)

        try store.remove(second.artifactID)
        #expect(store.activeArtifact == first)
        #expect(store.previousArtifact == nil)
        #expect(store.evaluate(second.artifactID) == .missing)
    }

    @Test func resetDeletesOnlyManagedNamespaceAndExactLegacyAllowlist() throws {
        let root = temporaryRoot()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = SubtitleLearningArtifactStore(rootURL: root)
        let allowed = root.appendingPathComponent(
            SubtitleLearningArtifactStore.legacyFileRelativePaths[0]
        )
        let unrelated = root.appendingPathComponent("keep-me.json")
        try Data("legacy".utf8).write(to: allowed)
        try Data("keep".utf8).write(to: unrelated)
        let payload = Data("policy".utf8)
        let item = descriptor(payload: payload)
        try store.activate(descriptor: item, payload: payload)

        try store.reset()
        #expect(!FileManager.default.fileExists(atPath: allowed.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
        #expect(!FileManager.default.fileExists(atPath: store.managedDirectoryURL.path))
    }

    @Test func differentLanguageAndKindArtifactsRemainActiveTogether() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        defer { try? store.reset() }
        let boundaryPayload = Data("boundary".utf8)
        let llmPayload = Data("llm".utf8)
        let boundary = descriptor(
            payload: boundaryPayload,
            kind: .boundaryTimingModel
        )
        let llm = SubtitleLearningArtifactDescriptor(
            datasetID: UUID(),
            language: "eng",
            kind: .llmAdapter,
            sourceRevision: 8,
            byteCount: Int64(llmPayload.count),
            sha256: SHA256.hash(data: llmPayload).map { String(format: "%02x", $0) }.joined(),
            createdAtMillis: 2
        )

        try store.activate(descriptor: boundary, payload: boundaryPayload)
        try store.activate(descriptor: llm, payload: llmPayload)
        #expect(store.activeArtifact(for: "kor", kind: .boundaryTimingModel) == boundary)
        #expect(store.activeArtifact(for: "eng", kind: .llmAdapter) == llm)
        #expect(store.activeArtifacts.count == 2)
        #expect(store.validatedPayload(for: "kor", kind: .boundaryTimingModel) == boundaryPayload)
        #expect(store.validatedPayload(for: "eng", kind: .llmAdapter) == llmPayload)
    }

    @Test func envelopeActivationPersistsValidatedTrustReceiptAlongsidePayload() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        defer { try? store.reset() }
        let payload = Data("boundary".utf8)
        let item = descriptor(payload: payload, kind: .boundaryTimingModel)
        let receipt = trustReceipt(payload: payload, kind: item.kind)
        let envelope = SubtitleLearningArtifactImportEnvelope(
            descriptor: item,
            payload: payload,
            trustReceipt: receipt
        )

        try store.activate(envelope)
        #expect(store.validatedTrustReceipt(for: item) == receipt)
        #expect(store.validatedTrustReceipt(for: "kor", kind: .boundaryTimingModel) == receipt)
        #expect(store.validatedPayload(for: "kor", kind: .boundaryTimingModel) == payload)

        let receiptURL = store.managedDirectoryURL
            .appendingPathComponent("versions", isDirectory: true)
            .appendingPathComponent(item.artifactID.uuidString, isDirectory: true)
            .appendingPathComponent(SubtitleLearningArtifactStore.trustReceiptFileName)
        try Data("{}".utf8).write(to: receiptURL, options: [.atomic])
        #expect(store.validatedTrustReceipt(for: item) == nil)
        #expect(store.evaluate(item.artifactID) == .invalidManifest)
    }

    @Test func legacyPayloadActivationLeavesTrustReceiptAbsentForDevelopmentCompatibility() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        defer { try? store.reset() }
        let payload = Data("legacy".utf8)
        let item = descriptor(payload: payload, kind: .boundaryTimingModel)

        try store.activate(descriptor: item, payload: payload)
        #expect(store.validatedTrustReceipt(for: item) == nil)
        #expect(store.evaluate(item.artifactID) == .valid(item))
    }

    @Test func rollbackIsScopedToOneLanguageAndKind() throws {
        let root = temporaryRoot()
        let store = SubtitleLearningArtifactStore(rootURL: root)
        defer { try? store.reset() }
        let firstPayload = Data("first-boundary".utf8)
        let secondPayload = Data("second-boundary".utf8)
        let first = descriptor(payload: firstPayload, kind: .boundaryTimingModel)
        let second = descriptor(payload: secondPayload, kind: .boundaryTimingModel)
        let otherPayload = Data("llm".utf8)
        let other = SubtitleLearningArtifactDescriptor(
            datasetID: UUID(),
            language: "eng",
            kind: .llmAdapter,
            sourceRevision: 8,
            byteCount: Int64(otherPayload.count),
            sha256: SHA256.hash(data: otherPayload).map { String(format: "%02x", $0) }.joined(),
            createdAtMillis: 3
        )
        try store.activate(descriptor: first, payload: firstPayload)
        try store.activate(descriptor: other, payload: otherPayload)
        try store.activate(descriptor: second, payload: secondPayload)
        _ = try store.rollback(language: "kor", kind: .boundaryTimingModel)
        #expect(store.activeArtifact(for: "kor", kind: .boundaryTimingModel) == first)
        #expect(store.activeArtifact(for: "eng", kind: .llmAdapter) == other)
    }
}
