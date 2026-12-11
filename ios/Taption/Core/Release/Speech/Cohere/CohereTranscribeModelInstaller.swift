import Foundation
import TaptionFileSupportKit

/// Download, verify, install and delete a Cohere Transcribe checkpoint's
/// pinned artifact set (CTR1208A03).
///
/// Same rules as `SpeakerDiarizationEngineModelInstaller`: app container only,
/// free-space preflight for this checkpoint's own size before the first byte,
/// per-file verification before anything is published, no resume, and delete
/// reclaims the whole set. The SDK's own download path is never called; it is
/// only ever handed the directory this type verified.
nonisolated enum CohereTranscribeModelInstaller {
    enum InstallError: LocalizedError, Equatable {
        case notDownloadable
        case manifestTampered
        case insufficientSpace(shortfallBytes: Int64)
        case downloadFailed(path: String)
        case verificationFailed(String)
        case cancelled

        var errorDescription: String? {
            switch self {
            case .notDownloadable, .manifestTampered, .verificationFailed:
                return AppUIStrings.cohereDownloadVerificationFailedMessage
            case .insufficientSpace:
                return AppUIStrings.cohereDownloadSpaceMessage
            case .downloadFailed:
                return AppUIStrings.cohereDownloadFailedMessage
            case .cancelled:
                return AppUIStrings.cohereDownloadCancelledMessage
            }
        }

        /// Stable, non-localized category for `logAutomation`.
        var logCategory: String {
            switch self {
            case .notDownloadable: return "not_downloadable"
            case .manifestTampered: return "manifest_tampered"
            case .insufficientSpace: return "insufficient_space"
            case .downloadFailed: return "download_failed"
            case .verificationFailed: return "verification_failed"
            case .cancelled: return "cancelled"
            }
        }
    }

    /// Fetches one pinned file to a temporary location. Tests inject a
    /// stand-in; nothing in the test suite reaches the network.
    typealias FileFetcher = @Sendable (
        _ url: URL,
        _ onBytes: @escaping @Sendable (Int64) -> Void
    ) async throws -> URL

    // MARK: - Locations

    static func baseURL(fileManager: FileManager = .default) -> URL {
        TaptionFileSystemRootLocator.url(
            for: .applicationSupportThenTemporary,
            appendingPathComponents: ["CohereTranscribeModels"],
            fileManager: fileManager
        )
    }

    static func installDirectoryURL(
        for id: CohereTranscribeModelID,
        baseURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> URL {
        (baseURL ?? self.baseURL(fileManager: fileManager))
            .appendingPathComponent(id.rawValue, isDirectory: true)
    }

    /// Directory the pinned files land in, and the one handed to the SDK.
    static func artifactDirectoryURL(
        for id: CohereTranscribeModelID,
        baseURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> URL {
        let root = installDirectoryURL(for: id, baseURL: baseURL, fileManager: fileManager)
        guard let manifest = CohereTranscribeArtifacts.manifest(for: id) else { return root }
        return root.appendingPathComponent(manifest.modelSubdirectory, isDirectory: true)
    }

    /// Free bytes on the volume that owns the model store; `nil` when the
    /// sample is unavailable, which callers treat as "unknown, proceed".
    static func availableByteCount(
        baseURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Int64? {
        var probeURL = (baseURL ?? self.baseURL(fileManager: fileManager)).standardizedFileURL
        while !fileManager.fileExists(atPath: probeURL.path), probeURL.pathComponents.count > 1 {
            probeURL = probeURL.deletingLastPathComponent()
        }
        return (try? probeURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
    }

    /// Revision-pinned URL of one file. Unlike the speaker model's repository,
    /// these keep each precision in a folder of the repository itself, so the
    /// folder is part of the remote path as well as of the local one.
    static func downloadURL(
        for entry: SpeakerDiarizationEngineArtifactEntry,
        in manifest: SpeakerDiarizationEngineArtifactManifest
    ) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "huggingface.co"
        components.path = "/\(manifest.repository)/resolve/\(manifest.revision)/"
            + "\(manifest.modelSubdirectory)/\(entry.relativePath)"
        return components.url
    }

    // MARK: - State

    /// Presence and size of every pinned file. Cheap enough for a settings
    /// screen; the digests are checked when the set is installed and again
    /// right before a run (`verifiedArtifactDirectory`).
    static func installState(
        for id: CohereTranscribeModelID,
        baseURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> WhisperRecognitionModelInstallState {
        guard let manifest = CohereTranscribeArtifacts.manifest(for: id) else { return .missing }
        let directoryURL = artifactDirectoryURL(for: id, baseURL: baseURL, fileManager: fileManager)
        for entry in manifest.entries {
            let fileURL = directoryURL.appendingPathComponent(entry.relativePath, isDirectory: false)
            let size = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
            guard size == entry.byteCount else { return .missing }
        }
        return .installed
    }

    /// Full per-file digest verification. Returns the directory only when
    /// every pinned file matches; a run never loads anything else.
    static func verifiedArtifactDirectory(
        for id: CohereTranscribeModelID,
        baseURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> URL? {
        guard let manifest = CohereTranscribeArtifacts.manifest(for: id) else { return nil }
        let directoryURL = artifactDirectoryURL(for: id, baseURL: baseURL, fileManager: fileManager)
        guard SpeakerDiarizationEngineArtifactVerifier.verify(
            manifest: manifest,
            installedAt: directoryURL,
            fileManager: fileManager
        ) == .verified else {
            return nil
        }
        return directoryURL
    }

    @discardableResult
    static func delete(
        _ id: CohereTranscribeModelID,
        baseURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Bool {
        let directoryURL = installDirectoryURL(for: id, baseURL: baseURL, fileManager: fileManager)
        guard fileManager.fileExists(atPath: directoryURL.path) else { return true }
        return (try? fileManager.removeItem(at: directoryURL)) != nil
    }

    // MARK: - Download

    /// Fetches the pinned files into a staging directory, verifies the whole
    /// set, then publishes it with one move. `onProgress` receives 0…1 by
    /// bytes over the manifest total, including inside a large file.
    ///
    /// `@concurrent`: the caller is a main-actor task, and hashing a multi-GB
    /// checkpoint plus the moves must not run on the main actor.
    @concurrent
    static func download(
        _ id: CohereTranscribeModelID,
        baseURL: URL? = nil,
        fileManager: FileManager = .default,
        availableByteCount: Int64?? = nil,
        fetch: FileFetcher = CohereTranscribeModelInstaller.urlSessionFetcher,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        guard let manifest = CohereTranscribeArtifacts.manifest(for: id) else {
            throw InstallError.notDownloadable
        }
        guard manifest.entriesAreWellFormed, manifest.manifestDigestIsIntact else {
            throw InstallError.manifestTampered
        }
        let freeBytes = availableByteCount
            ?? self.availableByteCount(baseURL: baseURL, fileManager: fileManager)
        if let shortfall = CohereTranscribeStartPolicy.downloadSpaceShortfallBytes(
            for: id,
            availableByteCount: freeBytes
        ) {
            throw InstallError.insufficientSpace(shortfallBytes: shortfall)
        }

        let installURL = installDirectoryURL(for: id, baseURL: baseURL, fileManager: fileManager)
        let parentURL = installURL.deletingLastPathComponent()
        let stagingPrefix = ".staging-\(id.rawValue)-"
        removeStaleStagingDirectories(in: parentURL, prefix: stagingPrefix, fileManager: fileManager)
        let stagingURL = parentURL
            .appendingPathComponent(stagingPrefix + UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: true)

        let totalBytes = Double(max(1, manifest.totalByteCount))
        var completedBytes: Int64 = 0
        do {
            for entry in manifest.entries {
                if Task.isCancelled { throw InstallError.cancelled }
                guard let url = downloadURL(for: entry, in: manifest) else {
                    throw InstallError.downloadFailed(path: entry.relativePath)
                }
                let base = completedBytes
                let entryBytes = Int64(entry.byteCount)
                let temporaryURL: URL
                do {
                    temporaryURL = try await fetch(url) { received in
                        let clamped = min(max(0, received), entryBytes)
                        onProgress?(min(1, Double(base + clamped) / totalBytes))
                    }
                } catch is CancellationError {
                    throw InstallError.cancelled
                } catch let urlError as URLError where urlError.code == .cancelled {
                    throw InstallError.cancelled
                } catch let installError as InstallError {
                    throw installError
                } catch {
                    throw InstallError.downloadFailed(path: entry.relativePath)
                }
                let destinationURL = stagingURL
                    .appendingPathComponent(manifest.modelSubdirectory, isDirectory: true)
                    .appendingPathComponent(entry.relativePath, isDirectory: false)
                do {
                    try fileManager.createDirectory(
                        at: destinationURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try? fileManager.removeItem(at: destinationURL)
                    try fileManager.moveItem(at: temporaryURL, to: destinationURL)
                } catch {
                    // The fetched file lives outside staging; do not leak it.
                    try? fileManager.removeItem(at: temporaryURL)
                    throw error
                }
                completedBytes += entryBytes
                onProgress?(min(1, Double(completedBytes) / totalBytes))
            }
            if Task.isCancelled { throw InstallError.cancelled }

            let outcome = SpeakerDiarizationEngineArtifactVerifier.verify(
                manifest: manifest,
                installedAt: stagingURL
                    .appendingPathComponent(manifest.modelSubdirectory, isDirectory: true),
                fileManager: fileManager
            )
            guard outcome == .verified else {
                throw InstallError.verificationFailed(String(describing: outcome))
            }

            try? fileManager.removeItem(at: installURL)
            try fileManager.createDirectory(at: parentURL, withIntermediateDirectories: true)
            try fileManager.moveItem(at: stagingURL, to: installURL)
            onProgress?(1)
            return installURL
        } catch {
            // Fail clean: never leave a half-written artifact set behind.
            try? fileManager.removeItem(at: stagingURL)
            throw error
        }
    }

    /// Production fetcher: one `URLSession` download per file, reporting the
    /// bytes received so far for that file.
    static let urlSessionFetcher: FileFetcher = { url, onBytes in
        let observer = DownloadProgressObserver(onBytes: onBytes)
        defer { observer.invalidate() }
        let (temporaryURL, response) = try await URLSession.shared.download(
            from: url,
            delegate: observer
        )
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw InstallError.downloadFailed(path: url.lastPathComponent)
        }
        return temporaryURL
    }

    /// A staging directory survives only when the process died mid-install.
    /// Removes exactly `<prefix><UUID>` siblings and nothing else.
    private static func removeStaleStagingDirectories(
        in parentURL: URL,
        prefix: String,
        fileManager: FileManager
    ) {
        let names = (try? fileManager.contentsOfDirectory(atPath: parentURL.path)) ?? []
        for name in names where name.hasPrefix(prefix)
            && UUID(uuidString: String(name.dropFirst(prefix.count))) != nil {
            try? fileManager.removeItem(
                at: parentURL.appendingPathComponent(name, isDirectory: true)
            )
        }
    }
}

/// Reports received bytes of one download task through the task's `Progress`.
private final class DownloadProgressObserver: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onBytes: @Sendable (Int64) -> Void
    private let lock = NSLock()
    private var observation: NSKeyValueObservation?

    init(onBytes: @escaping @Sendable (Int64) -> Void) {
        self.onBytes = onBytes
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let onBytes = self.onBytes
        let observation = task.progress.observe(\.completedUnitCount) { progress, _ in
            onBytes(progress.completedUnitCount)
        }
        lock.withLock { self.observation = observation }
    }

    func invalidate() {
        lock.withLock {
            observation?.invalidate()
            observation = nil
        }
    }
}
