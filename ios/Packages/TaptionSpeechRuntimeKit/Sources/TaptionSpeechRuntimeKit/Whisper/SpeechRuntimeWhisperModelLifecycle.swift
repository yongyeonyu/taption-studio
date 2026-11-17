import Foundation

public typealias SpeechRuntimeWhisperModelDownloader = @Sendable (
    SpeechRuntimeModelDescriptor,
    URL
) async throws -> URL

public struct SpeechRuntimeModelArtifactReadback: Codable, Equatable, Sendable {
    public let modelID: SpeechRuntimeModelID
    public let localURL: URL
    public let runtimeVariant: String
    public let modelRepository: String
    public let checksum: String
    public let byteCount: Int
    public let checksumSource: String

    public init(
        modelID: SpeechRuntimeModelID,
        localURL: URL,
        runtimeVariant: String,
        modelRepository: String,
        checksum: String,
        byteCount: Int,
        checksumSource: String = SpeechRuntimeModelStore.artifactDigestSource
    ) {
        self.modelID = modelID
        self.localURL = localURL
        self.runtimeVariant = runtimeVariant
        self.modelRepository = modelRepository
        self.checksum = checksum
        self.byteCount = byteCount
        self.checksumSource = checksumSource
    }
}

public enum SpeechRuntimeWhisperModelLifecycleError: Error, Equatable, Sendable {
    case unknownModel
    case systemManagedModel
    case unsupportedRuntimeVariant(String)
    case artifactManifestMissing(String)
    case invalidContainer
    case modelNotInstalled
    case downloadFailed(String)
    case artifactEmpty
    case artifactIntegrityMismatch(
        expectedChecksum: String?,
        actualChecksum: String,
        expectedByteCount: Int?,
        actualByteCount: Int
    )
    case invalidInstallInfo
    case publishFailed
    case deleteFailed
    case cancelled
}

