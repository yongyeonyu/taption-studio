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
        let storedPayload = try Data(
            contentsOf: AISSProjectVADAssetStore.assetURL(projectURL: projectURL)
        )
        #expect(storedPayload.prefix(2) == Data([0x1f, 0x8b]))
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

    @Test func restoreAcceptsLegacyUncompressedVADProjectAsset() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vad-asset-test-\(UUID().uuidString)")
        let projectURL = dir.appendingPathComponent("Legacy.fcpxml")
        let key = "legacy-key-\(UUID().uuidString)"
        let expected = AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(waveform: [0.2, 0.7], duration: 2),
            speech: AudioSpeechRegionExtractionResult(
                speechRanges: [WaveformSpeechRange(start: 0.25, end: 1.5)],
                duration: 2,
                detectorLabel: "legacy-detector",
                detectorSource: "legacy-source",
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
        let legacyPayload = try #require(
            WaveformSpeechRegionCombinedDiskCache.payloadForTesting(for: key)
        )
        WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)
        let assetURL = AISSProjectVADAssetStore.assetURL(projectURL: projectURL)
        try FileManager.default.createDirectory(
            at: assetURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try legacyPayload.write(to: assetURL)
        try Data(key.utf8).write(
            to: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL)
        )

        #expect(AISSProjectVADAssetStore.restoreAsset(projectURL: projectURL))
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: key)?.waveform == expected.waveform)
        #expect(AISSProjectCacheCompression.isGzipFile(assetURL))
    }

    @Test func concurrentSavesPublishOneCompleteVADKeyPayloadPair() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vad-asset-test-\(UUID().uuidString)")
        let projectURL = dir.appendingPathComponent("Concurrent.fcpxml")
        let keys = (0..<6).map { "concurrent-vad-\($0)-\(UUID().uuidString)" }
        func result(_ ordinal: Int) -> AudioWaveformSpeechExtractionResult {
            AudioWaveformSpeechExtractionResult(
                waveform: WaveformPeakResult(
                    waveform: [Float(ordinal) / 10, 0.5, 0.9],
                    duration: 3
                ),
                speech: AudioSpeechRegionExtractionResult(
                    speechRanges: [WaveformSpeechRange(
                        start: 0.25 + Double(ordinal) * 0.01,
                        end: 2.5
                    )],
                    duration: 3,
                    detectorLabel: "detector-\(ordinal)",
                    detectorSource: "test",
                    provenance: AudioSpeechRegionExtractor.provenance(
                        sensitivitySettings: .preset(level: 14),
                        noiseSuppressionEnabled: true,
                        fusionStrategy: .adaptiveHysteresisZCRV1,
                        sourceFPS: 30
                    )
                )
            )
        }
        let expectedByKey = Dictionary(uniqueKeysWithValues: keys.enumerated().map {
            ($0.element, result($0.offset))
        })
        defer {
            for key in keys {
                WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)
            }
            try? FileManager.default.removeItem(at: dir)
        }
        for (key, expected) in expectedByKey {
            WaveformSpeechRegionCombinedDiskCache.store(expected, for: key)
        }

        // These six saves must not come from a shared pool, and must not depend
        // on six process-wide cache entries surviving an unbounded window. Under
        // a full parallel lane this suite is starved for seconds, and the shared
        // VAD disk cache is pruned by other suites in the meantime, so every
        // export misses and each save returns false before it publishes
        // anything. Park one dedicated thread per key, and re-store the entry
        // immediately before its save so the export reads an entry that cannot
        // have been evicted in the gap.
        let collector = VADConcurrentSaveResultCollector()
        let group = DispatchGroup()
        for key in keys {
            group.enter()
            runOnParkedThread {
                defer { group.leave() }
                if let expected = expectedByKey[key] {
                    WaveformSpeechRegionCombinedDiskCache.store(expected, for: key)
                }
                collector.append(
                    AISSProjectVADAssetStore.saveAsset(
                        resolvedCacheKey: key,
                        projectURL: projectURL
                    )
                )
            }
        }
        group.wait()
        let saved = collector.results
        #expect(saved.count == keys.count)
        #expect(saved.allSatisfy { $0 })

        let publishedKey = try String(
            contentsOf: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL),
            encoding: .utf8
        )
        let expected = try #require(expectedByKey[publishedKey])
        for key in keys {
            WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: key)
        }
        #expect(AISSProjectVADAssetStore.restoreAsset(projectURL: projectURL))
        #expect(WaveformSpeechRegionCombinedDiskCache.load(for: publishedKey) == expected)
    }
}

private final class VADConcurrentSaveResultCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var storedResults: [Bool] = []

    var results: [Bool] {
        lock.withLock { storedResults }
    }

    func append(_ result: Bool) {
        lock.withLock { storedResults.append(result) }
    }
}
