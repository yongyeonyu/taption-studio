import CryptoKit
import Foundation
import TaptionFileSupportKit

/// Persists the raw source-caption layer and the user's revision overlay as
/// project assets, one pair per media source — the caption twin of
/// `AISSProjectSourceWaveformPeakAssetStore`.
///
/// The project stays a real FCPXML document plus a sidecar bundle. This store
/// owns two of the bundle's four sidecar roles:
/// - **source captions** — the whole-source raw caption track, in SOURCE frames,
///   with stable UUIDs and explicit recognition coverage;
/// - **revision overlay** — the user's edits, keyed by those UUIDs.
///
/// The stable UUIDs are the point. The canonical SRT persists no identity, so a
/// reopen can only re-pair captions by order or by frame range; carrying real
/// ids here is what lets a revision survive a reopen, a re-trim and a background
/// recognition pass that rewrites its neighbours.
///
/// One deliberate difference from the waveform asset store: **partial coverage
/// is persisted**. Peaks are only saved once a source is fully covered because a
/// partial peak array cannot answer for uncovered media anyway. Recognition is
/// incremental and expensive, so throwing away a half-finished pass on quit
/// would make the background fill restart from zero on every reopen.
///
/// Layout inside the app-private working set (`FinalierProjectPaths.workingDirectory`,
/// published as blobs of the next `.finalier` generation; digest = `fingerprintDigest(sourceKey)`):
/// - `source-subtitles-<digest>.json` + `.manifest.json`
/// - `source-subtitle-overlay-<digest>.json` + `.manifest.json`
///
/// Both save paths temp-stage, verify readback (size + SHA-256 + decode +
/// equality), commit the payload first and the manifest LAST, and roll back on
/// any failure — so a reader validating manifest → payload never sees a manifest
/// that outruns its payload. Restore is fail-closed on schema, role, generation,
/// byte size, hash, source fingerprint and grid.
nonisolated enum AISSProjectSourceSubtitleAssetStore {
    static let domainFilenamePrefix = "source-subtitles-"
    static let overlayFilenamePrefix = "source-subtitle-overlay-"
    static let domainRole = "full_source_subtitles"
    static let overlayRole = "source_subtitle_revisions"
    static let schema = "taption.project.source_subtitles.v1"

    /// Format generation. Bumping it fails closed against every asset written by
    /// an earlier generation without needing a schema change.
    static let saveGeneration = 1

    /// Bounds decode allocation. A 30-minute source carries ~1,000 captions;
    /// this leaves four orders of magnitude of headroom.
    static let maximumEntryCount = 500_000

    // MARK: - Payloads

    struct DomainPayload: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let saveGeneration: Int
        let sourceFingerprint: String
        let domain: NLESourceSubtitleDomain

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case domain
            case saveGeneration = "save_generation"
            case sourceFingerprint = "source_fingerprint"
        }
    }

    struct OverlayPayload: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let saveGeneration: Int
        let sourceFingerprint: String
        let overlay: NLESourceSubtitleOverlay

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case overlay
            case saveGeneration = "save_generation"
            case sourceFingerprint = "source_fingerprint"
        }
    }

    struct Manifest: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let saveGeneration: Int
        let byteSize: Int
        let sha256: String
        let sourceFingerprint: String
        /// Grid identity for the domain asset; `0` for the overlay asset, which
        /// carries no grid of its own.
        let mediaFrameCount: Int
        let fpsNumerator: Int
        let fpsDenominator: Int
        let entryCount: Int
        let recognizedRangeCount: Int

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case sha256
            case saveGeneration = "save_generation"
            case byteSize = "byte_size"
            case sourceFingerprint = "source_fingerprint"
            case mediaFrameCount = "media_frame_count"
            case fpsNumerator = "fps_numerator"
            case fpsDenominator = "fps_denominator"
            case entryCount = "entry_count"
            case recognizedRangeCount = "recognized_range_count"
        }
    }

    enum DomainRestoreOutcome: Equatable, Sendable {
        case restored(NLESourceSubtitleDomain)
        case miss(reason: String)
    }

    enum OverlayRestoreOutcome: Equatable, Sendable {
        case restored(NLESourceSubtitleOverlay)
        case miss(reason: String)
    }

    // MARK: - URLs

    static func domainURL(projectURL: URL, sourceKey: String) -> URL {
        assetsDirectoryURL(projectURL: projectURL)
            .appendingPathComponent("\(domainFilenamePrefix)\(digest(sourceKey)).json")
    }

    static func domainManifestURL(projectURL: URL, sourceKey: String) -> URL {
        assetsDirectoryURL(projectURL: projectURL)
            .appendingPathComponent("\(domainFilenamePrefix)\(digest(sourceKey)).manifest.json")
    }

    static func overlayURL(projectURL: URL, sourceKey: String) -> URL {
        assetsDirectoryURL(projectURL: projectURL)
            .appendingPathComponent("\(overlayFilenamePrefix)\(digest(sourceKey)).json")
    }

    static func overlayManifestURL(projectURL: URL, sourceKey: String) -> URL {
        assetsDirectoryURL(projectURL: projectURL)
            .appendingPathComponent("\(overlayFilenamePrefix)\(digest(sourceKey)).manifest.json")
    }

    static func assetsDirectoryURL(projectURL: URL) -> URL {
        FinalierProjectPaths.workingDirectory(for: projectURL)
    }

    static func digest(_ sourceKey: String) -> String {
        AISSProjectWaveformPeakAssetStore.fingerprintDigest(sourceKey)
    }

    /// FCPXML restores the media end on its frame grid. Resolve only that
    /// rounding difference, retaining the original caption/overlay fingerprint.
    /// Exact matches win; ambiguous or different media identities fail closed.
    static func matchingPhotoSourceKey(_ requested: String, among keys: Set<String>) -> String? {
        if keys.contains(requested) { return requested }
        let parts = requested.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 5, parts[0] == "photos", !parts[1].isEmpty,
              let frames = Int(parts[2]), frames > 0,
              let milliseconds = Double(parts[3]), milliseconds.isFinite, milliseconds > 0,
              let rate = Double(parts[4]), rate.isFinite, rate > 0 else { return nil }
        let fps = FrameClockSync.normalizeFPS(rate / 1_000)
        let gridEndMilliseconds = FrameClockSync.time(for: frames, fps: fps) * 1_000
        let gridMilliseconds = gridEndMilliseconds.rounded()
        let roundingAllowance = 500 / fps + 0.5
        guard abs(milliseconds - gridEndMilliseconds) <= roundingAllowance else { return nil }
        let matches = keys.filter { key in
            let other = key.split(separator: "|", omittingEmptySubsequences: false)
            guard other.count == 5, other[0] == parts[0], other[1] == parts[1],
                  other[2] == parts[2], other[4] == parts[4],
                  let otherMilliseconds = Double(other[3]), otherMilliseconds.isFinite,
                  abs(otherMilliseconds - gridEndMilliseconds) <= roundingAllowance else { return false }
            return milliseconds == gridMilliseconds || otherMilliseconds == gridMilliseconds
        }
        return matches.count == 1 ? matches.first : nil
    }

    /// Discover the existing fingerprint without changing files. The caller
    /// still validates its payload, hash, schema and grid through restoreDomain.
    static func restorationSourceKey(projectURL: URL, requested: String) -> String {
        let manager = FileManager.default
        if manager.fileExists(atPath: domainManifestURL(projectURL: projectURL, sourceKey: requested).path) {
            return requested
        }
        let properties: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let files = (try? manager.contentsOfDirectory(
            at: assetsDirectoryURL(projectURL: projectURL),
            includingPropertiesForKeys: Array(properties), options: [.skipsHiddenFiles]
        )) ?? []
        let candidates = Set(files.compactMap { url -> String? in
            guard url.lastPathComponent.hasPrefix(domainFilenamePrefix),
                  url.lastPathComponent.hasSuffix(".manifest.json"),
                  let values = try? url.resourceValues(forKeys: properties),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  let size = values.fileSize, size > 0, size <= 16_384,
                  let data = try? Data(contentsOf: url),
                  let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
                  manifest.schema == schema, manifest.role == domainRole,
                  manifest.saveGeneration == saveGeneration,
                  domainManifestURL(projectURL: projectURL, sourceKey: manifest.sourceFingerprint)
                    .lastPathComponent == url.lastPathComponent else { return nil }
            let identity = manifest.sourceFingerprint.split(separator: "|", omittingEmptySubsequences: false)
            guard identity.count == 5, identity[0] == "photos",
                  Int(identity[2]) == manifest.mediaFrameCount,
                  let identityRate = Int(identity[4]), identityRate > 0,
                  manifest.fpsNumerator > 0, manifest.fpsDenominator > 0,
                  Double(identityRate) == (Double(manifest.fpsNumerator)
                    / Double(manifest.fpsDenominator) * 1_000).rounded() else { return nil }
            return manifest.sourceFingerprint
        })
        return matchingPhotoSourceKey(requested, among: candidates) ?? requested
    }

    // MARK: - Save

    /// Writes the raw caption layer for one source. Partial recognition coverage
    /// is persisted on purpose (see the type comment).
    @discardableResult
    static func save(
        domain: NLESourceSubtitleDomain,
        sourceKey: String,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard !sourceKey.isEmpty, domain.entries.count <= maximumEntryCount else {
            return false
        }
        let payload = DomainPayload(
            schema: schema,
            role: domainRole,
            saveGeneration: saveGeneration,
            sourceFingerprint: sourceKey,
            domain: domain
        )
        guard let data = try? sortedJSONEncoder.encode(payload) else { return false }
        let rate = FrameTimeQuantizer.rate(for: domain.fps)
        let manifest = Manifest(
            schema: schema,
            role: domainRole,
            saveGeneration: saveGeneration,
            byteSize: data.count,
            sha256: hexDigest(data),
            sourceFingerprint: sourceKey,
            mediaFrameCount: domain.mediaFrameCount,
            fpsNumerator: Int(rate.numerator),
            fpsDenominator: Int(rate.denominator),
            entryCount: domain.entries.count,
            recognizedRangeCount: domain.recognizedRanges.count
        )
        return commit(
            payloadData: data,
            payloadURL: domainURL(projectURL: projectURL, sourceKey: sourceKey),
            manifest: manifest,
            manifestURL: domainManifestURL(projectURL: projectURL, sourceKey: sourceKey),
            fileManager: fileManager
        ) { readback in
            (try? JSONDecoder().decode(DomainPayload.self, from: readback)) == payload
        }
    }

    /// Writes the user's revision overlay for one source.
    @discardableResult
    static func save(
        overlay: NLESourceSubtitleOverlay,
        sourceKey: String,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard !sourceKey.isEmpty,
              overlay.revisions.count <= maximumEntryCount,
              overlay.insertions.count <= maximumEntryCount else {
            return false
        }
        let payload = OverlayPayload(
            schema: schema,
            role: overlayRole,
            saveGeneration: saveGeneration,
            sourceFingerprint: sourceKey,
            overlay: overlay
        )
        guard let data = try? sortedJSONEncoder.encode(payload) else { return false }
        let manifest = Manifest(
            schema: schema,
            role: overlayRole,
            saveGeneration: saveGeneration,
            byteSize: data.count,
            sha256: hexDigest(data),
            sourceFingerprint: sourceKey,
            mediaFrameCount: 0,
            fpsNumerator: 0,
            fpsDenominator: 0,
            entryCount: overlay.revisions.count + overlay.insertions.count,
            recognizedRangeCount: 0
        )
        return commit(
            payloadData: data,
            payloadURL: overlayURL(projectURL: projectURL, sourceKey: sourceKey),
            manifest: manifest,
            manifestURL: overlayManifestURL(projectURL: projectURL, sourceKey: sourceKey),
            fileManager: fileManager
        ) { readback in
            (try? JSONDecoder().decode(OverlayPayload.self, from: readback)) == payload
        }
    }

    // MARK: - Restore

    static func restoreDomain(
        projectURL: URL,
        sourceKey: String,
        fileManager: FileManager = .default
    ) -> DomainRestoreOutcome {
        switch validatedPayload(
            payloadURL: domainURL(projectURL: projectURL, sourceKey: sourceKey),
            manifestURL: domainManifestURL(projectURL: projectURL, sourceKey: sourceKey),
            expectedRole: domainRole,
            sourceKey: sourceKey
        ) {
        case .invalid(let reason):
            return .miss(reason: reason)
        case .valid(let manifest, let data):
            guard let payload = try? JSONDecoder().decode(DomainPayload.self, from: data) else {
                return .miss(reason: "payload_corrupt")
            }
            guard payload.schema == schema,
                  payload.role == domainRole,
                  payload.saveGeneration == manifest.saveGeneration,
                  payload.sourceFingerprint == sourceKey else {
                return .miss(reason: "payload_mismatch")
            }
            let rate = FrameTimeQuantizer.rate(for: payload.domain.fps)
            guard payload.domain.mediaFrameCount == manifest.mediaFrameCount,
                  Int(rate.numerator) == manifest.fpsNumerator,
                  Int(rate.denominator) == manifest.fpsDenominator,
                  payload.domain.entries.count == manifest.entryCount,
                  payload.domain.recognizedRanges.count == manifest.recognizedRangeCount else {
                return .miss(reason: "grid_mismatch")
            }
            return .restored(payload.domain)
        }
    }

    static func restoreOverlay(
        projectURL: URL,
        sourceKey: String,
        fileManager: FileManager = .default
    ) -> OverlayRestoreOutcome {
        switch validatedPayload(
            payloadURL: overlayURL(projectURL: projectURL, sourceKey: sourceKey),
            manifestURL: overlayManifestURL(projectURL: projectURL, sourceKey: sourceKey),
            expectedRole: overlayRole,
            sourceKey: sourceKey
        ) {
        case .invalid(let reason):
            return .miss(reason: reason)
        case .valid(let manifest, let data):
            guard let payload = try? JSONDecoder().decode(OverlayPayload.self, from: data) else {
                return .miss(reason: "payload_corrupt")
            }
            guard payload.schema == schema,
                  payload.role == overlayRole,
                  payload.saveGeneration == manifest.saveGeneration,
                  payload.sourceFingerprint == sourceKey else {
                return .miss(reason: "payload_mismatch")
            }
            guard payload.overlay.revisions.count + payload.overlay.insertions.count
                == manifest.entryCount else {
                return .miss(reason: "entry_count_mismatch")
            }
            return .restored(payload.overlay)
        }
    }

    // MARK: - Primitives

    /// Manifest-first, fail-closed validation shared by both restore paths.
    private enum ValidatedAsset {
        case valid(manifest: Manifest, payload: Data)
        case invalid(reason: String)
    }

    private static func validatedPayload(
        payloadURL: URL,
        manifestURL: URL,
        expectedRole: String,
        sourceKey: String
    ) -> ValidatedAsset {
        guard !sourceKey.isEmpty else {
            return .invalid(reason: "source_identity_missing")
        }
        guard let manifestData = try? Data(contentsOf: manifestURL) else {
            return .invalid(reason: "manifest_missing")
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return .invalid(reason: "manifest_corrupt")
        }
        guard manifest.schema == schema, manifest.role == expectedRole else {
            return .invalid(reason: "manifest_mismatch")
        }
        guard manifest.saveGeneration == saveGeneration else {
            return .invalid(reason: "generation_mismatch")
        }
        guard manifest.sourceFingerprint == sourceKey else {
            return .invalid(reason: "source_mismatch")
        }
        guard manifest.entryCount <= maximumEntryCount else {
            return .invalid(reason: "entry_count_out_of_bounds")
        }
        guard let data = try? Data(contentsOf: payloadURL) else {
            return .invalid(reason: "payload_missing")
        }
        guard data.count == manifest.byteSize, hexDigest(data) == manifest.sha256 else {
            return .invalid(reason: "hash_mismatch")
        }
        return .valid(manifest: manifest, payload: data)
    }

    private static func commit(
        payloadData: Data,
        payloadURL: URL,
        manifest: Manifest,
        manifestURL: URL,
        fileManager: FileManager,
        semanticCheck: (Data) -> Bool
    ) -> Bool {
        guard let manifestData = try? sortedJSONEncoder.encode(manifest) else { return false }
        let directory = payloadURL.deletingLastPathComponent()
        let token = UUID().uuidString
        let payloadTempURL = directory
            .appendingPathComponent("\(payloadURL.lastPathComponent).tmp-\(token)")
        let manifestTempURL = directory
            .appendingPathComponent("\(manifestURL.lastPathComponent).tmp-\(token)")
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            // Stage + readback + size + hash + decode BEFORE the live asset is
            // touched, so a partial write can never replace a good asset.
            try payloadData.write(to: payloadTempURL)
            let readback = try Data(contentsOf: payloadTempURL)
            guard readback.count == payloadData.count,
                  hexDigest(readback) == manifest.sha256,
                  semanticCheck(readback) else {
                try? fileManager.removeItem(at: payloadTempURL)
                return false
            }
            try manifestData.write(to: manifestTempURL)

            // Payload first, manifest LAST.
            try atomicallyReplace(at: payloadURL, with: payloadTempURL, fileManager: fileManager)
            do {
                try atomicallyReplace(at: manifestURL, with: manifestTempURL, fileManager: fileManager)
            } catch {
                try? fileManager.removeItem(at: manifestURL)
                try? fileManager.removeItem(at: manifestTempURL)
                return false
            }
            return true
        } catch {
            try? fileManager.removeItem(at: payloadTempURL)
            try? fileManager.removeItem(at: manifestTempURL)
            return false
        }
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
