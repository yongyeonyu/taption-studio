import Foundation
import Testing
@testable import Taption

struct DiarizationModelInfrastructureTests {
    // MARK: - Catalog gating

    @Test func catalogEntryIsPresentButUnprovisionedUntilMirrorIsSet() {
        let descriptor = DiarizationModelCatalog.descriptor(for: .fluidAudioCommunity1)
        #expect(descriptor != nil)
        #expect(descriptor?.engine == "FluidAudio")
        #expect(descriptor?.checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm)
        // Ships un-provisioned: runtime download refuses until the mirror/checksum are filled.
        #expect(DiarizationModelCatalog.runtimeDownloadIsSupported(for: .fluidAudioCommunity1) == false)
    }

    @Test func unprovisionedDownloadThrowsNotProvisioned() async {
        let descriptor = try! #require(DiarizationModelCatalog.descriptor(for: .fluidAudioCommunity1))
        let downloader = DiarizationModelDownloader(fetchArtifact: { _ in Data() })
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("diar-\(UUID().uuidString)", isDirectory: true)

        var threwNotProvisioned = false
        do {
            _ = try await downloader.download(descriptor, baseURL: base, installedAt: Date())
        } catch DiarizationModelDownloadError.notProvisioned {
            threwNotProvisioned = true
        } catch {
            threwNotProvisioned = false
        }
        #expect(threwNotProvisioned)
    }

    // MARK: - Download + verify + install against a local mirror

    private func makeMirror(
        artifacts: [String: Data]
    ) throws -> (root: URL, mirrorDir: URL, expectedChecksum: String, expectedBytes: Int) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("diar-\(UUID().uuidString)", isDirectory: true)
        let mirrorDir = root.appendingPathComponent("mirror", isDirectory: true)
        let refDir = root.appendingPathComponent("ref", isDirectory: true)
        for (path, data) in artifacts {
            for dir in [mirrorDir, refDir] {
                let fileURL = dir.appendingPathComponent(path)
                try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: fileURL)
            }
        }
        let checksum = try WhisperRecognitionModelChecksum.digest(for: refDir)
        let bytes = try WhisperRecognitionModelChecksum.byteCount(for: refDir)
        return (root, mirrorDir, checksum, bytes)
    }

    @Test func downloadFetchesVerifiesAndInstalls() async throws {
        let artifacts: [String: Data] = [
            "config.json": Data("{\"k\":1}".utf8),
            "weights/weight.bin": Data([0, 1, 2, 3, 4, 5])
        ]
        let mirror = try makeMirror(artifacts: artifacts)
        defer { try? FileManager.default.removeItem(at: mirror.root) }

        let descriptor = DiarizationModelDescriptor(
            id: .fluidAudioCommunity1,
            displayName: "Test",
            engine: "Test",
            mirrorBaseURLString: mirror.mirrorDir.absoluteString,
            artifactRelativePaths: Array(artifacts.keys),
            checksum: mirror.expectedChecksum,
            checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
            expectedByteCount: mirror.expectedBytes
        )
        #expect(descriptor.isRuntimeDownloadSupported)

        let installBase = mirror.root.appendingPathComponent("install", isDirectory: true)
        let downloader = DiarizationModelDownloader(fetchArtifact: { url in try Data(contentsOf: url) })
        let installedURL = try await downloader.download(descriptor, baseURL: installBase, installedAt: Date())

        #expect(DiarizationModelStorage.isCompleteModelDirectory(
            installedURL, descriptor: descriptor, fileManager: .default
        ))
        let info = DiarizationModelStorage.loadInstallInfo(forModelDirectory: installedURL)
        #expect(info?.checksum == mirror.expectedChecksum)
        #expect(info?.byteCount == mirror.expectedBytes)
        #expect(info?.modelID == .fluidAudioCommunity1)
    }

    @Test func integrityMismatchThrowsAndRemovesPartialInstall() async throws {
        let artifacts: [String: Data] = ["config.json": Data("{\"k\":1}".utf8)]
        let mirror = try makeMirror(artifacts: artifacts)
        defer { try? FileManager.default.removeItem(at: mirror.root) }

        let descriptor = DiarizationModelDescriptor(
            id: .fluidAudioCommunity1,
            displayName: "Test",
            engine: "Test",
            mirrorBaseURLString: mirror.mirrorDir.absoluteString,
            artifactRelativePaths: Array(artifacts.keys),
            checksum: String(repeating: "0", count: 64), // deliberately wrong
            checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
            expectedByteCount: mirror.expectedBytes
        )

        let installBase = mirror.root.appendingPathComponent("install", isDirectory: true)
        let downloader = DiarizationModelDownloader(fetchArtifact: { url in try Data(contentsOf: url) })

        var threwMismatch = false
        do {
            _ = try await downloader.download(descriptor, baseURL: installBase, installedAt: Date())
        } catch DiarizationModelDownloadError.integrityMismatch {
            threwMismatch = true
        } catch {
            threwMismatch = false
        }
        #expect(threwMismatch)
        let modelDir = DiarizationModelStorage.modelDirectoryURL(for: .fluidAudioCommunity1, baseURL: installBase)
        #expect(FileManager.default.fileExists(atPath: modelDir.path) == false)
    }
}
