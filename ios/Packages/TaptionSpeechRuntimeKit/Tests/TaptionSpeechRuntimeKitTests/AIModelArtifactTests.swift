import Foundation
import Testing
@testable import TaptionSpeechRuntimeKit

struct AIModelArtifactTests {
    @Test func catalogContainsTheTwoApprovedQwenModels() throws {
        #expect(AIModelID.recommended == .qwen3_1_7b_4bit)
        #expect(AIModelCatalogStore.selectableDescriptors.map(\.id) == AIModelID.allCases)

        let small = try #require(
            AIModelCatalogStore.descriptor(for: .qwen3_1_7b_4bit)
        )
        #expect(small.modelRepository == "mlx-community/Qwen3-1.7B-4bit")
        #expect(small.revision == "3b1b1768f8f8cf8351c712464f906e86c2b8269e")
        #expect(small.expectedByteCount == 982_341_391)
        #expect(small.modelLicense == "Apache-2.0")
        #expect(small.codeLicense == "MIT")
        #expect(small.requiresAttributionNotice)
        #expect(small.hasPinnedArtifactManifest)

        let large = try #require(
            AIModelCatalogStore.descriptor(for: .qwen3_4b_4bit)
        )
        #expect(large.modelRepository == "mlx-community/Qwen3-4B-4bit")
        #expect(large.revision == "4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25")
        #expect(large.expectedByteCount == 2_277_297_903)
        #expect(large.modelLicense == "Apache-2.0")
        #expect(large.hasPinnedArtifactManifest)
    }

    @Test func manifestsContainOnlyMLXRequiredFilesAndPinnedURLs() throws {
        for id in AIModelID.allCases {
            let manifest = try #require(AIModelCatalogStore.manifest(for: id))
            #expect(manifest.entries.count == 8)
            #expect(manifest.entriesAreWellFormed)
            #expect(manifest.manifestDigestIsIntact)
            #expect(manifest.entries.contains { $0.relativePath == "model.safetensors" })
            #expect(manifest.entries.contains { $0.relativePath == "tokenizer.json" })
            #expect(!manifest.entries.contains { $0.relativePath == "merges.txt" })
            #expect(!manifest.entries.contains { $0.relativePath == "README.md" })

            for entry in manifest.entries {
                let url = try #require(manifest.downloadURL(for: entry))
                #expect(url.absoluteString.contains("/resolve/\(manifest.revision)/"))
                #expect(!url.absoluteString.contains("/resolve/main/"))
                #expect(url.scheme == "https")
                #expect(url.host == "huggingface.co")
            }
        }
    }

    @Test func manifestDigestDetectsAChangedSizeOrDigest() throws {
        let manifest = try #require(
            AIModelCatalogStore.manifest(for: .qwen3_1_7b_4bit)
        )
        var entries = manifest.entries
        entries[0] = AIModelArtifactEntry(
            entries[0].relativePath,
            entries[0].byteCount + 1,
            entries[0].sha256
        )
        let tampered = AIModelArtifactManifest(
            repository: manifest.repository,
            revision: manifest.revision,
            entries: entries,
            manifestDigest: manifest.manifestDigest
        )
        #expect(!tampered.manifestDigestIsIntact)
        #expect(
            AIModelArtifactVerifier.verify(
                manifest: tampered,
                installedAt: URL(fileURLWithPath: "/nonexistent")
            ) == .manifestTampered
        )
    }

    @Test func resourcePolicyAddsHeadroomAndUnknownCapacityProceeds() throws {
        let manifest = try #require(
            AIModelCatalogStore.manifest(for: .qwen3_1_7b_4bit)
        )
        #expect(
            AIResourcePolicy.requiredByteCount(for: manifest)
                == Int64(982_341_391 + 256 * 1024 * 1024)
        )
        #expect(
            AIResourcePolicy.downloadSpaceShortfallBytes(
                for: manifest,
                availableByteCount: nil
            ) == nil
        )
        #expect(
            AIResourcePolicy.downloadSpaceShortfallBytes(
                for: manifest,
                availableByteCount: 0
            ) == Int64(982_341_391 + 256 * 1024 * 1024)
        )
        #expect(
            AIResourcePolicy.downloadSpaceShortfallBytes(
                for: manifest,
                availableByteCount: Int64.max
            ) == nil
        )
    }

    @Test func installerPublishesVerifiedDirectoryReadsItBackAndDeletesIt() async throws {
        let root = try Self.temporaryDirectory(named: "ai-installer")
        defer { try? FileManager.default.removeItem(at: root) }

        let payload = Data("Taption local model".utf8)
        let manifest = try Self.fixtureManifest(payload: payload, root: root)
        let progress = ProgressRecorder()
        let downloader: AIModelDownload = { url in
            let temporaryURL = root.appendingPathComponent("download-\(UUID().uuidString)")
            try payload.write(to: temporaryURL)
            return (
                temporaryURL,
                HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            )
        }

        let installURL = try await AIModelInstaller.install(
            .qwen3_1_7b_4bit,
            manifest: manifest,
            rootURL: root,
            availableByteCount: Int64.max,
            downloader: downloader,
            onProgress: { progress.append($0) }
        )
        #expect(AIModelInstaller.installState(
            for: .qwen3_1_7b_4bit,
            manifest: manifest,
            rootURL: root
        ) == .installed)
        #expect(progress.values.first == 0)
        #expect(progress.values.last == 1)
        #expect(try Data(contentsOf: installURL.appendingPathComponent("probe.bin")) == payload)
        #expect(
            AIModelArtifactVerifier.verify(manifest: manifest, installedAt: installURL) == .verified
        )

        var corrupted = payload
        corrupted[0] &+= 1
        try corrupted.write(to: installURL.appendingPathComponent("probe.bin"))
        #expect(AIModelInstaller.installState(
            for: .qwen3_1_7b_4bit,
            manifest: manifest,
            rootURL: root
        ) == .missing)
        #expect(AIModelInstaller.delete(.qwen3_1_7b_4bit, rootURL: root))
        #expect(AIModelInstaller.installState(
            for: .qwen3_1_7b_4bit,
            manifest: manifest,
            rootURL: root
        ) == .missing)
    }

    @Test func cancellationRemovesStagingAndDoesNotPublish() async throws {
        let root = try Self.temporaryDirectory(named: "ai-cancel")
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try Self.fixtureManifest(payload: Data("cancel".utf8), root: root)
        let downloader: AIModelDownload = { _ in throw CancellationError() }

        do {
            _ = try await AIModelInstaller.install(
                .qwen3_1_7b_4bit,
                manifest: manifest,
                rootURL: root,
                availableByteCount: Int64.max,
                downloader: downloader
            )
            Issue.record("Cancellation unexpectedly completed")
        } catch let error as AIModelInstallError {
            #expect(error == .cancelled)
        }

        #expect(AIModelInstaller.installState(
            for: .qwen3_1_7b_4bit,
            manifest: manifest,
            rootURL: root
        ) == .missing)
        let rootEntries = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil
        )
        #expect(!(rootEntries ?? []).contains { $0.lastPathComponent.hasPrefix(".staging-") })
    }

    @Test func failedReplacementLeavesPreviousCompleteGenerationReadable() async throws {
        let root = try Self.temporaryDirectory(named: "ai-replace")
        defer { try? FileManager.default.removeItem(at: root) }
        let oldPayload = Data("old generation".utf8)
        let oldManifest = try Self.fixtureManifest(payload: oldPayload, root: root)
        let workingDownloader: AIModelDownload = { url in
            let temporaryURL = root.appendingPathComponent("download-\(UUID().uuidString)")
            try oldPayload.write(to: temporaryURL)
            return (
                temporaryURL,
                HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            )
        }
        _ = try await AIModelInstaller.install(
            .qwen3_1_7b_4bit,
            manifest: oldManifest,
            rootURL: root,
            availableByteCount: Int64.max,
            downloader: workingDownloader
        )

        let failedDownloader: AIModelDownload = { _ in
            throw URLError(.networkConnectionLost)
        }
        do {
            _ = try await AIModelInstaller.install(
                .qwen3_1_7b_4bit,
                manifest: oldManifest,
                rootURL: root,
                availableByteCount: Int64.max,
                downloader: failedDownloader
            )
            Issue.record("Failed replacement unexpectedly completed")
        } catch let error as AIModelInstallError {
            #expect(error == .downloadFailed(path: "probe.bin"))
        }

        let installURL = AIModelInstaller.installDirectoryURL(
            for: .qwen3_1_7b_4bit,
            rootURL: root
        )
        #expect(AIModelArtifactVerifier.verify(
            manifest: oldManifest,
            installedAt: installURL
        ) == .verified)
        #expect(try Data(contentsOf: installURL.appendingPathComponent("probe.bin")) == oldPayload)
    }

    // REL1116ALL: a staging directory orphaned by a killed install is swept by
    // the next install of that model; other names are left alone.
    @Test func installStartSweepsOnlyThisModelsOrphanedStaging() async throws {
        let root = try Self.temporaryDirectory(named: "ai-sweep")
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try Self.fixtureManifest(payload: Data("sweep".utf8), root: root)
        let modelID = AIModelID.qwen3_1_7b_4bit
        let orphan = root.appendingPathComponent(
            ".staging-\(modelID.rawValue)-\(UUID().uuidString)",
            isDirectory: true
        )
        let unrelated = root.appendingPathComponent(
            ".staging-\(modelID.rawValue)-not-a-uuid",
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: orphan, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)
        let downloader: AIModelDownload = { _ in throw CancellationError() }

        _ = try? await AIModelInstaller.install(
            modelID,
            manifest: manifest,
            rootURL: root,
            availableByteCount: Int64.max,
            downloader: downloader
        )

        #expect(!FileManager.default.fileExists(atPath: orphan.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
    }

    private static func temporaryDirectory(named name: String) throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func fixtureManifest(payload: Data, root: URL) throws -> AIModelArtifactManifest {
        let probeURL = root.appendingPathComponent("fixture.bin")
        try payload.write(to: probeURL)
        let digest = try #require(AIModelArtifactVerifier.sha256(of: probeURL))
        let entries = [AIModelArtifactEntry("probe.bin", Int64(payload.count), digest)]
        return AIModelArtifactManifest(
            repository: "taption/test-model",
            revision: String(repeating: "a", count: 40),
            entries: entries,
            manifestDigest: AIModelArtifactManifest.digest(of: entries)
        )
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Double] = []

    var values: [Double] {
        lock.withLock { storage }
    }

    func append(_ value: Double) {
        lock.withLock { storage.append(value) }
    }
}