/// Owns the on-device Whisper artifact lifecycle. The downloader is injected
/// so the package can verify a real WhisperKit download and test the complete
/// lifecycle without network access or model weights.
public actor SpeechRuntimeWhisperModelLifecycle {
    public static let installInfoFilename = "taption-speech-runtime-install.json"

    private struct InstallInfo: Codable, Equatable, Sendable {
        let modelID: SpeechRuntimeModelID
        let runtimeVariant: String
        let modelRepository: String
        let checksum: String
        let byteCount: Int
        let checksumAlgorithm: String
    }

    private let containerURL: URL
    private let store: SpeechRuntimeModelStore
    private let fileManager: FileManager
    private let downloader: SpeechRuntimeWhisperModelDownloader

    public init(
        containerURL: URL,
        store: SpeechRuntimeModelStore = SpeechRuntimeModelStore(),
        fileManager: FileManager = .default,
        downloader: @escaping SpeechRuntimeWhisperModelDownloader = SpeechRuntimeWhisperModelLifecycle.defaultDownloader
    ) {
        self.containerURL = containerURL.standardizedFileURL
        self.store = store
        self.fileManager = fileManager
        self.downloader = downloader
    }

    public static func defaultDownloader(
        _ descriptor: SpeechRuntimeModelDescriptor,
        _ stagingDirectory: URL
    ) async throws -> URL {
        let downloadDirectory = stagingDirectory.appendingPathComponent("download", isDirectory: true)
        try FileManager.default.createDirectory(
            at: downloadDirectory,
            withIntermediateDirectories: true
        )
        return try await SpeechRuntimeDecoder.downloadModel(
            variant: descriptor.runtimeVariant,
            downloadBase: downloadDirectory,
            repository: descriptor.modelRepository,
            revision: descriptor.revision
        )
    }

    public func record(for modelID: SpeechRuntimeModelID) async -> SpeechRuntimeModelRecord {
        await store.record(for: modelID)
    }

    /// Downloads and verifies an artifact at a caller-owned model root without
    /// changing that root's layout or sidecar format. This is the app-adapter
    /// seam for existing WhisperKit stores; the package still owns the actual
    /// download, checksum, size and pinned-manifest lifecycle.
    public func downloadAndVerify(
        _ modelID: SpeechRuntimeModelID,
        downloadBase: URL,
        allowsUnsupportedRuntimeVariantForProof: Bool = false,
        excludingRelativePaths: Set<String> = []
    ) async throws -> SpeechRuntimeModelArtifactReadback {
        guard let descriptor = SpeechRuntimeModelCatalog.descriptor(for: modelID) else {
            throw SpeechRuntimeWhisperModelLifecycleError.unknownModel
        }
        guard descriptor.gate != .systemManaged else {
            throw SpeechRuntimeWhisperModelLifecycleError.systemManagedModel
        }
        guard descriptor.isRuntimeDownloadSupported
                || allowsUnsupportedRuntimeVariantForProof else {
            throw SpeechRuntimeWhisperModelLifecycleError.unsupportedRuntimeVariant(
                descriptor.runtimeVariant
            )
        }
        try validateRoot(downloadBase)
        try Task.checkCancellation()
        await store.markDownloading(modelID)
        var downloadedArtifactURL: URL?
        do {
            try fileManager.createDirectory(
                at: downloadBase,
                withIntermediateDirectories: true
            )
            let artifactURL = try await downloader(descriptor, downloadBase)
                .standardizedFileURL
                .resolvingSymlinksInPath()
            let resolvedDownloadBase = downloadBase.standardizedFileURL
                .resolvingSymlinksInPath()
            guard artifactURL.path.hasPrefix(resolvedDownloadBase.path + "/") else {
                throw SpeechRuntimeWhisperModelLifecycleError.downloadFailed(
                    "artifact_outside_download_root"
                )
            }
            downloadedArtifactURL = artifactURL
            try Task.checkCancellation()
            let readback = try verifiedArtifact(
                modelID: modelID,
                descriptor: descriptor,
                artifactURL: artifactURL,
                excludingRelativePaths: excludingRelativePaths
            )
            await store.markInstalled(
                modelID,
                localURL: artifactURL,
                checksum: readback.checksum
            )
            return readback
        } catch is CancellationError {
            await store.delete(modelID)
            throw SpeechRuntimeWhisperModelLifecycleError.cancelled
        } catch let error as SpeechRuntimeWhisperModelLifecycleError {
            if case .artifactIntegrityMismatch = error,
               let downloadedArtifactURL {
                try? fileManager.removeItem(at: downloadedArtifactURL)
            }
            await store.delete(modelID)
            throw error
        } catch {
            await store.delete(modelID)
            throw SpeechRuntimeWhisperModelLifecycleError.downloadFailed(
                String(describing: error)
            )
        }
    }

    public func deleteArtifact(
        _ modelID: SpeechRuntimeModelID,
        at artifactURL: URL?
    ) async throws {
        if let artifactURL {
            try validateRoot(artifactURL)
            if fileManager.fileExists(atPath: artifactURL.path) {
                do {
                    try fileManager.removeItem(at: artifactURL)
                } catch {
                    throw SpeechRuntimeWhisperModelLifecycleError.deleteFailed
                }
            }
        }
        await store.delete(modelID)
    }

    public func install(
        _ modelID: SpeechRuntimeModelID
    ) async throws -> SpeechRuntimeModelArtifactReadback {
        guard let descriptor = SpeechRuntimeModelCatalog.descriptor(for: modelID) else {
            throw SpeechRuntimeWhisperModelLifecycleError.unknownModel
        }
        guard descriptor.gate != .systemManaged else {
            throw SpeechRuntimeWhisperModelLifecycleError.systemManagedModel
        }
        guard descriptor.isRuntimeDownloadSupported else {
            throw SpeechRuntimeWhisperModelLifecycleError.unsupportedRuntimeVariant(
                descriptor.runtimeVariant
            )
        }
        try validateContainer()
        try Task.checkCancellation()

        let installURL = installDirectoryURL(for: modelID)
        let stagingDirectory = containerURL.appendingPathComponent(
            ".staging-\(modelID.rawValue)-\(UUID().uuidString)",
            isDirectory: true
        )
        await store.markDownloading(modelID)
        do {
            try fileManager.createDirectory(
                at: stagingDirectory,
                withIntermediateDirectories: true
            )
            let downloadedURL = try await downloader(descriptor, stagingDirectory)
            try Task.checkCancellation()
            let artifactURL = try materialize(
                downloadedURL,
                in: stagingDirectory
            )
            let readback = try verifiedArtifact(
                modelID: modelID,
                descriptor: descriptor,
                artifactURL: artifactURL
            )
            try writeInstallInfo(readback, at: artifactURL)
            try publish(artifactURL, to: installURL)
            let published = try verifiedInstall(
                modelID: modelID,
                descriptor: descriptor,
                installURL: installURL
            )
            await store.markInstalled(
                modelID,
                localURL: installURL,
                checksum: published.checksum
            )
            try? fileManager.removeItem(at: stagingDirectory)
            return published
        } catch is CancellationError {
            try? fileManager.removeItem(at: stagingDirectory)
            await store.delete(modelID)
            throw SpeechRuntimeWhisperModelLifecycleError.cancelled
        } catch let error as SpeechRuntimeWhisperModelLifecycleError {
            try? fileManager.removeItem(at: stagingDirectory)
            await store.delete(modelID)
            throw error
        } catch {
            try? fileManager.removeItem(at: stagingDirectory)
            await store.delete(modelID)
            throw SpeechRuntimeWhisperModelLifecycleError.downloadFailed(
                String(describing: error)
            )
        }
    }

    public func readback(
        _ modelID: SpeechRuntimeModelID,
        at localURL: URL? = nil
    ) async throws -> SpeechRuntimeModelArtifactReadback {
        guard let descriptor = SpeechRuntimeModelCatalog.descriptor(for: modelID) else {
            throw SpeechRuntimeWhisperModelLifecycleError.unknownModel
        }
        guard descriptor.gate != .systemManaged else {
            throw SpeechRuntimeWhisperModelLifecycleError.systemManagedModel
        }
        let installURL = (localURL ?? installDirectoryURL(for: modelID)).standardizedFileURL
        let result = try verifiedInstall(
            modelID: modelID,
            descriptor: descriptor,
            installURL: installURL
        )
        await store.markInstalled(
            modelID,
            localURL: installURL,
            checksum: result.checksum,
            checksumSource: result.checksumSource
        )
        return result
    }

    public func delete(_ modelID: SpeechRuntimeModelID) async throws {
        try validateContainer()
        let installURL = installDirectoryURL(for: modelID)
        guard !fileManager.fileExists(atPath: installURL.path) else {
            do {
                try fileManager.removeItem(at: installURL)
            } catch {
                throw SpeechRuntimeWhisperModelLifecycleError.deleteFailed
            }
            await store.delete(modelID)
            return
        }
        await store.delete(modelID)
    }

    public func installDirectoryURL(for modelID: SpeechRuntimeModelID) -> URL {
        containerURL.appendingPathComponent(modelID.rawValue, isDirectory: true)
    }

    private func validateContainer() throws {
        try validateRoot(containerURL)
    }

    private func validateRoot(_ url: URL) throws {
        let path = url.standardizedFileURL.path
        guard !path.isEmpty,
              path != "/",
              path != "/private",
              path != "/var" else {
            throw SpeechRuntimeWhisperModelLifecycleError.invalidContainer
        }
    }

    private func materialize(_ downloadedURL: URL, in stagingDirectory: URL) throws -> URL {
        let downloadedURL = downloadedURL.standardizedFileURL
        let stagingDirectory = stagingDirectory.standardizedFileURL
        let artifactURL = stagingDirectory.appendingPathComponent("artifact", isDirectory: true)
        guard fileManager.fileExists(atPath: downloadedURL.path),
              downloadedURL != stagingDirectory else {
            throw SpeechRuntimeWhisperModelLifecycleError.downloadFailed(
                "missing_or_invalid_download_directory"
            )
        }
        try? fileManager.removeItem(at: artifactURL)
        do {
            try fileManager.moveItem(at: downloadedURL, to: artifactURL)
        } catch {
            do {
                try fileManager.copyItem(at: downloadedURL, to: artifactURL)
            } catch {
                throw SpeechRuntimeWhisperModelLifecycleError.downloadFailed(
                    "materialize_failed"
                )
            }
        }
        return artifactURL
    }

    private func verifiedArtifact(
        modelID: SpeechRuntimeModelID,
        descriptor: SpeechRuntimeModelDescriptor,
        artifactURL: URL,
        excludingRelativePaths: Set<String> = [
            SpeechRuntimeWhisperModelLifecycle.installInfoFilename
        ]
    ) throws -> SpeechRuntimeModelArtifactReadback {
        if descriptor.gate == .blockedUntilManifestProof,
           (descriptor.checksum == nil
                || descriptor.expectedByteCount == nil
                || descriptor.checksumAlgorithm != SpeechRuntimeModelCatalog.checksumAlgorithm) {
            throw SpeechRuntimeWhisperModelLifecycleError.artifactManifestMissing(
                descriptor.runtimeVariant
            )
        }
        let (checksum, byteCount) = try artifactDigest(
            at: artifactURL,
            excludingRelativePaths: excludingRelativePaths
        )
        guard !checksum.isEmpty, byteCount > 0 else {
            throw SpeechRuntimeWhisperModelLifecycleError.artifactEmpty
        }
        if descriptor.checksum != nil || descriptor.expectedByteCount != nil {
            guard descriptor.checksum == checksum,
                  descriptor.expectedByteCount == byteCount else {
                throw SpeechRuntimeWhisperModelLifecycleError.artifactIntegrityMismatch(
                    expectedChecksum: descriptor.checksum,
                    actualChecksum: checksum,
                    expectedByteCount: descriptor.expectedByteCount,
                    actualByteCount: byteCount
                )
            }
        }
        return SpeechRuntimeModelArtifactReadback(
            modelID: modelID,
            localURL: artifactURL,
            runtimeVariant: descriptor.runtimeVariant,
            modelRepository: descriptor.modelRepository,
            checksum: checksum,
            byteCount: byteCount
        )
    }

    private func verifiedInstall(
        modelID: SpeechRuntimeModelID,
        descriptor: SpeechRuntimeModelDescriptor,
        installURL: URL
    ) throws -> SpeechRuntimeModelArtifactReadback {
        guard fileManager.fileExists(atPath: installURL.path) else {
            throw SpeechRuntimeWhisperModelLifecycleError.modelNotInstalled
        }
        let infoURL = installURL.appendingPathComponent(Self.installInfoFilename)
        guard let data = try? Data(contentsOf: infoURL),
              let info = try? JSONDecoder().decode(InstallInfo.self, from: data),
              info.modelID == modelID,
              info.runtimeVariant == descriptor.runtimeVariant,
              info.modelRepository == descriptor.modelRepository,
              info.checksumAlgorithm == SpeechRuntimeModelCatalog.checksumAlgorithm else {
            throw SpeechRuntimeWhisperModelLifecycleError.invalidInstallInfo
        }
        let readback = try verifiedArtifact(
            modelID: modelID,
            descriptor: descriptor,
            artifactURL: installURL
        )
        guard info.checksum == readback.checksum,
              info.byteCount == readback.byteCount else {
            throw SpeechRuntimeWhisperModelLifecycleError.artifactIntegrityMismatch(
                expectedChecksum: info.checksum,
                actualChecksum: readback.checksum,
                expectedByteCount: info.byteCount,
                actualByteCount: readback.byteCount
            )
        }
        return SpeechRuntimeModelArtifactReadback(
            modelID: readback.modelID,
            localURL: readback.localURL,
            runtimeVariant: readback.runtimeVariant,
            modelRepository: readback.modelRepository,
            checksum: readback.checksum,
            byteCount: readback.byteCount,
            checksumSource: SpeechRuntimeModelStore.artifactDigestSource
        )
    }

    private func artifactDigest(
        at artifactURL: URL,
        excludingRelativePaths: Set<String> = [
            SpeechRuntimeWhisperModelLifecycle.installInfoFilename
        ]
    ) throws -> (String, Int) {
        return (
            try SpeechRuntimeModelChecksum.digest(
                for: artifactURL,
                excludingRelativePaths: excludingRelativePaths
            ),
            try SpeechRuntimeModelChecksum.byteCount(
                for: artifactURL,
                excludingRelativePaths: excludingRelativePaths
            )
        )
    }

    private func writeInstallInfo(
        _ readback: SpeechRuntimeModelArtifactReadback,
        at artifactURL: URL
    ) throws {
        let info = InstallInfo(
            modelID: readback.modelID,
            runtimeVariant: readback.runtimeVariant,
            modelRepository: readback.modelRepository,
            checksum: readback.checksum,
            byteCount: readback.byteCount,
            checksumAlgorithm: SpeechRuntimeModelCatalog.checksumAlgorithm
        )
        let data = try JSONEncoder().encode(info)
        try data.write(
            to: artifactURL.appendingPathComponent(Self.installInfoFilename),
            options: [.atomic]
        )
    }

    private func publish(_ artifactURL: URL, to installURL: URL) throws {
        let parentURL = installURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: parentURL, withIntermediateDirectories: true)
        do {
            if fileManager.fileExists(atPath: installURL.path) {
                _ = try fileManager.replaceItemAt(installURL, withItemAt: artifactURL)
            } else {
                try fileManager.moveItem(at: artifactURL, to: installURL)
            }
        } catch {
            throw SpeechRuntimeWhisperModelLifecycleError.publishFailed
        }
    }
}
