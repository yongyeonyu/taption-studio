import Foundation
import Testing
@testable import Taption

struct AISSProjectVADAssetStoreTests {
    @Test func assetURLsLiveInsideTheProjectAssetsDirectory() {
        let projectURL = URL(fileURLWithPath: "/tmp/Sample.fcpxml")
        let assetsDir = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        #expect(AISSProjectVADAssetStore.assetURL(projectURL: projectURL)
            == assetsDir.appendingPathComponent("waveform-vad.tpwvad"))
        #expect(AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL)
            == assetsDir.appendingPathComponent("waveform-vad.key"))
    }

    @Test func saveAssetWithoutCacheEntryFailsWithoutWritingFiles() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vad-asset-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let projectURL = dir.appendingPathComponent("Empty.fcpxml")

        let saved = AISSProjectVADAssetStore.saveAsset(
            resolvedCacheKey: "no-such-cache-entry-\(UUID().uuidString)",
            projectURL: projectURL
        )

        #expect(saved == false)
        #expect(!FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.assetURL(projectURL: projectURL).path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL).path
        ))
    }

    @Test func restoreAssetWithoutSidecarOrWithCorruptPayloadFails() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vad-asset-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let projectURL = dir.appendingPathComponent("Corrupt.fcpxml")

        // No sidecar at all -> false.
        #expect(AISSProjectVADAssetStore.restoreAsset(projectURL: projectURL) == false)

        // Sidecar + corrupt payload -> import must validate (magic/schema/key)
        // and reject, leaving no cache entry behind.
        let assetsDir = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)
        let key = "corrupt-key-\(UUID().uuidString)"
        try Data(key.utf8).write(to: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL))
        try Data("NOTVAD00garbage".utf8).write(
            to: AISSProjectVADAssetStore.assetURL(projectURL: projectURL)
        )

        #expect(AISSProjectVADAssetStore.restoreAsset(projectURL: projectURL) == false)
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: key) == nil)
    }
}
