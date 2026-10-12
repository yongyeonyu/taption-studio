import CryptoKit
import Foundation
import TaptionFileSupportKit

/// Owns the project-level lifecycle of a validated audio-enhancement derivative.
/// The original media remains authoritative; this store only publishes a
/// generation-named ALAC copy plus an atomic manifest that selects original or
/// enhanced audio.
nonisolated enum AudioEnhancementAssetStore {
    static let schema = "taption.project.audio_enhancement.v1"
    static let role = "audio_enhancement"
    static let directoryName = "AudioEnhancement"
    static let manifestFilename = "manifest.json"
    static let payloadFilenamePrefix = "derivative.g"
    static let payloadFilenameSuffix = ".m4a"
    static let photoLibrarySourceFilename = "photo-library-source.m4a"

    private static let accessLock = NSRecursiveLock()

    struct SourceIdentity: Codable, Equatable, Hashable, Sendable {
        let mediaIdentity: String
        let audioTrackIdentity: String
        let projectRevision: UInt64
        let originalMediaSHA256: String

        enum CodingKeys: String, CodingKey {
            case mediaIdentity = "media_identity"
            case audioTrackIdentity = "audio_track_identity"
            case projectRevision = "project_revision"
            case originalMediaSHA256 = "original_media_sha256"
        }
    }

    typealias ChannelLayout = AudioEnhancementChannelLayout

    enum Selection: String, Codable, Equatable, Sendable {
        case original
        case enhanced
    }

    struct Manifest: Codable, Equatable, Sendable {
        let schema: String
        let role: String
        let saveGeneration: UInt64
        let stateRevision: UInt64
        let source: SourceIdentity
        let channelLayout: ChannelLayout
        let algorithmicDelayFrames: Int
        let selection: Selection
        let payloadFilename: String
        let payloadSHA256: String
        let payloadByteSize: Int
        let derivativeMetadata: AudioEnhancementDerivativeMetadata

        enum CodingKeys: String, CodingKey {
            case schema
            case role
            case saveGeneration = "save_generation"
            case stateRevision = "state_revision"
            case source
            case channelLayout = "channel_layout"
            case algorithmicDelayFrames = "algorithmic_delay_frames"
            case selection
            case payloadFilename = "payload_filename"
            case payloadSHA256 = "payload_sha256"
            case payloadByteSize = "payload_byte_size"
            case derivativeMetadata = "derivative_metadata"
        }
    }

    struct RestoredAsset: Equatable, Sendable {
        private let payloadURL: URL
        private let sourceMediaURL: URL
        private let manifestURL: URL
        let manifest: Manifest

        fileprivate init(
            payloadURL: URL,
            sourceMediaURL: URL,
            manifestURL: URL,
            manifest: Manifest
        ) {
            self.payloadURL = payloadURL
            self.sourceMediaURL = sourceMediaURL
            self.manifestURL = manifestURL
            self.manifest = manifest
        }

        /// Runs payload setup only while the project source owner is serialized
        /// and both the source and derivative still match the manifest. The URL
        /// must not escape this closure; later playback setup must resolve again.
        @discardableResult
        func consumeSelectedEnhancedURL(_ body: (URL) throws -> Void) rethrows -> Bool {
            guard manifest.selection == .enhanced else { return false }
            return try consumeValidatedPayloadURL(body)
        }

        /// Management-only access used for bypassed payload retention/removal.
        @discardableResult
        func consumeValidatedPayloadURL(_ body: (URL) throws -> Void) rethrows -> Bool {
            accessLock.lock()
            defer { accessLock.unlock() }
            guard isLive(
                payloadURL: payloadURL,
                sourceMediaURL: sourceMediaURL,
                manifestURL: manifestURL,
                manifest: manifest,
                fileManager: .default
            ) else {
                return false
            }
            try body(payloadURL)
            return true
        }
    }

    enum RestoreOutcome: Equatable, Sendable {
        case restored(RestoredAsset)
        case miss(reason: String)
    }

    enum StoreError: Error, Equatable {
        case invalidSourceIdentity
        case invalidChannelLayout
        case invalidAlgorithmicDelay
        case derivativeMissing
        case derivativeMetadataMismatch
        case derivativeReadFailed
        case derivativeHashMismatch
        case sourceMediaChanged
        case unsafeProjectPath
        case publicationFailed
    }

    static func rootDirectoryURL(projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .appendingPathComponent(directoryName, isDirectory: true)
    }

    static func sourceDirectoryURL(projectURL: URL, source: SourceIdentity) -> URL {
        rootDirectoryURL(projectURL: projectURL)
            .appendingPathComponent(sourceDigest(source), isDirectory: true)
    }

    static func photoLibrarySourceURL(projectURL: URL) -> URL {
        rootDirectoryURL(projectURL: projectURL)
            .appendingPathComponent(photoLibrarySourceFilename)
    }

    static func persistPhotoLibrarySource(
        from sourceURL: URL,
        projectURL: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: sourceURL.path) else {
            throw StoreError.sourceMediaChanged
        }
        let root = rootDirectoryURL(projectURL: projectURL)
        let destinationURL = photoLibrarySourceURL(projectURL: projectURL)
        try validateManagedPath(root, projectURL: projectURL, fileManager: fileManager)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let stagedURL = root.appendingPathComponent(
            ".\(photoLibrarySourceFilename).tmp-\(UUID().uuidString)"
        )
        defer { try? fileManager.removeItem(at: stagedURL) }

        accessLock.lock()
        defer { accessLock.unlock() }
        do {
            try fileManager.copyItem(at: sourceURL, to: stagedURL)
            let sourceSHA = try sha256(fileAt: sourceURL)
            guard try sha256(fileAt: stagedURL) == sourceSHA else {
                throw StoreError.sourceMediaChanged
            }
            if fileManager.fileExists(atPath: destinationURL.path) {
                if try sha256(fileAt: destinationURL) == sourceSHA {
                    return destinationURL
                }
                _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagedURL)
            } else {
                try fileManager.moveItem(at: stagedURL, to: destinationURL)
            }
            guard try sha256(fileAt: destinationURL) == sourceSHA else {
                throw StoreError.sourceMediaChanged
            }
            return destinationURL
        } catch let error as StoreError {
            throw error
        } catch {
            throw StoreError.publicationFailed
        }
    }

    static func manifestURL(projectURL: URL, source: SourceIdentity) -> URL {
        sourceDirectoryURL(projectURL: projectURL, source: source)
            .appendingPathComponent(manifestFilename)
    }

    static func payloadURL(
        projectURL: URL,
        source: SourceIdentity,
        filename: String
    ) -> URL {
        sourceDirectoryURL(projectURL: projectURL, source: source)
            .appendingPathComponent(filename)
    }

    /// Every app-owned source replacement must use this boundary so restore,
    /// selection and payload setup cannot race that mutation.
    static func withSourceMediaMutation<Result>(
        _ operation: () throws -> Result
    ) rethrows -> Result {
        accessLock.lock()
        defer { accessLock.unlock() }
        return try operation()
    }

    @discardableResult
    static func install(
        derivative: AudioEnhancementDerivative,
        source: SourceIdentity,
        run: AudioEnhancementRunToken,
        projectURL: URL,
        initialSelection: Selection = .enhanced,
        fileManager: FileManager = .default
    ) throws -> RestoredAsset {
        try run.check()
        try validateSource(source)
        guard derivative.metadata.runGeneration == run.generation else {
            throw StoreError.derivativeMetadataMismatch
        }
        try validate(derivative.metadata, source: source)
        guard fileManager.fileExists(atPath: derivative.url.path) else {
            throw StoreError.derivativeMissing
        }

        let derivativeSHA: String
        let derivativeByteSize: Int
        do {
            derivativeSHA = try sha256(fileAt: derivative.url)
            derivativeByteSize = try byteSize(of: derivative.url, fileManager: fileManager)
        } catch {
            throw StoreError.derivativeReadFailed
        }
        guard derivativeByteSize > 0,
              derivativeSHA == derivative.metadata.derivativeSHA256 else {
            throw StoreError.derivativeHashMismatch
        }

        accessLock.lock()
        defer { accessLock.unlock() }

        let directory = sourceDirectoryURL(projectURL: projectURL, source: source)
        let manifestURL = manifestURL(projectURL: projectURL, source: source)
        try validateManagedPath(
            directory,
            projectURL: projectURL,
            fileManager: fileManager
        )
        removeStoreOwnedOrphans(
            projectURL: projectURL,
            sourceDirectory: directory,
            fileManager: fileManager
        )
        let oldManifestData = try? Data(contentsOf: manifestURL)
        let oldManifest = oldManifestData
            .flatMap { try? JSONDecoder().decode(Manifest.self, from: $0) }
        let generation = nextAvailableGeneration(
            after: oldManifest?.saveGeneration,
            directory: directory,
            fileManager: fileManager
        )
        let payloadFilename = payloadFilename(generation: generation)
        let finalPayloadURL = directory.appendingPathComponent(payloadFilename)
        let token = UUID().uuidString
        let stagedPayloadURL = directory
            .appendingPathComponent(".\(payloadFilename).tmp-\(token)")
        defer { try? fileManager.removeItem(at: stagedPayloadURL) }

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try validateManagedPath(
                directory,
                projectURL: projectURL,
                fileManager: fileManager
            )
            AudioEnhancementALACDerivativeStore.reapStalePartials(
                in: rootDirectoryURL(projectURL: projectURL),
                fileManager: fileManager
            )
            try fileManager.copyItem(at: derivative.url, to: stagedPayloadURL)
            guard try byteSize(of: stagedPayloadURL, fileManager: fileManager) == derivativeByteSize,
                  try sha256(fileAt: stagedPayloadURL) == derivativeSHA else {
                throw StoreError.derivativeHashMismatch
            }

            let manifest = Manifest(
                schema: schema,
                role: role,
                saveGeneration: generation,
                stateRevision: 1,
                source: source,
                channelLayout: derivative.metadata.channelLayout,
                algorithmicDelayFrames: derivative.metadata.algorithmicDelayFrames,
                selection: initialSelection,
                payloadFilename: payloadFilename,
                payloadSHA256: derivativeSHA,
                payloadByteSize: derivativeByteSize,
                derivativeMetadata: derivative.metadata
            )
            let manifestData = try sortedJSONEncoder.encode(manifest)
            try fileManager.moveItem(at: stagedPayloadURL, to: finalPayloadURL)
            do {
                try run.publish {
                    guard let currentSourceSHA = try? sha256(
                        fileAt: derivative.sourceMediaURL
                    ), currentSourceSHA == source.originalMediaSHA256 else {
                        throw StoreError.sourceMediaChanged
                    }
                    try publishManifest(
                        manifest,
                        data: manifestData,
                        at: manifestURL,
                        fileManager: fileManager
                    )
                    guard let publishedSourceSHA = try? sha256(
                        fileAt: derivative.sourceMediaURL
                    ), publishedSourceSHA == source.originalMediaSHA256 else {
                        do {
                            try restoreManifest(
                                oldManifestData,
                                at: manifestURL,
                                fileManager: fileManager
                            )
                        } catch {
                            throw StoreError.publicationFailed
                        }
                        throw StoreError.sourceMediaChanged
                    }
                }
            } catch let error as AudioEnhancementError {
                try? fileManager.removeItem(at: finalPayloadURL)
                throw error
            } catch let error as StoreError {
                try? fileManager.removeItem(at: finalPayloadURL)
                throw error
            } catch {
                try? fileManager.removeItem(at: finalPayloadURL)
                throw StoreError.publicationFailed
            }
            removeOldPayloads(
                keeping: payloadFilename,
                in: directory,
                fileManager: fileManager
            )
            return RestoredAsset(
                payloadURL: finalPayloadURL,
                sourceMediaURL: derivative.sourceMediaURL,
                manifestURL: manifestURL,
                manifest: manifest
            )
        } catch let error as StoreError {
            throw error
        } catch let error as AudioEnhancementError {
            throw error
        } catch {
            throw StoreError.publicationFailed
        }
    }

    static func restore(
        projectURL: URL,
        expectedSource: SourceIdentity,
        sourceMediaURL: URL,
        fileManager: FileManager = .default
    ) -> RestoreOutcome {
        accessLock.lock()
        defer { accessLock.unlock() }

        do {
            try validateSource(expectedSource)
        } catch {
            return .miss(reason: "source_identity_invalid")
        }
        let directory = sourceDirectoryURL(projectURL: projectURL, source: expectedSource)
        do {
            try validateManagedPath(
                directory,
                projectURL: projectURL,
                fileManager: fileManager
            )
        } catch {
            return .miss(reason: "project_path_invalid")
        }
        removeStoreOwnedOrphans(
            projectURL: projectURL,
            sourceDirectory: directory,
            fileManager: fileManager
        )
        AudioEnhancementALACDerivativeStore.reapStalePartials(
            in: rootDirectoryURL(projectURL: projectURL),
            fileManager: fileManager
        )
        let manifestURL = manifestURL(projectURL: projectURL, source: expectedSource)
        guard let manifestData = try? Data(contentsOf: manifestURL) else {
            return .miss(reason: "manifest_missing")
        }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            return .miss(reason: "manifest_corrupt")
        }
        guard manifest.schema == schema, manifest.role == role else {
            return .miss(reason: "manifest_mismatch")
        }
        guard manifest.source == expectedSource else {
            return .miss(reason: "source_mismatch")
        }
        guard fileManager.fileExists(atPath: sourceMediaURL.path),
              let liveSourceSHA = try? sha256(fileAt: sourceMediaURL) else {
            return .miss(reason: "source_unreadable")
        }
        guard liveSourceSHA == expectedSource.originalMediaSHA256 else {
            return .miss(reason: "source_hash_mismatch")
        }
        guard manifest.saveGeneration > 0,
              manifest.stateRevision > 0,
              manifest.payloadByteSize > 0,
              manifest.payloadFilename
                == payloadFilename(generation: manifest.saveGeneration) else {
            return .miss(reason: "manifest_inconsistent")
        }
        do {
            try validate(manifest.derivativeMetadata, source: manifest.source)
        } catch {
            return .miss(reason: "metadata_mismatch")
        }
        guard manifest.channelLayout == manifest.derivativeMetadata.channelLayout,
              manifest.algorithmicDelayFrames
                == manifest.derivativeMetadata.algorithmicDelayFrames else {
            return .miss(reason: "metadata_mismatch")
        }
        guard isManagedPayloadFilename(manifest.payloadFilename) else {
            return .miss(reason: "payload_name_invalid")
        }
        let payloadURL = payloadURL(
            projectURL: projectURL,
            source: expectedSource,
            filename: manifest.payloadFilename
        )
        do {
            try validateManagedPath(
                payloadURL,
                projectURL: projectURL,
                fileManager: fileManager
            )
        } catch {
            return .miss(reason: "payload_path_invalid")
        }
        guard fileManager.fileExists(atPath: payloadURL.path) else {
            return .miss(reason: "payload_missing")
        }
        do {
            guard try byteSize(of: payloadURL, fileManager: fileManager)
                    == manifest.payloadByteSize,
                  try sha256(fileAt: payloadURL) == manifest.payloadSHA256,
                  manifest.payloadSHA256
                    == manifest.derivativeMetadata.derivativeSHA256 else {
                return .miss(reason: "payload_hash_mismatch")
            }
        } catch {
            return .miss(reason: "payload_unreadable")
        }
        guard let finalSourceSHA = try? sha256(fileAt: sourceMediaURL),
              finalSourceSHA == expectedSource.originalMediaSHA256 else {
            return .miss(reason: "source_hash_mismatch")
        }
        return .restored(RestoredAsset(
            payloadURL: payloadURL,
            sourceMediaURL: sourceMediaURL,
            manifestURL: manifestURL,
            manifest: manifest
        ))
    }

    /// Restores the one manifest whose full source identity matches the live
    /// file. The composition bridge does not have a project parser-level
    /// audio-track identity, so it discovers that identity from the persisted
    /// manifest and still delegates the final validation to `restore`.
    static func restoreMatchingSource(
        projectURL: URL,
        sourceMediaURL: URL,
        fileManager: FileManager = .default
    ) -> RestoreOutcome {
        restoreMatchingSource(
            projectURL: projectURL,
            sourceMediaURL: sourceMediaURL,
            fileManager: fileManager,
            sourceDigest: sha256(fileAt:)
        )
    }

    static func restoreMatchingSource(
        projectURL: URL,
        sourceMediaURL: URL,
        fileManager: FileManager = .default,
        sourceDigest: (URL) throws -> String
    ) -> RestoreOutcome {
        accessLock.lock()
        defer { accessLock.unlock() }

        guard fileManager.fileExists(atPath: sourceMediaURL.path) else {
            return .miss(reason: "source_unreadable")
        }

        let root = rootDirectoryURL(projectURL: projectURL)
        guard (try? validateManagedPath(
            root,
            projectURL: projectURL,
            fileManager: fileManager
        )) != nil,
              let entries = try? fileManager.contentsOfDirectory(
                  at: root,
                  includingPropertiesForKeys: [.isDirectoryKey]
              ) else {
            return .miss(reason: "manifest_missing")
        }

        var persistedSources: [SourceIdentity] = []
        for entry in entries {
            guard let values = try? entry.resourceValues(forKeys: [.isDirectoryKey]),
                  values.isDirectory == true,
                  !entry.lastPathComponent.hasPrefix(".") else {
                continue
            }
            let manifestURL = entry.appendingPathComponent(manifestFilename)
            guard let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else {
                continue
            }
            persistedSources.append(manifest.source)
        }

        // Queue projects normally have no audio-enhancement derivative. Avoid
        // reading an entire source video merely to discover that no matching
        // manifest exists. A persisted candidate still takes the full SHA and
        // delegates final source/payload validation to `restore` below.
        guard !persistedSources.isEmpty else {
            return .miss(reason: "manifest_missing")
        }
        guard let sourceSHA = try? sourceDigest(sourceMediaURL) else {
            return .miss(reason: "source_unreadable")
        }
        let matchingSources = persistedSources.filter { $0.originalMediaSHA256 == sourceSHA }

        guard matchingSources.count == 1, let source = matchingSources.first else {
            return .miss(
                reason: matchingSources.isEmpty
                    ? "manifest_missing"
                    : "source_ambiguous"
            )
        }
        return restore(
            projectURL: projectURL,
            expectedSource: source,
            sourceMediaURL: sourceMediaURL,
            fileManager: fileManager
        )
    }

    @discardableResult
    static func setSelection(
        _ selection: Selection,
        projectURL: URL,
        expectedSource: SourceIdentity,
        sourceMediaURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        accessLock.lock()
        defer { accessLock.unlock() }

        guard case .restored(let restored) = restore(
            projectURL: projectURL,
            expectedSource: expectedSource,
            sourceMediaURL: sourceMediaURL,
            fileManager: fileManager
        ) else {
            return false
        }
        guard restored.manifest.selection != selection else { return true }
        let old = restored.manifest
        let manifestURL = manifestURL(projectURL: projectURL, source: expectedSource)
        let oldManifestData = try? Data(contentsOf: manifestURL)
        guard old.stateRevision < UInt64.max else { return false }
        let updated = Manifest(
            schema: old.schema,
            role: old.role,
            saveGeneration: old.saveGeneration,
            stateRevision: old.stateRevision + 1,
            source: old.source,
            channelLayout: old.channelLayout,
            algorithmicDelayFrames: old.algorithmicDelayFrames,
            selection: selection,
            payloadFilename: old.payloadFilename,
            payloadSHA256: old.payloadSHA256,
            payloadByteSize: old.payloadByteSize,
            derivativeMetadata: old.derivativeMetadata
        )
        do {
            try publishManifest(
                updated,
                data: try sortedJSONEncoder.encode(updated),
                at: manifestURL,
                fileManager: fileManager
            )
            guard let finalSourceSHA = try? sha256(fileAt: sourceMediaURL),
                  finalSourceSHA == expectedSource.originalMediaSHA256 else {
                try restoreManifest(
                    oldManifestData,
                    at: manifestURL,
                    fileManager: fileManager
                )
                return false
            }
            return true
        } catch {
            return false
        }
    }

    /// Copies one validated derivative into a newly saved project bundle while
    /// keeping the source project and its selection untouched. Save-as/open
    /// therefore carries the audio derivative forward without copying an
    /// unvalidated payload or changing the canonical media file.
    @discardableResult
    static func copyToProject(
        from sourceProjectURL: URL,
        to destinationProjectURL: URL,
        source: SourceIdentity,
        sourceMediaURL: URL,
        fileManager: FileManager = .default
    ) -> Bool {
        guard sourceProjectURL.standardizedFileURL != destinationProjectURL.standardizedFileURL,
              case .restored(let restored) = restore(
                  projectURL: sourceProjectURL,
                  expectedSource: source,
                  sourceMediaURL: sourceMediaURL,
                  fileManager: fileManager
              ) else {
            return false
        }

        if sourceMediaURL.standardizedFileURL
            == photoLibrarySourceURL(projectURL: sourceProjectURL).standardizedFileURL {
            do {
                _ = try persistPhotoLibrarySource(
                    from: sourceMediaURL,
                    projectURL: destinationProjectURL,
                    fileManager: fileManager
                )
            } catch {
                return false
            }
        }

        accessLock.lock()
        defer { accessLock.unlock() }
        let destinationDirectory = sourceDirectoryURL(
            projectURL: destinationProjectURL,
            source: source
        )
        do {
            try validateManagedPath(
                destinationDirectory,
                projectURL: destinationProjectURL,
                fileManager: fileManager
            )
            try fileManager.createDirectory(
                at: destinationDirectory,
                withIntermediateDirectories: true
            )
            let existingManifestURL = destinationDirectory
                .appendingPathComponent(manifestFilename)
            let existingManifest = (try? Data(contentsOf: existingManifestURL))
                .flatMap { try? JSONDecoder().decode(Manifest.self, from: $0) }
            let generation = nextAvailableGeneration(
                after: existingManifest?.saveGeneration,
                directory: destinationDirectory,
                fileManager: fileManager
            )
            let payloadFilename = payloadFilename(generation: generation)
            let finalPayloadURL = destinationDirectory
                .appendingPathComponent(payloadFilename)
            let stagedPayloadURL = destinationDirectory
                .appendingPathComponent(".\(payloadFilename).tmp-\(UUID().uuidString)")
            defer { try? fileManager.removeItem(at: stagedPayloadURL) }

            var didCopyPayload = false
            let consumed = try restored.consumeValidatedPayloadURL { payloadURL in
                try fileManager.copyItem(at: payloadURL, to: stagedPayloadURL)
                didCopyPayload = true
            }
            guard consumed, didCopyPayload else { return false }
            let payloadSHA = try sha256(fileAt: stagedPayloadURL)
            let payloadSize = try byteSize(of: stagedPayloadURL, fileManager: fileManager)
            guard payloadSHA == restored.manifest.payloadSHA256,
                  payloadSize == restored.manifest.payloadByteSize else {
                return false
            }
            let manifest = Manifest(
                schema: schema,
                role: role,
                saveGeneration: generation,
                stateRevision: 1,
                source: restored.manifest.source,
                channelLayout: restored.manifest.channelLayout,
                algorithmicDelayFrames: restored.manifest.algorithmicDelayFrames,
                selection: restored.manifest.selection,
                payloadFilename: payloadFilename,
                payloadSHA256: payloadSHA,
                payloadByteSize: payloadSize,
                derivativeMetadata: restored.manifest.derivativeMetadata
            )
            try fileManager.moveItem(at: stagedPayloadURL, to: finalPayloadURL)
            do {
                try publishManifest(
                    manifest,
                    data: try sortedJSONEncoder.encode(manifest),
                    at: existingManifestURL,
                    fileManager: fileManager
                )
            } catch {
                try? fileManager.removeItem(at: finalPayloadURL)
                return false
            }
            removeOldPayloads(
                keeping: payloadFilename,
                in: destinationDirectory,
                fileManager: fileManager
            )
            return true
        } catch {
            return false
        }
    }

    /// Removes only this source's owned directory. Moving it out of the live
    /// namespace first makes the visible removal atomic. A failed tombstone
    /// cleanup is reported and retried by the next locked store operation.
    @discardableResult
    static func remove(
        projectURL: URL,
        source: SourceIdentity,
        fileManager: FileManager = .default
    ) -> Bool {
        do {
            try validateSource(source)
        } catch {
            return false
        }
        accessLock.lock()
        defer { accessLock.unlock() }

        let directory = sourceDirectoryURL(projectURL: projectURL, source: source)
        do {
            try validateManagedPath(
                directory,
                projectURL: projectURL,
                fileManager: fileManager
            )
        } catch {
            return false
        }
        removeStoreOwnedOrphans(
            projectURL: projectURL,
            sourceDirectory: nil,
            fileManager: fileManager
        )
        guard fileManager.fileExists(atPath: directory.path) else { return true }
        let tombstone = rootDirectoryURL(projectURL: projectURL)
            .appendingPathComponent(".remove-\(sourceDigest(source))-\(UUID().uuidString)")
        do {
            try fileManager.moveItem(at: directory, to: tombstone)
            try fileManager.removeItem(at: tombstone)
            return true
        } catch {
            return false
        }
    }

    private static func validateSource(_ source: SourceIdentity) throws {
        guard !source.mediaIdentity.isEmpty,
              !source.audioTrackIdentity.isEmpty,
              isSHA256(source.originalMediaSHA256) else {
            throw StoreError.invalidSourceIdentity
        }
    }

    private static func isLive(
        payloadURL: URL,
        sourceMediaURL: URL,
        manifestURL: URL,
        manifest: Manifest,
        fileManager: FileManager
    ) -> Bool {
        guard fileManager.fileExists(atPath: sourceMediaURL.path),
              fileManager.fileExists(atPath: payloadURL.path),
              let liveManifestData = try? Data(contentsOf: manifestURL),
              let liveManifest = try? JSONDecoder().decode(
                Manifest.self,
                from: liveManifestData
              ),
              liveManifest == manifest,
              let sourceSHA = try? sha256(fileAt: sourceMediaURL),
              sourceSHA == manifest.source.originalMediaSHA256,
              let payloadSize = try? byteSize(of: payloadURL, fileManager: fileManager),
              payloadSize == manifest.payloadByteSize,
              let payloadSHA = try? sha256(fileAt: payloadURL),
              payloadSHA == manifest.payloadSHA256 else {
            return false
        }
        return true
    }

    private static func validate(
        _ metadata: AudioEnhancementDerivativeMetadata,
        source: SourceIdentity
    ) throws {
        let channelLayout = metadata.channelLayout
        guard channelLayout.channelCount == metadata.channelCount,
              channelLayout.channelCount > 0,
              channelLayout.orderedChannelLabels.isEmpty
                || channelLayout.orderedChannelLabels.count == channelLayout.channelCount else {
            throw StoreError.invalidChannelLayout
        }
        guard metadata.algorithmicDelayFrames >= 0 else {
            throw StoreError.invalidAlgorithmicDelay
        }
        guard metadata.schema == AudioEnhancementDerivativeMetadata.currentSchema,
              metadata.mediaIdentity == source.mediaIdentity,
              metadata.audioTrackIdentity == source.audioTrackIdentity,
              metadata.projectRevision == source.projectRevision,
              metadata.originalMediaSHA256 == source.originalMediaSHA256,
              metadata.engineID == metadata.settings.engine,
              metadata.settings.isValid,
              metadata.engineVersion == metadata.settings.processingVersion,
              metadata.outputCodec == .alac,
              metadata.outputContainer == .m4a,
              AudioEnhancementInputAdmission.supportedSampleRates.contains(metadata.sampleRate),
              metadata.input.sampleCount == metadata.output.sampleCount,
              metadata.output.sampleCount > 0,
              metadata.output.sampleCount.isMultiple(of: metadata.channelCount),
              metadata.processedFrameCount > 0,
              metadata.processingElapsedMilliseconds.isFinite,
              metadata.processingElapsedMilliseconds >= 0,
              isSHA256(metadata.derivativeSHA256) else {
            throw StoreError.derivativeMetadataMismatch
        }
    }

    private static func nextAvailableGeneration(
        after previous: UInt64?,
        directory: URL,
        fileManager: FileManager
    ) -> UInt64 {
        var generation = previous.flatMap { $0 < UInt64.max ? $0 + 1 : nil } ?? 1
        while fileManager.fileExists(
            atPath: directory.appendingPathComponent(
                payloadFilename(generation: generation)
            ).path
        ), generation < UInt64.max {
            generation += 1
        }
        return generation
    }

    private static func payloadFilename(generation: UInt64) -> String {
        "\(payloadFilenamePrefix)\(generation)\(payloadFilenameSuffix)"
    }

    private static func isManagedPayloadFilename(_ filename: String) -> Bool {
        guard filename.hasPrefix(payloadFilenamePrefix),
              filename.hasSuffix(payloadFilenameSuffix),
              filename.range(of: "/") == nil,
              filename.range(of: "\\") == nil else {
            return false
        }
        let value = filename
            .dropFirst(payloadFilenamePrefix.count)
            .dropLast(payloadFilenameSuffix.count)
        return UInt64(value).map { $0 > 0 } ?? false
    }

    private static func publishManifest(
        _ manifest: Manifest,
        data: Data,
        at destinationURL: URL,
        fileManager: FileManager
    ) throws {
        let stagedURL = destinationURL.deletingLastPathComponent()
            .appendingPathComponent(".\(manifestFilename).tmp-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: stagedURL) }
        try data.write(to: stagedURL)
        let readback = try Data(contentsOf: stagedURL)
        guard readback == data,
              (try? JSONDecoder().decode(Manifest.self, from: readback)) == manifest else {
            throw StoreError.publicationFailed
        }
        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagedURL)
        } else {
            try fileManager.moveItem(at: stagedURL, to: destinationURL)
        }
    }

    private static func restoreManifest(
        _ data: Data?,
        at destinationURL: URL,
        fileManager: FileManager
    ) throws {
        guard let data else {
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            return
        }
        let stagedURL = destinationURL.deletingLastPathComponent()
            .appendingPathComponent(".\(manifestFilename).rollback-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: stagedURL) }
        try data.write(to: stagedURL)
        guard try Data(contentsOf: stagedURL) == data else {
            throw StoreError.publicationFailed
        }
        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagedURL)
        } else {
            try fileManager.moveItem(at: stagedURL, to: destinationURL)
        }
    }

    private static func removeOldPayloads(
        keeping filename: String,
        in directory: URL,
        fileManager: FileManager
    ) {
        guard let filenames = try? fileManager.contentsOfDirectory(atPath: directory.path) else {
            return
        }
        for candidate in filenames
        where candidate != filename && isManagedPayloadFilename(candidate) {
            try? fileManager.removeItem(at: directory.appendingPathComponent(candidate))
        }
    }

    private static func validateManagedPath(
        _ candidate: URL,
        projectURL: URL,
        fileManager: FileManager
    ) throws {
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .standardizedFileURL
        let root = rootDirectoryURL(projectURL: projectURL).standardizedFileURL
        let candidate = candidate.standardizedFileURL
        guard isContained(root, in: assets),
              isContained(candidate, in: root) else {
            throw StoreError.unsafeProjectPath
        }

        var current = assets
        try rejectSymbolicLink(current, fileManager: fileManager)
        let relativeComponents = candidate.pathComponents
            .dropFirst(assets.pathComponents.count)
        for component in relativeComponents {
            current.appendPathComponent(component)
            try rejectSymbolicLink(current, fileManager: fileManager)
        }

        let resolvedAssets = assets.resolvingSymlinksInPath()
        let resolvedRoot = root.resolvingSymlinksInPath()
        let resolvedCandidate = candidate.resolvingSymlinksInPath()
        guard isContained(resolvedRoot, in: resolvedAssets),
              isContained(resolvedCandidate, in: resolvedRoot) else {
            throw StoreError.unsafeProjectPath
        }
    }

    private static func rejectSymbolicLink(
        _ url: URL,
        fileManager: FileManager
    ) throws {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path) else {
            return
        }
        if attributes[.type] as? FileAttributeType == .typeSymbolicLink {
            throw StoreError.unsafeProjectPath
        }
    }

    private static func isContained(_ candidate: URL, in directory: URL) -> Bool {
        let candidateComponents = canonicalPath(candidate).pathComponents
        let directoryComponents = canonicalPath(directory).pathComponents
        guard candidateComponents.count >= directoryComponents.count else { return false }
        return candidateComponents.prefix(directoryComponents.count)
            .elementsEqual(directoryComponents)
    }

    private static func canonicalPath(_ url: URL) -> URL {
        var existingAncestor = url.standardizedFileURL
        var missingComponents: [String] = []
        while existingAncestor.pathComponents.count > 1,
              !FileManager.default.fileExists(atPath: existingAncestor.path) {
            missingComponents.append(existingAncestor.lastPathComponent)
            existingAncestor.deleteLastPathComponent()
        }
        var resolved = existingAncestor.resolvingSymlinksInPath().standardizedFileURL
        for component in missingComponents.reversed() {
            resolved.appendPathComponent(component)
        }
        return resolved.standardizedFileURL
    }

    private static func removeStoreOwnedOrphans(
        projectURL: URL,
        sourceDirectory: URL?,
        fileManager: FileManager
    ) {
        let root = rootDirectoryURL(projectURL: projectURL)
        if let entries = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil
        ) {
            for entry in entries where entry.lastPathComponent.hasPrefix(".remove-") {
                guard (try? validateManagedPath(
                    entry,
                    projectURL: projectURL,
                    fileManager: fileManager
                )) != nil else {
                    continue
                }
                try? fileManager.removeItem(at: entry)
            }
        }

        guard let sourceDirectory,
              let entries = try? fileManager.contentsOfDirectory(
                at: sourceDirectory,
                includingPropertiesForKeys: nil
              ) else {
            return
        }
        let activePayload = (try? Data(
            contentsOf: sourceDirectory.appendingPathComponent(manifestFilename)
        )).flatMap { try? JSONDecoder().decode(Manifest.self, from: $0) }?
            .payloadFilename
        for entry in entries {
            let name = entry.lastPathComponent
            let isTemporary = name.hasPrefix(".\(manifestFilename).tmp-")
                || (name.hasPrefix(".\(payloadFilenamePrefix)") && name.contains(".tmp-"))
            let isOrphanedPayload = activePayload.map {
                isManagedPayloadFilename(name) && name != $0
            } ?? false
            guard isTemporary || isOrphanedPayload else { continue }
            guard (try? validateManagedPath(
                entry,
                projectURL: projectURL,
                fileManager: fileManager
            )) != nil else {
                continue
            }
            try? fileManager.removeItem(at: entry)
        }
    }

    private static func sourceDigest(_ source: SourceIdentity) -> String {
        let identity = Data(
            "\(source.mediaIdentity)\u{0}\(source.audioTrackIdentity)\u{0}\(source.projectRevision)\u{0}\(source.originalMediaSHA256)".utf8
        )
        return SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256(fileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while try autoreleasepool(invoking: { () throws -> Bool in
            guard let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty else {
                return false
            }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func byteSize(of url: URL, fileManager: FileManager) throws -> Int {
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber else {
            throw StoreError.derivativeReadFailed
        }
        return size.intValue
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy(\.isHexDigit)
    }

    private static var sortedJSONEncoder: JSONEncoder {
        TaptionJSONFileStore.makeEncoder(.compactSortedUnescaped)
    }
}
