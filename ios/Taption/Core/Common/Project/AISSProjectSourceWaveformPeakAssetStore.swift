import CryptoKit
import Foundation
import TaptionFileSupportKit

/// Persists FULL-SOURCE waveform peaks as a project asset, one asset per media
/// source (the producer in the MLT producer/playlist model).
///
/// `AISSProjectWaveformPeakAssetStore` is timeline-domain: its payload is the
/// waveform of the *current cut list* and its fingerprint includes every clip's
/// in/out, so it can restore exactly one topology. This store is source-domain:
/// its payload is the peaks of one source across the source's WHOLE media
/// duration, keyed by the canonical source identity
/// (`NLEWaveformSourceIdentity` — Photos identity or canonical file identity,
/// never a cut list). Any timeline that references the source — including a
/// trailing extend into media the timeline has never shown before — can be
/// re-sliced from this asset in pure array work, which is what makes the
/// waveform stall (28.5 s composition re-decode per out-of-coverage edit,
/// device log 01.05.03/535) structurally impossible after the first fill.
///
/// Only fully-covered domains are persisted: a partial domain cannot answer for
/// uncovered media and the in-session store already carries partial coverage.
/// Restore is fail-closed exactly like the timeline asset: schema, role,
/// generation, byte size, SHA-256, source fingerprint, codec key and grid
/// consistency must all match or the caller keeps the extraction path.
///
/// Layout inside the project's derived cache directory (`FinalierProjectPaths.derivedDirectory`,
/// regenerable, outside the package; digest = `fingerprintDigest(sourceKey)`):
/// - `waveform-source-peaks-<digest>.tpwpeak` — `TPWFPEAK2` codec payload whose
///   header key is the full source identity, so the payload self-validates
///   independent of the manifest.
/// - `waveform-source-peaks-<digest>.manifest.json` — role, schema, save
///   generation, byte size, SHA-256, source fingerprint, grid rate, peak count
///   and duration. Save stages a temp file, verifies readback (size + hash +
///   decode), commits the payload first and the manifest last, rolling back on
///   any failure.
nonisolated enum AISSProjectSourceWaveformPeakAssetStore {
    private static let accessLock = NSRecursiveLock()
    static let assetFilenamePrefix = "waveform-source-peaks-"
    static let role = "full_source_waveform_peaks"
    static let schema = "taption.project.waveform_source_peaks.v1"

    /// Format generation. Bumping it fails closed against every asset written
    /// by an earlier generation without needing a schema change.
    static let legacySaveGeneration = 1
    static let saveGeneration = 2

    /// Same bound as the timeline asset: a 30-minute source at 96 points/second
    /// is ~172,800 peaks, with headroom for multi-hour media.
    static let maximumPeakCount = AISSProjectWaveformPeakAssetStore.maximumPeakCount

    struct Manifest: Codable, Equatable {
        let schema: String
        let role: String
        let saveGeneration: Int
        let byteSize: Int
        let sha256: String
        let compression: String?
        let sourceFingerprint: String
        let pointsPerSecond: Int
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
            case sourceFingerprint = "source_fingerprint"
            case pointsPerSecond = "points_per_second"
            case peakCount = "peak_count"
        }
    }

    enum RestoreOutcome: Equatable {
        case restored(NLEWaveformSourcePeakDomain)
        case miss(reason: String)
    }

    static func assetURL(projectURL: URL, sourceKey: String) -> URL {
        FinalierProjectPaths.derivedDirectory(for: projectURL)
            .appendingPathComponent(assetFilename(sourceKey: sourceKey))
    }

    static func manifestURL(projectURL: URL, sourceKey: String) -> URL {
        FinalierProjectPaths.derivedDirectory(for: projectURL)
            .appendingPathComponent(manifestFilename(sourceKey: sourceKey))
    }

    static func assetFilename(sourceKey: String) -> String {
        "\(assetFilenamePrefix)\(AISSProjectWaveformPeakAssetStore.fingerprintDigest(sourceKey)).tpwpeak"
    }

    static func manifestFilename(sourceKey: String) -> String {
        "\(assetFilenamePrefix)\(AISSProjectWaveformPeakAssetStore.fingerprintDigest(sourceKey)).manifest.json"
    }

    /// Exports a FULLY covered source domain into the project assets keyed by
    /// the canonical source identity. Returns `false` (writing nothing durable)
    /// for a partial domain, an empty key, an out-of-bounds peak count, or any
    /// staged-write verification failure.
    @discardableResult
    static func save(
        domain: NLEWaveformSourcePeakDomain,
        sourceKey: String,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard domain.isFullyCovered,
              !sourceKey.isEmpty,
              let payload = WaveformPeakBinaryCodec.encode(
                  WaveformPeakResult(waveform: domain.peaks, duration: domain.duration),
                  key: sourceKey,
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
            sourceFingerprint: sourceKey,
            pointsPerSecond: domain.pointsPerSecond,
            peakCount: domain.peaks.count,
            duration: domain.duration
        )
        guard let manifestData = try? sortedJSONEncoder.encode(manifest) else {
            return false
        }

        let assetURL = assetURL(projectURL: projectURL, sourceKey: sourceKey)
        let manifestURL = manifestURL(projectURL: projectURL, sourceKey: sourceKey)
        let directory = assetURL.deletingLastPathComponent()
        let token = UUID().uuidString
        let assetTempURL = directory
            .appendingPathComponent("\(assetURL.lastPathComponent).tmp-\(token)")
        let manifestTempURL = directory
            .appendingPathComponent("\(manifestURL.lastPathComponent).tmp-\(token)")
        let assetBackupURL = directory
            .appendingPathComponent("\(assetURL.lastPathComponent).backup-\(token)")
        let manifestBackupURL = directory
            .appendingPathComponent("\(manifestURL.lastPathComponent).backup-\(token)")
        defer {
            for url in [assetTempURL, manifestTempURL, assetBackupURL, manifestBackupURL] {
                try? fileManager.removeItem(at: url)
            }
        }

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            // Temp stage → readback + size + hash + decode verify BEFORE the
            // live asset is touched, so a partial write can never replace a
            // good asset.
            try storedPayload.write(to: assetTempURL)
            let readback = try Data(contentsOf: assetTempURL)
            guard readback.count == storedPayload.count,
                  hexDigest(readback) == sha,
                  let decodedPayload = AISSProjectCacheCompression.decodedPayload(
                    readback,
                    compression: AISSProjectCacheCompression.gzip,
                    maximumOutputByteCount:
                        AISSProjectWaveformPeakAssetStore.maximumDecodedPayloadByteCount
                  ),
                  WaveformPeakBinaryCodec.decode(
                      decodedPayload,
                      expectedKey: sourceKey,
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
                try atomicallyReplace(
                    at: manifestURL,
                    with: manifestTempURL,
                    fileManager: fileManager
                )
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

    /// Reads the bundled full-source peaks for `sourceKey`, failing closed on a
    /// missing, corrupt, or mismatched (manifest / hash / generation / source /
    /// grid) asset. A restored domain is always fully covered by construction.
    static func restore(
        projectURL: URL,
        sourceKey: String,
        fileManager: FileManager = .default
    ) -> RestoreOutcome {
        accessLock.lock()
        defer { accessLock.unlock() }
        guard !sourceKey.isEmpty else {
            return .miss(reason: "source_identity_missing")
        }
        let manifestURL = manifestURL(projectURL: projectURL, sourceKey: sourceKey)
        let assetURL = assetURL(projectURL: projectURL, sourceKey: sourceKey)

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
        guard manifest.sourceFingerprint == sourceKey else {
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
            maximumOutputByteCount:
                AISSProjectWaveformPeakAssetStore.maximumDecodedPayloadByteCount
        ), let result = WaveformPeakBinaryCodec.decode(
            decodedPayload,
            expectedKey: sourceKey,
            schema: schema,
            maximumPeakCount: maximumPeakCount
        ) else {
            return .miss(reason: "payload_corrupt")
        }
        // The manifest's grid must describe the decoded peaks: the declared
        // rate has to be recoverable from the payload itself, exactly like
        // the assembly recovers it from a live extraction.
        guard manifest.peakCount == result.waveform.count,
              manifest.pointsPerSecond > 0,
              NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                  peakCount: result.waveform.count,
                  duration: result.duration
              ) == manifest.pointsPerSecond
        else {
            return .miss(reason: "grid_mismatch")
        }
        guard let domain = NLEWaveformSourcePeakDomain(
            pointsPerSecond: manifest.pointsPerSecond,
            duration: result.duration,
            peaks: result.waveform
        ) else {
            return .miss(reason: "domain_invalid")
        }
        if manifest.saveGeneration == legacySaveGeneration {
            _ = save(
                domain: domain,
                sourceKey: sourceKey,
                projectURL: projectURL,
                fileManager: fileManager
            )
        }
        return .restored(domain)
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
