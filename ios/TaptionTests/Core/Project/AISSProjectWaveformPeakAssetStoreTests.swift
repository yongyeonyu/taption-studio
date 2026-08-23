import CryptoKit
import Foundation
import Testing
@testable import Taption

/// rev430 atomic D: the project-bundled canonical waveform asset. Save stages,
/// verifies, and commits; restore fails closed on any manifest / hash /
/// generation / source mismatch, missing, or corrupt payload.
struct AISSProjectWaveformPeakAssetStoreTests {
    private func makeProjectURL() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-peak-asset-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Sample.fcpxml")
    }

    @Test func assetURLsLiveInsideTheProjectAssetsDirectory() {
        let projectURL = URL(fileURLWithPath: "/tmp/Sample.fcpxml")
        let assetsDir = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        #expect(AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL)
            == assetsDir.appendingPathComponent("waveform-peaks.tpwpeak"))
        #expect(AISSProjectWaveformPeakAssetStore.manifestURL(projectURL: projectURL)
            == assetsDir.appendingPathComponent("waveform-peaks.manifest.json"))
    }

    @Test func validPeaksRoundTripAndManifestRecordsIdentityFields() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        let peaks: [Float] = [0.1, 0.4, 0.8, 0.2, 0.95]
        let fingerprint = "timeline_pts_v2|file|/tmp/movie.mov|1234|1600000000"
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: peaks, duration: 5, canonicalMediaFingerprint: fingerprint, projectURL: projectURL
        ))

        // Manifest records role / schema / generation / byteSize / sha256 /
        // canonical media fingerprint / peakCount.
        let manifestData = try Data(
            contentsOf: AISSProjectWaveformPeakAssetStore.manifestURL(projectURL: projectURL)
        )
        let manifest = try JSONDecoder().decode(
            AISSProjectWaveformPeakAssetStore.Manifest.self, from: manifestData
        )
        #expect(manifest.schema == AISSProjectWaveformPeakAssetStore.schema)
        #expect(manifest.role == AISSProjectWaveformPeakAssetStore.role)
        #expect(manifest.saveGeneration == AISSProjectWaveformPeakAssetStore.saveGeneration)
        #expect(manifest.compression == AISSProjectCacheCompression.gzip)
        #expect(manifest.canonicalMediaFingerprint == fingerprint)
        #expect(manifest.peakCount == peaks.count)
        let payload = try Data(contentsOf: AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL))
        #expect(payload.prefix(2) == Data([0x1f, 0x8b]))
        #expect(manifest.byteSize == payload.count)
        #expect(manifest.sha256 == SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined())

        // Restore under the same identity returns the peaks.
        let outcome = AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL, expectedFingerprint: fingerprint
        )
        #expect(outcome == .restored(WaveformPeakResult(waveform: peaks, duration: 5)))
    }

    @Test func restoreFailsClosedWhenNoBundlePresent() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        #expect(AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL, expectedFingerprint: "any"
        ) == .miss(reason: "manifest_missing"))
    }

    @Test func restoreFailsClosedOnSourceFingerprintMismatch() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.2, 0.6], duration: 2, canonicalMediaFingerprint: "identity-A", projectURL: projectURL
        ))
        // A media change (different fingerprint) fails closed rather than
        // restoring the wrong source's waveform.
        #expect(AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL, expectedFingerprint: "identity-B"
        ) == .miss(reason: "source_mismatch"))
    }

    @Test func restoreFailsClosedOnGenerationMismatch() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fingerprint = "identity-gen"
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.3, 0.7], duration: 2, canonicalMediaFingerprint: fingerprint, projectURL: projectURL
        ))

        // Rewrite the manifest with a future save generation (a legacy asset from
        // a bumped format) — restore must reject it.
        let manifestURL = AISSProjectWaveformPeakAssetStore.manifestURL(projectURL: projectURL)
        var manifest = try JSONDecoder().decode(
            AISSProjectWaveformPeakAssetStore.Manifest.self, from: Data(contentsOf: manifestURL)
        )
        manifest = AISSProjectWaveformPeakAssetStore.Manifest(
            schema: manifest.schema,
            role: manifest.role,
            saveGeneration: manifest.saveGeneration + 1,
            byteSize: manifest.byteSize,
            sha256: manifest.sha256,
            compression: manifest.compression,
            canonicalMediaFingerprint: manifest.canonicalMediaFingerprint,
            peakCount: manifest.peakCount,
            duration: manifest.duration
        )
        try JSONEncoder().encode(manifest).write(to: manifestURL, options: .atomic)

        #expect(AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL, expectedFingerprint: fingerprint
        ) == .miss(reason: "generation_mismatch"))
    }

    @Test func restoreAcceptsLegacyUncompressedGenerationOneAsset() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fingerprint = "legacy-identity"
        let peaks: [Float] = [0.1, 0.2, 0.3]
        let payload = try #require(WaveformPeakBinaryCodec.encode(
            WaveformPeakResult(waveform: peaks, duration: 3),
            key: fingerprint,
            schema: AISSProjectWaveformPeakAssetStore.schema,
            maximumPeakCount: AISSProjectWaveformPeakAssetStore.maximumPeakCount
        ))
        let assetURL = AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL)
        try FileManager.default.createDirectory(
            at: assetURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try payload.write(to: assetURL)
        let manifest = AISSProjectWaveformPeakAssetStore.Manifest(
            schema: AISSProjectWaveformPeakAssetStore.schema,
            role: AISSProjectWaveformPeakAssetStore.role,
            saveGeneration: AISSProjectWaveformPeakAssetStore.legacySaveGeneration,
            byteSize: payload.count,
            sha256: SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined(),
            compression: nil,
            canonicalMediaFingerprint: fingerprint,
            peakCount: peaks.count,
            duration: 3
        )
        try JSONEncoder().encode(manifest).write(
            to: AISSProjectWaveformPeakAssetStore.manifestURL(projectURL: projectURL)
        )

        #expect(AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            expectedFingerprint: fingerprint
        ) == .restored(WaveformPeakResult(waveform: peaks, duration: 3)))
        let migratedManifest = try JSONDecoder().decode(
            AISSProjectWaveformPeakAssetStore.Manifest.self,
            from: Data(contentsOf: AISSProjectWaveformPeakAssetStore.manifestURL(
                projectURL: projectURL
            ))
        )
        #expect(migratedManifest.saveGeneration == AISSProjectWaveformPeakAssetStore.saveGeneration)
        #expect(migratedManifest.compression == AISSProjectCacheCompression.gzip)
        #expect(AISSProjectCacheCompression.isGzipFile(assetURL))
    }

    @Test func restoreFailsClosedOnCorruptPayloadHashMismatch() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fingerprint = "identity-hash"
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.4, 0.5, 0.6], duration: 3, canonicalMediaFingerprint: fingerprint, projectURL: projectURL
        ))

        // Tamper the payload without updating the manifest — byteSize / SHA-256
        // no longer match, so restore must fail closed.
        let assetURL = AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL)
        var payload = try Data(contentsOf: assetURL)
        payload.append(contentsOf: [0xFF, 0xFF])
        try payload.write(to: assetURL, options: .atomic)

        #expect(AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL, expectedFingerprint: fingerprint
        ) == .miss(reason: "hash_mismatch"))
    }

    @Test func saveFailsClosedForEmptyOrOverBoundWithoutWritingFiles() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }

        // Empty peaks, empty fingerprint, and over-bound counts all write nothing.
        #expect(!AISSProjectWaveformPeakAssetStore.save(
            peaks: [], duration: 2, canonicalMediaFingerprint: "id", projectURL: projectURL
        ))
        #expect(!AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.5], duration: 2, canonicalMediaFingerprint: "", projectURL: projectURL
        ))
        let overBound = [Float](repeating: 0.5, count: AISSProjectWaveformPeakAssetStore.maximumPeakCount + 1)
        #expect(!AISSProjectWaveformPeakAssetStore.save(
            peaks: overBound, duration: 2, canonicalMediaFingerprint: "id", projectURL: projectURL
        ))

        #expect(!FileManager.default.fileExists(
            atPath: AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL).path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: AISSProjectWaveformPeakAssetStore.manifestURL(projectURL: projectURL).path
        ))
    }

    @Test func saveLeavesNoTempStagingArtifacts() throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.1, 0.2, 0.3], duration: 3, canonicalMediaFingerprint: "id", projectURL: projectURL
        ))
        // Re-save (destination now exists → atomic replace path) must also leave
        // no `.tmp-` scratch files behind.
        #expect(AISSProjectWaveformPeakAssetStore.save(
            peaks: [0.4, 0.5, 0.6], duration: 3, canonicalMediaFingerprint: "id", projectURL: projectURL
        ))
        let assetsDir = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let entries = try FileManager.default.contentsOfDirectory(atPath: assetsDir.path)
        #expect(!entries.contains { $0.contains(".tmp-") })
        #expect(!entries.contains { $0.contains(".backup-") })
        #expect(entries.contains("waveform-peaks.tpwpeak"))
        #expect(entries.contains("waveform-peaks.manifest.json"))
    }

    @Test func concurrentSavesPublishOneCompletePayloadManifestPair() async throws {
        let projectURL = try makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let fingerprint = "concurrent-pair"
        let candidates = (1...8).map { ordinal in
            [Float](repeating: Float(ordinal) / 10, count: 64 + ordinal)
        }

        let results = await withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
            for peaks in candidates {
                group.addTask {
                    AISSProjectWaveformPeakAssetStore.save(
                        peaks: peaks,
                        duration: TimeInterval(peaks.count) / 10,
                        canonicalMediaFingerprint: fingerprint,
                        projectURL: projectURL
                    )
                }
            }
            var saved: [Bool] = []
            for await result in group {
                saved.append(result)
            }
            return saved
        }
        #expect(results.allSatisfy { $0 })

        guard case .restored(let restored) = AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            expectedFingerprint: fingerprint
        ) else {
            Issue.record("expected one complete concurrent save")
            return
        }
        #expect(candidates.contains(restored.waveform))
        #expect(abs(restored.duration - TimeInterval(restored.waveform.count) / 10) < 0.0001)
    }
}
