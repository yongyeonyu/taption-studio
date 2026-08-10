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

    @Test func validCacheEntryRoundTripsThroughProjectAssets() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vad-asset-test-\(UUID().uuidString)")
        let projectURL = dir.appendingPathComponent("RoundTrip.fcpxml")
        let key = "valid-key-\(UUID().uuidString)"
        let expected = AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(
                waveform: [0.1, 0.4, 0.8],
                duration: 3
            ),
            speech: AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 0.5, end: 2.25)],
                duration: 3,
                detectorLabel: "test-detector",
                detectorSource: "test-source",
                provenance: AudioSpeechRegionExtractor.provenance(
                    sensitivitySettings: .preset(level: 14),
                    noiseSuppressionEnabled: true,
                    fusionStrategy: .adaptiveHysteresisZCRV1,
                    sourceFPS: 30
                )
            )
        )
        defer {
            WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)
            try? FileManager.default.removeItem(at: dir)
        }
        WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)
        WaveformSpeechRegionCombinedDiskCache.store(expected, for: key)

        #expect(AISSProjectVADAssetStore.saveAsset(
            resolvedCacheKey: key,
            projectURL: projectURL
        ))
        #expect(
            try String(
                contentsOf: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL),
                encoding: .utf8
            ) == key
        )

        WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: key) == nil)
        #expect(AISSProjectVADAssetStore.restoreAsset(projectURL: projectURL))
        let restored = try #require(WaveformSpeechRegionCombinedDiskCache.load(for: key))
        #expect(restored.waveform == expected.waveform)
        #expect(restored.speech == expected.speech)
    }
}
