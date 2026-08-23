import CryptoKit
import Foundation
import Testing
@testable import Taption

/// Fail-closed contract of the FULL-SOURCE waveform peaks project asset: only
/// fully covered producer domains are persisted, and any identity, hash,
/// generation, or grid mismatch on restore leaves the caller on extraction.
struct AISSProjectSourceWaveformPeakAssetStoreTests {
    private static let sourceKey = "photos|TEST-ASSET/L0/001|300|10000|30000"
    private static let otherSourceKey = "photos|OTHER-ASSET/L0/001|300|10000|30000"
    private static let pointsPerSecond = 100

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SourceWaveformPeakAssetStoreTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeDomain(
        peakCount: Int = 1_000,
        coveredRanges: [Range<Int>]? = nil
    ) throws -> NLEWaveformSourcePeakDomain {
        let peaks = (0..<peakCount).map { Float($0 % 100) / 99 }
        return try #require(
            NLEWaveformSourcePeakDomain(
                pointsPerSecond: Self.pointsPerSecond,
                duration: TimeInterval(peakCount) / TimeInterval(Self.pointsPerSecond),
                peaks: peaks,
                coveredRanges: coveredRanges ?? [0..<peakCount]
            )
        )
    }

    @Test func saveRoundTripRestoresFullyCoveredDomain() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let domain = try makeDomain()

        #expect(
            AISSProjectSourceWaveformPeakAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let storedPayload = try Data(contentsOf:
            AISSProjectSourceWaveformPeakAssetStore.assetURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            )
        )
        #expect(storedPayload.prefix(2) == Data([0x1f, 0x8b]))
        let rawPayload = try #require(WaveformPeakBinaryCodec.encode(
            WaveformPeakResult(waveform: domain.peaks, duration: domain.duration),
            key: Self.sourceKey,
            schema: AISSProjectSourceWaveformPeakAssetStore.schema,
            maximumPeakCount: AISSProjectSourceWaveformPeakAssetStore.maximumPeakCount
        ))
        #expect(storedPayload.count < rawPayload.count)
        let manifestData = try Data(contentsOf:
            AISSProjectSourceWaveformPeakAssetStore.manifestURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            )
        )
        let manifest = try JSONDecoder().decode(
            AISSProjectSourceWaveformPeakAssetStore.Manifest.self,
            from: manifestData
        )
        #expect(manifest.compression == AISSProjectCacheCompression.gzip)
        let outcome = AISSProjectSourceWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        guard case .restored(let restored) = outcome else {
            Issue.record("expected restored, got \(outcome)")
            return
        }
        #expect(restored == domain)
        #expect(restored.isFullyCovered)
    }

    @Test func saveRejectsPartialCoverageDomain() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let partial = try makeDomain(coveredRanges: [0..<500])

        #expect(
            !AISSProjectSourceWaveformPeakAssetStore.save(
                domain: partial,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "manifest_missing")
        )
    }

    @Test func restoreMigratesLegacyUncompressedGenerationOneAsset() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let domain = try makeDomain()
        let payload = try #require(WaveformPeakBinaryCodec.encode(
            WaveformPeakResult(waveform: domain.peaks, duration: domain.duration),
            key: Self.sourceKey,
            schema: AISSProjectSourceWaveformPeakAssetStore.schema,
            maximumPeakCount: AISSProjectSourceWaveformPeakAssetStore.maximumPeakCount
        ))
        let assetURL = AISSProjectSourceWaveformPeakAssetStore.assetURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        try FileManager.default.createDirectory(
            at: assetURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try payload.write(to: assetURL)
        let manifest = AISSProjectSourceWaveformPeakAssetStore.Manifest(
            schema: AISSProjectSourceWaveformPeakAssetStore.schema,
            role: AISSProjectSourceWaveformPeakAssetStore.role,
            saveGeneration: AISSProjectSourceWaveformPeakAssetStore.legacySaveGeneration,
            byteSize: payload.count,
            sha256: SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined(),
            compression: nil,
            sourceFingerprint: Self.sourceKey,
            pointsPerSecond: Self.pointsPerSecond,
            peakCount: domain.peaks.count,
            duration: domain.duration
        )
        let manifestURL = AISSProjectSourceWaveformPeakAssetStore.manifestURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        try JSONEncoder().encode(manifest).write(to: manifestURL)

        #expect(AISSProjectSourceWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        ) == .restored(domain))
        let migratedManifest = try JSONDecoder().decode(
            AISSProjectSourceWaveformPeakAssetStore.Manifest.self,
            from: Data(contentsOf: manifestURL)
        )
        #expect(
            migratedManifest.saveGeneration
                == AISSProjectSourceWaveformPeakAssetStore.saveGeneration
        )
        #expect(migratedManifest.compression == AISSProjectCacheCompression.gzip)
        #expect(AISSProjectCacheCompression.isGzipFile(assetURL))
    }

    @Test func restoreFailsClosedWhenAssetBelongsToAnotherSource() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let domain = try makeDomain()
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )

        // A different source never even finds the asset (digest-named files).
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                sourceKey: Self.otherSourceKey
            ) == .miss(reason: "manifest_missing")
        )

        // Even if another source's files are renamed into this identity's
        // slots, the manifest fingerprint check fails closed.
        let fileManager = FileManager.default
        try fileManager.moveItem(
            at: AISSProjectSourceWaveformPeakAssetStore.assetURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ),
            to: AISSProjectSourceWaveformPeakAssetStore.assetURL(
                projectURL: projectURL,
                sourceKey: Self.otherSourceKey
            )
        )
        try fileManager.moveItem(
            at: AISSProjectSourceWaveformPeakAssetStore.manifestURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ),
            to: AISSProjectSourceWaveformPeakAssetStore.manifestURL(
                projectURL: projectURL,
                sourceKey: Self.otherSourceKey
            )
        )
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                sourceKey: Self.otherSourceKey
            ) == .miss(reason: "source_mismatch")
        )
    }

    @Test func restoreFailsClosedOnTamperedPayload() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let domain = try makeDomain()
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )

        let assetURL = AISSProjectSourceWaveformPeakAssetStore.assetURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        var payload = try Data(contentsOf: assetURL)
        payload[payload.count - 1] ^= 0xFF
        try payload.write(to: assetURL)

        #expect(
            AISSProjectSourceWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "hash_mismatch")
        )
    }

    @Test func restoreFailsClosedOnGenerationMismatch() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let domain = try makeDomain()
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )

        let manifestURL = AISSProjectSourceWaveformPeakAssetStore.manifestURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        var manifest = try #require(
            try? JSONSerialization.jsonObject(
                with: Data(contentsOf: manifestURL)
            ) as? [String: Any]
        )
        manifest["save_generation"] = AISSProjectSourceWaveformPeakAssetStore.saveGeneration + 1
        try JSONSerialization.data(withJSONObject: manifest).write(to: manifestURL)

        #expect(
            AISSProjectSourceWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "generation_mismatch")
        )
    }

    @Test func restoreFailsClosedOnGridMismatch() throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let domain = try makeDomain()
        #expect(
            AISSProjectSourceWaveformPeakAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )

        let manifestURL = AISSProjectSourceWaveformPeakAssetStore.manifestURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        var manifest = try #require(
            try? JSONSerialization.jsonObject(
                with: Data(contentsOf: manifestURL)
            ) as? [String: Any]
        )
        // Declare a grid the payload cannot possibly describe.
        manifest["points_per_second"] = Self.pointsPerSecond * 2
        try JSONSerialization.data(withJSONObject: manifest).write(to: manifestURL)

        #expect(
            AISSProjectSourceWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "grid_mismatch")
        )
    }

    @Test func concurrentSavesPublishOneCompleteSourcePair() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let projectURL = root.appendingPathComponent("Project.fcpxml")
        let candidates = try (10...17).map { try makeDomain(peakCount: $0 * 100) }

        let results = await withTaskGroup(of: Bool.self, returning: [Bool].self) { group in
            for domain in candidates {
                group.addTask {
                    AISSProjectSourceWaveformPeakAssetStore.save(
                        domain: domain,
                        sourceKey: Self.sourceKey,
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

        guard case .restored(let restored) = AISSProjectSourceWaveformPeakAssetStore.restore(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        ) else {
            Issue.record("expected one complete concurrent source save")
            return
        }
        #expect(candidates.contains(restored))
    }
}
