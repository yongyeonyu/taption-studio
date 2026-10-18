import CryptoKit
import Foundation
import TaptionFileSupportKit

/// Shared bounded wrapper for rebuildable project-cache payloads. Canonical
/// project truth is deliberately not routed through this helper.
nonisolated enum AISSProjectCacheCompression {
    static let gzip = "gzip"

    static func compressedPayload(_ payload: Data) -> Data? {
        TaptionGzip.compressed(payload)
    }

    static func decodedPayload(
        _ storedPayload: Data,
        compression: String?,
        maximumOutputByteCount: Int
    ) -> Data? {
        guard maximumOutputByteCount >= 0 else { return nil }
        guard compression != nil else {
            return storedPayload.count <= maximumOutputByteCount
                ? storedPayload
                : nil
        }
        guard compression == gzip,
              storedPayload.count >= 18,
              storedPayload[storedPayload.startIndex] == 0x1f,
              storedPayload[storedPayload.startIndex + 1] == 0x8b,
              declaredGzipOutputByteCount(storedPayload) <= maximumOutputByteCount,
              let decoded = TaptionGzip.decompressed(storedPayload),
              decoded.count <= maximumOutputByteCount else {
            return nil
        }
        return decoded
    }

    static func isGzipFile(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let prefix = try? handle.read(upToCount: 2) else { return false }
        return prefix == Data([0x1f, 0x8b])
    }

    private static func declaredGzipOutputByteCount(_ data: Data) -> Int {
        let offset = data.endIndex - 4
        return Int(data[offset])
            | (Int(data[offset + 1]) << 8)
            | (Int(data[offset + 2]) << 16)
            | (Int(data[offset + 3]) << 24)
    }
}

