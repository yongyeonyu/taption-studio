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
}
