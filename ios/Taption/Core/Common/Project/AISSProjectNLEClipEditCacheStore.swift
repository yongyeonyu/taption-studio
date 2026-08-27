import CryptoKit
import Foundation

/// Persists the rebuildable frame-only Clip Edit projection inside the managed
/// project asset tree. Canonical FCPXML/SRT remain authoritative.
nonisolated enum AISSProjectNLEClipEditCacheStore {
    static let schema = "taption.project.nle_clip_edit_cache.v1"
    static let role = "nle_clip_edit_cache"
    static let manifestFilename = "nle-clip-edit.cache.manifest.json"
    static let payloadFilenamePrefix = "nle-clip-edit.cache.g"
    static let payloadFilenameSuffix = ".tpnlec"
    static let maximumStoredPayloadByteCount = 64 * 1024 * 1024
    static let maximumDecodedPayloadByteCount = 128 * 1024 * 1024

    private static let accessLock = NSRecursiveLock()

    struct RationalRate: Codable, Equatable, Sendable {
        let numerator: Int
        let denominator: Int
    }

    struct AnalysisIdentity: Codable, Equatable, Sendable {
        let runtimeVersion: String
        let runtimeContractTag: String
        let runtimeSourceRevision: String
        let analysisSchema: String
    }

    struct Manifest: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let projectIdentity: String
        let saveGeneration: Int
        let fps: RationalRate
        let totalFrames: Int
        let sourceMediaFingerprint: String
        let analysisIdentity: AnalysisIdentity
        let canonicalFCPXMLSHA256: String
        let canonicalFCPXMLByteSize: Int
        let canonicalSRTSHA256: String
        let canonicalSRTByteSize: Int
        let payloadFilename: String
        let payloadSHA256: String
        let payloadByteSize: Int
        let decodedPayloadSHA256: String
        let decodedPayloadByteSize: Int
        let compression: String
        let clipCount: Int
        let subtitleCount: Int
        let subtitlePieceCount: Int
        let transitionCount: Int

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case projectIdentity = "project_identity"
            case saveGeneration = "save_generation"
            case fps
            case totalFrames = "total_frames"
            case sourceMediaFingerprint = "source_media_fingerprint"
            case analysisIdentity = "analysis_identity"
            case canonicalFCPXMLSHA256 = "canonical_fcpxml_sha256"
            case canonicalFCPXMLByteSize = "canonical_fcpxml_byte_size"
            case canonicalSRTSHA256 = "canonical_srt_sha256"
            case canonicalSRTByteSize = "canonical_srt_byte_size"
            case payloadFilename = "payload_filename"
            case payloadSHA256 = "payload_sha256"
            case payloadByteSize = "payload_byte_size"
            case decodedPayloadSHA256 = "decoded_payload_sha256"
            case decodedPayloadByteSize = "decoded_payload_byte_size"
            case compression
            case clipCount = "clip_count"
            case subtitleCount = "subtitle_count"
            case subtitlePieceCount = "subtitle_piece_count"
            case transitionCount = "transition_count"
        }
    }

    private struct Payload: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let projectIdentity: String
        let saveGeneration: Int
        let fps: RationalRate
        let totalFrames: Int
        let sourceMediaFingerprint: String
        let analysisIdentity: AnalysisIdentity
        let projection: NLEClipEditSessionEngineAdapter.ProjectionCache

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case projectIdentity = "project_identity"
            case saveGeneration = "save_generation"
            case fps
            case totalFrames = "total_frames"
            case sourceMediaFingerprint = "source_media_fingerprint"
            case analysisIdentity = "analysis_identity"
            case projection
        }
    }

    struct Hydrated: Equatable, Sendable {
        let manifest: Manifest
        let projection: NLEClipEditSessionEngineAdapter.ProjectionCache
    }

    enum RestoreOutcome: Equatable, Sendable {
        case restored(Hydrated)
        case miss(reason: String)
    }

    static func assetsDirectoryURL(projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
    }

    static func manifestURL(projectURL: URL) -> URL {
        assetsDirectoryURL(projectURL: projectURL)
            .appendingPathComponent(manifestFilename)
    }

    static func payloadURL(projectURL: URL, filename: String) -> URL {
        assetsDirectoryURL(projectURL: projectURL)
            .appendingPathComponent(filename)
    }

    @discardableResult
    static func save(
        projection: NLEClipEditSessionEngineAdapter.ProjectionCache,
        fps: RationalRate,
        totalFrames: Int,
        sourceMediaFingerprint: String,
        analysisIdentity: AnalysisIdentity,
        canonicalFCPXMLData: Data,
        canonicalSRTData: Data,
        projectIdentity: String,
        projectURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        let projectionMetrics = NLEClipEditSessionEngineAdapter
            .projectionCacheMetrics(projection)
        guard !projectIdentity.isEmpty,
              !sourceMediaFingerprint.isEmpty,
              fps.numerator > 0,
              fps.denominator > 0,
              totalFrames >= projectionMetrics.sourceTotalFrames,
              projectionMetrics.clipCount > 1 else {
            return false
        }

        accessLock.lock()
        defer { accessLock.unlock() }

        let oldManifest = (try? Data(contentsOf: manifestURL(projectURL: projectURL)))
            .flatMap { try? JSONDecoder().decode(Manifest.self, from: $0) }
        let generation = nextGeneration(after: oldManifest?.saveGeneration)
        let payloadFilename = "\(payloadFilenamePrefix)\(generation)\(payloadFilenameSuffix)"
        let payload = Payload(
            schema: schema,
            role: role,
            projectIdentity: projectIdentity,
            saveGeneration: generation,
            fps: fps,
            totalFrames: totalFrames,
            sourceMediaFingerprint: sourceMediaFingerprint,
            analysisIdentity: analysisIdentity,
            projection: projection
        )
        guard let decodedPayload = try? sortedJSONEncoder.encode(payload),
              decodedPayload.count <= maximumDecodedPayloadByteCount,
              let storedPayload = AISSProjectCacheCompression.compressedPayload(decodedPayload),
              storedPayload.count <= maximumStoredPayloadByteCount else {
            return false
        }

        let manifest = Manifest(
            schema: schema,
            role: role,
            projectIdentity: projectIdentity,
            saveGeneration: generation,
            fps: fps,
            totalFrames: totalFrames,
            sourceMediaFingerprint: sourceMediaFingerprint,
            analysisIdentity: analysisIdentity,
            canonicalFCPXMLSHA256: hexDigest(canonicalFCPXMLData),
            canonicalFCPXMLByteSize: canonicalFCPXMLData.count,
            canonicalSRTSHA256: hexDigest(canonicalSRTData),
            canonicalSRTByteSize: canonicalSRTData.count,
            payloadFilename: payloadFilename,
            payloadSHA256: hexDigest(storedPayload),
            payloadByteSize: storedPayload.count,
            decodedPayloadSHA256: hexDigest(decodedPayload),
            decodedPayloadByteSize: decodedPayload.count,
            compression: AISSProjectCacheCompression.gzip,
            clipCount: projectionMetrics.clipCount,
            subtitleCount: projectionMetrics.subtitleCount,
            subtitlePieceCount: projectionMetrics.subtitlePieceCount,
            transitionCount: projectionMetrics.transitionCount
        )
        guard let manifestData = try? sortedJSONEncoder.encode(manifest) else {
            return false
        }

        let directory = assetsDirectoryURL(projectURL: projectURL)
        let payloadURL = payloadURL(projectURL: projectURL, filename: payloadFilename)
        let manifestURL = manifestURL(projectURL: projectURL)
        let token = UUID().uuidString
        let stagedPayloadURL = directory
            .appendingPathComponent("\(payloadFilename).tmp-\(token)")
        let stagedManifestURL = directory
            .appendingPathComponent("\(manifestFilename).tmp-\(token)")
        defer {
            try? fileManager.removeItem(at: stagedPayloadURL)
            try? fileManager.removeItem(at: stagedManifestURL)
        }

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try stageAndVerify(
                data: storedPayload,
                to: stagedPayloadURL,
                expectedSHA: manifest.payloadSHA256,
                fileManager: fileManager
            ) { readback in
                guard let decoded = AISSProjectCacheCompression.decodedPayload(
                    readback,
                    compression: manifest.compression,
                    maximumOutputByteCount: maximumDecodedPayloadByteCount
                ), decoded.count == manifest.decodedPayloadByteSize,
                   hexDigest(decoded) == manifest.decodedPayloadSHA256,
                   let restored = try? JSONDecoder().decode(Payload.self, from: decoded) else {
                    return false
                }
                return restored == payload
            }
            try stageAndVerify(
                data: manifestData,
                to: stagedManifestURL,
                expectedSHA: hexDigest(manifestData),
                fileManager: fileManager
            ) { readback in
                (try? JSONDecoder().decode(Manifest.self, from: readback)) == manifest
            }

            if fileManager.fileExists(atPath: payloadURL.path) {
                try fileManager.removeItem(at: payloadURL)
            }
            try fileManager.moveItem(at: stagedPayloadURL, to: payloadURL)
            do {
                try atomicallyReplace(
                    at: manifestURL,
                    with: stagedManifestURL,
                    fileManager: fileManager
                )
            } catch {
                try? fileManager.removeItem(at: payloadURL)
                return false
            }
            if let oldFilename = oldManifest?.payloadFilename,
               oldFilename != payloadFilename,
               isManagedPayloadFilename(oldFilename) {
                try? fileManager.removeItem(
                    at: Self.payloadURL(projectURL: projectURL, filename: oldFilename)
                )
            }
            if let filenames = try? fileManager.contentsOfDirectory(atPath: directory.path) {
                for filename in filenames
                    where filename != payloadFilename && isManagedPayloadFilename(filename) {
                    try? fileManager.removeItem(
                        at: Self.payloadURL(projectURL: projectURL, filename: filename)
                    )
                }
            }
            return true
        } catch {
            try? fileManager.removeItem(at: payloadURL)
            return false
        }
    }

    static func restore(
        projectURL: URL,
        expectedProjectIdentity: String,
        expectedFPS: RationalRate,
        expectedTotalFrames: Int,
        expectedSourceMediaFingerprint: String,
        expectedAnalysisIdentity: AnalysisIdentity,
        canonicalFCPXMLData: Data,
        canonicalSRTData: Data
    ) -> RestoreOutcome {
        accessLock.lock()
        defer { accessLock.unlock() }

        guard let manifestData = try? Data(contentsOf: manifestURL(projectURL: projectURL)) else {
            return .miss(reason: "manifest_missing")
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return .miss(reason: "manifest_corrupt")
        }
        guard manifest.schema == schema, manifest.role == role else {
            return .miss(reason: "schema_mismatch")
        }
        guard manifest.projectIdentity == expectedProjectIdentity else {
            return .miss(reason: "project_identity_mismatch")
        }
        guard manifest.fps == expectedFPS,
              manifest.totalFrames == expectedTotalFrames else {
            return .miss(reason: "frame_identity_mismatch")
        }
        guard manifest.sourceMediaFingerprint == expectedSourceMediaFingerprint else {
            return .miss(reason: "source_media_mismatch")
        }
        guard manifest.analysisIdentity == expectedAnalysisIdentity else {
            return .miss(reason: "analysis_identity_mismatch")
        }
        guard manifest.canonicalFCPXMLByteSize == canonicalFCPXMLData.count,
              manifest.canonicalFCPXMLSHA256 == hexDigest(canonicalFCPXMLData) else {
            return .miss(reason: "canonical_fcpxml_mismatch")
        }
        guard manifest.canonicalSRTByteSize == canonicalSRTData.count,
              manifest.canonicalSRTSHA256 == hexDigest(canonicalSRTData) else {
            return .miss(reason: "canonical_srt_mismatch")
        }
        guard isManagedPayloadFilename(manifest.payloadFilename),
              let storedPayload = try? Data(
                  contentsOf: payloadURL(
                      projectURL: projectURL,
                      filename: manifest.payloadFilename
                  )
              ) else {
            return .miss(reason: "payload_missing")
        }
        guard storedPayload.count == manifest.payloadByteSize,
              storedPayload.count <= maximumStoredPayloadByteCount,
              hexDigest(storedPayload) == manifest.payloadSHA256 else {
            return .miss(reason: "payload_hash_mismatch")
        }
        guard let decodedPayload = AISSProjectCacheCompression.decodedPayload(
            storedPayload,
            compression: manifest.compression,
            maximumOutputByteCount: maximumDecodedPayloadByteCount
        ), decodedPayload.count == manifest.decodedPayloadByteSize,
           hexDigest(decodedPayload) == manifest.decodedPayloadSHA256,
           let payload = try? JSONDecoder().decode(Payload.self, from: decodedPayload) else {
            return .miss(reason: "payload_corrupt")
        }
        let projectionMetrics = NLEClipEditSessionEngineAdapter
            .projectionCacheMetrics(payload.projection)
        guard payload.schema == manifest.schema,
              payload.role == manifest.role,
              payload.projectIdentity == manifest.projectIdentity,
              payload.saveGeneration == manifest.saveGeneration,
              payload.fps == manifest.fps,
              payload.totalFrames == manifest.totalFrames,
              payload.sourceMediaFingerprint == manifest.sourceMediaFingerprint,
              payload.analysisIdentity == manifest.analysisIdentity,
              projectionMetrics.clipCount == manifest.clipCount,
              projectionMetrics.subtitleCount == manifest.subtitleCount,
              projectionMetrics.subtitlePieceCount == manifest.subtitlePieceCount,
              projectionMetrics.transitionCount == manifest.transitionCount else {
            return .miss(reason: "cross_generation")
        }
        return .restored(Hydrated(
            manifest: manifest,
            projection: payload.projection
        ))
    }

    private static func nextGeneration(after generation: Int?) -> Int {
        guard let generation, generation > 0, generation < Int.max else { return 1 }
        return generation + 1
    }

    private static func isManagedPayloadFilename(_ filename: String) -> Bool {
        filename.hasPrefix(payloadFilenamePrefix)
            && filename.hasSuffix(payloadFilenameSuffix)
            && filename.range(of: "/") == nil
            && filename.range(of: "\\") == nil
    }

    private static func stageAndVerify(
        data: Data,
        to stagedURL: URL,
        expectedSHA: String,
        fileManager: FileManager,
        semanticCheck: (Data) -> Bool
    ) throws {
        try data.write(to: stagedURL)
        let readback = try Data(contentsOf: stagedURL)
        guard readback.count == data.count,
              hexDigest(readback) == expectedSHA,
              semanticCheck(readback) else {
            try? fileManager.removeItem(at: stagedURL)
            throw CocoaError(.fileWriteUnknown)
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
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}