/// Persists the canonical source waveform peaks as a project asset so reopening a
/// saved project restores the timeline waveform instantly instead of re-decoding
/// the source. This is the fix for the owner's reported "saved project open
/// latency" on long media: a 30-minute source produces roughly 172,800 peaks (30
/// minutes at up to 96 points/second), which used to exceed the global peak
/// cache's 96,000 bound and was therefore never persisted there — so every reopen
/// re-extracted from scratch. That bound is now
/// `WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount`; this store stays
/// the project-scoped copy that survives cache eviction and moves with the
/// project bundle.
///
/// The payload reuses the exact verified `TPWFPEAK2` binary codec
/// (`WaveformPeakBinaryCodec`) the disk cache uses — no separate format — but
/// carries the full canonical waveform (`maximumPeakCount` well above the display
/// cap). The waveform identity is the ORIGINAL media identity
/// (`canonicalMediaFingerprint`, `WaveformAsyncLoader.canonicalMediaCacheKey`): it
/// never includes the NLE cut list or a clip signature, so a pure split / reorder
/// / trim of a single source keeps the same identity and is not rekeyed.
///
/// Layout inside the project's derived cache directory (`FinalierProjectPaths.derivedDirectory`,
/// regenerable, outside the package):
/// - `waveform-peaks.tpwpeak` — the codec-encoded peaks. The header key is the
///   canonical media fingerprint, so the payload self-validates against the media
///   identity independent of the manifest.
/// - `waveform-peaks.manifest.json` — role, schema, save generation, byte size,
///   SHA-256, and the canonical media fingerprint. Any manifest / hash /
///   generation / source mismatch — or a missing or corrupt payload — fails
///   closed (`RestoreOutcome.miss`) and the caller re-extracts from the canonical
///   media. Save stages a temp file, reads it back, verifies size + hash +
///   decode, then commits the payload and (last) the manifest, rolling back on
///   any failure.
nonisolated enum AISSProjectWaveformPeakAssetStore {
    private static let accessLock = NSRecursiveLock()
    static let assetFilename = "waveform-peaks.tpwpeak"
    static let manifestFilename = "waveform-peaks.manifest.json"
    static let role = "canonical_source_waveform_peaks"
    static let schema = "taption.project.waveform_peaks.v1"

    /// Format generation. Bumping it fails closed against every asset written by
    /// an earlier generation (legacy fallback) without needing a schema change.
    static let legacySaveGeneration = 1
    static let saveGeneration = 2

    /// Holds the full canonical source waveform — 30 minutes at 96 points/second
    /// is ~172,800 peaks, with headroom for multi-hour media. One shared
    /// persistence bound with the global peak disk cache, so both layers have the
    /// same worst-case 4.0 MiB payload. Encode and decode fail closed above it.
    static let maximumPeakCount = WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
    static let maximumDecodedPayloadByteCount =
        maximumPeakCount * MemoryLayout<UInt32>.size + 64 * 1024

    struct Manifest: Codable, Equatable {
        let schema: String
        let role: String
        let saveGeneration: Int
        let byteSize: Int
        let sha256: String
        let compression: String?
        let canonicalMediaFingerprint: String
        let peakCount: Int
        let duration: TimeInterval

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case sha256
            case compression
            case duration
            case saveGeneration = "save_generation"
            case byteSize = "byte_size"
            case canonicalMediaFingerprint = "canonical_media_fingerprint"
            case peakCount = "peak_count"
        }
    }

    enum RestoreOutcome: Equatable {
        case restored(WaveformPeakResult)
        case miss(reason: String)
    }

    static func assetURL(projectURL: URL) -> URL {
        FinalierProjectPaths.derivedDirectory(for: projectURL)
            .appendingPathComponent(assetFilename)
    }

    static func manifestURL(projectURL: URL) -> URL {
        FinalierProjectPaths.derivedDirectory(for: projectURL)
            .appendingPathComponent(manifestFilename)
    }

    /// A short, non-reversible digest of an arbitrarily long fingerprint (file
    /// paths / composition keys can be huge), plus its length — logged instead of
    /// the raw key so the automation log stays compact and readable.
    static func fingerprintDigest(_ fingerprint: String) -> String {
        String(hexDigest(Data(fingerprint.utf8)).prefix(16))
    }

    /// Exports `peaks` into the project assets keyed by `canonicalMediaFingerprint`.
    /// Returns `false` (writing nothing durable) when the peaks are empty, exceed
    /// the bound, the fingerprint is empty, or the staged payload fails readback.
    @discardableResult
    static func save(
        peaks: [Float],
        duration: TimeInterval,
        canonicalMediaFingerprint: String,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard !canonicalMediaFingerprint.isEmpty,
              let payload = WaveformPeakBinaryCodec.encode(
                  WaveformPeakResult(waveform: peaks, duration: duration),
                  key: canonicalMediaFingerprint,
                  schema: schema,
                  maximumPeakCount: maximumPeakCount
              )
        else {
            return false
        }

        guard let storedPayload = AISSProjectCacheCompression.compressedPayload(payload) else {
            return false
        }
        let sha = hexDigest(storedPayload)
        let manifest = Manifest(
            schema: schema,
            role: role,
            saveGeneration: saveGeneration,
            byteSize: storedPayload.count,
            sha256: sha,
            compression: AISSProjectCacheCompression.gzip,
            canonicalMediaFingerprint: canonicalMediaFingerprint,
            peakCount: peaks.count,
            duration: duration
        )
        guard let manifestData = try? sortedJSONEncoder.encode(manifest) else {
            return false
        }

        let assetURL = assetURL(projectURL: projectURL)
        let manifestURL = manifestURL(projectURL: projectURL)
        let directory = assetURL.deletingLastPathComponent()
        let token = UUID().uuidString
        let assetTempURL = directory.appendingPathComponent("\(assetFilename).tmp-\(token)")
        let manifestTempURL = directory.appendingPathComponent("\(manifestFilename).tmp-\(token)")
        let assetBackupURL = directory.appendingPathComponent("\(assetFilename).backup-\(token)")
        let manifestBackupURL = directory.appendingPathComponent("\(manifestFilename).backup-\(token)")
        defer {
            for url in [assetTempURL, manifestTempURL, assetBackupURL, manifestBackupURL] {
                try? fileManager.removeItem(at: url)
            }
        }

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            // Temp stage → readback + size + hash + decode verify BEFORE the live
            // asset is touched, so a partial write can never replace a good asset.
            try storedPayload.write(to: assetTempURL)
            let readback = try Data(contentsOf: assetTempURL)
            guard readback.count == storedPayload.count,
                  hexDigest(readback) == sha,
                  let decodedPayload = AISSProjectCacheCompression.decodedPayload(
                    readback,
                    compression: AISSProjectCacheCompression.gzip,
                    maximumOutputByteCount: maximumDecodedPayloadByteCount
                  ),
                  WaveformPeakBinaryCodec.decode(
                      decodedPayload,
                      expectedKey: canonicalMediaFingerprint,
                      schema: schema,
                      maximumPeakCount: maximumPeakCount
                  ) != nil
            else {
                try? fileManager.removeItem(at: assetTempURL)
                return false
            }

            try manifestData.write(to: manifestTempURL)
            accessLock.lock()
            defer { accessLock.unlock() }
            let hadAsset = fileManager.fileExists(atPath: assetURL.path)
            let hadManifest = fileManager.fileExists(atPath: manifestURL.path)
            if hadAsset {
                try fileManager.copyItem(at: assetURL, to: assetBackupURL)
            }
            if hadManifest {
                try fileManager.copyItem(at: manifestURL, to: manifestBackupURL)
            }
            do {
                try atomicallyReplace(at: assetURL, with: assetTempURL, fileManager: fileManager)
                try atomicallyReplace(at: manifestURL, with: manifestTempURL, fileManager: fileManager)
            } catch {
                try? fileManager.removeItem(at: assetURL)
                try? fileManager.removeItem(at: manifestURL)
                if hadAsset {
                    try? fileManager.moveItem(at: assetBackupURL, to: assetURL)
                }
                if hadManifest {
                    try? fileManager.moveItem(at: manifestBackupURL, to: manifestURL)
                }
                return false
            }
            return true
        } catch {
            try? fileManager.removeItem(at: assetTempURL)
            try? fileManager.removeItem(at: manifestTempURL)
            return false
        }
    }

    /// Reads the bundled peaks, failing closed on a missing, corrupt, or
    /// mismatched (manifest / hash / generation / source) asset. `expectedFingerprint`
    /// is the current media's canonical identity — a media change since the save
    /// yields `.miss(reason: "source_mismatch")`.
    static func restore(
        projectURL: URL,
        expectedFingerprint: String,
        fileManager: FileManager = .default
    ) -> RestoreOutcome {
        accessLock.lock()
        defer { accessLock.unlock() }
        let manifestURL = manifestURL(projectURL: projectURL)
        let assetURL = assetURL(projectURL: projectURL)

        guard let manifestData = try? Data(contentsOf: manifestURL) else {
            return .miss(reason: "manifest_missing")
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return .miss(reason: "manifest_corrupt")
        }
        guard manifest.schema == schema, manifest.role == role else {
            return .miss(reason: "manifest_mismatch")
        }
        guard manifest.saveGeneration == legacySaveGeneration
                || manifest.saveGeneration == saveGeneration else {
            return .miss(reason: "generation_mismatch")
        }
        let expectedCompression: String? = manifest.saveGeneration == saveGeneration
            ? AISSProjectCacheCompression.gzip
            : nil
        guard manifest.compression == expectedCompression else {
            return .miss(reason: "compression_mismatch")
        }
        guard !expectedFingerprint.isEmpty,
              manifest.canonicalMediaFingerprint == expectedFingerprint else {
            return .miss(reason: "source_mismatch")
        }
        guard let payload = try? Data(contentsOf: assetURL) else {
            return .miss(reason: "payload_missing")
        }
        guard payload.count == manifest.byteSize, hexDigest(payload) == manifest.sha256 else {
            return .miss(reason: "hash_mismatch")
        }
        guard let decodedPayload = AISSProjectCacheCompression.decodedPayload(
            payload,
            compression: expectedCompression,
            maximumOutputByteCount: maximumDecodedPayloadByteCount
        ), let result = WaveformPeakBinaryCodec.decode(
            decodedPayload,
            expectedKey: expectedFingerprint,
            schema: schema,
            maximumPeakCount: maximumPeakCount
        ) else {
            return .miss(reason: "payload_corrupt")
        }
        if manifest.saveGeneration == legacySaveGeneration {
            _ = save(
                peaks: result.waveform,
                duration: result.duration,
                canonicalMediaFingerprint: expectedFingerprint,
                projectURL: projectURL,
                fileManager: fileManager
            )
        }
        return .restored(result)
    }

    private static func atomicallyReplace(
        at destinationURL: URL,
        with stagedURL: URL,
        fileManager: FileManager
    ) throws {
        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagedURL)
        } else {
            try fileManager.moveItem(at: stagedURL, to: destinationURL)
        }
    }

    private static func hexDigest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static var sortedJSONEncoder: JSONEncoder {
        TaptionJSONFileStore.makeEncoder(.prettySortedUnescaped)
    }
}
