import Foundation
import TaptionFileSupportKit

/// Download, verify, install and delete a diarization engine's pinned artifact
/// set.
///
/// Shape deliberately mirrors the Whisper menu's model storage: app-container
/// only, free-space preflight before the first byte, per-file verification
/// before anything is published, and delete that reclaims the whole set. One
/// deliberate difference from a generic downloader — **no resume**. A partially
/// written CoreML artifact that survives a crash and is later "resumed" is the
/// exact failure mode digest pinning exists to prevent, so a cancelled or failed
/// run throws its staging directory away and starts clean.
nonisolated enum SpeakerDiarizationEngineModelInstaller {
    enum InstallError: LocalizedError, Equatable {
        case notDownloadable
        case manifestTampered
        case insufficientSpace(shortfallBytes: Int64)
        case downloadFailed(path: String)
        case verificationFailed(String)
        case cancelled

        /// Shipping copy comes from the localization catalog, never from this
        /// file. The associated values (path, detail, shortfall) stay in the
        /// case so the automation log can carry the technical fact without
        /// putting a file path in front of the user.
        var errorDescription: String? {
            switch self {
            case .notDownloadable, .manifestTampered, .verificationFailed:
                return AppUIStrings.speakerEngineModelVerificationFailedMessage
            case .insufficientSpace:
                return AppUIStrings.speakerEngineDownloadSpaceMessage
            case .downloadFailed:
                return AppUIStrings.speakerEngineDownloadFailedMessage
            case .cancelled:
                return AppUIStrings.speakerEngineDownloadCancelledMessage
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

    // MARK: - Locations

    static func baseURL(fileManager: FileManager = .default) -> URL {
        TaptionFileSystemRootLocator.url(
            for: .applicationSupportThenTemporary,
            appendingPathComponents: ["SpeakerDiarizationModels"],
            fileManager: fileManager
        )
    }

    /// Root handed to the engine SDK. Its child is the repo folder.
    static func installDirectoryURL(
        for id: SpeakerDiarizationEngineID,
        fileManager: FileManager = .default
    ) -> URL {
        baseURL(fileManager: fileManager)
            .appendingPathComponent(id.rawValue, isDirectory: true)
    }

    /// Directory the pinned files actually land in.
    static func artifactDirectoryURL(
        for id: SpeakerDiarizationEngineID,
        fileManager: FileManager = .default
    ) -> URL {
        let root = installDirectoryURL(for: id, fileManager: fileManager)
        guard let manifest = SpeakerDiarizationEngineArtifacts.manifest(for: id) else {
            return root
        }
        return root.appendingPathComponent(manifest.modelSubdirectory, isDirectory: true)
    }

    /// Free bytes on the volume that owns the model store. `nil` when the sample
    /// is unavailable, which callers treat as "unknown, proceed" — same contract
    /// as `whisperMenuModelStoreAvailableByteCount`.
    static func availableByteCount(fileManager: FileManager = .default) -> Int64? {
        var probeURL = baseURL(fileManager: fileManager).standardizedFileURL
        while !fileManager.fileExists(atPath: probeURL.path), probeURL.pathComponents.count > 1 {
            probeURL = probeURL.deletingLastPathComponent()
        }
        return (try? probeURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage
    }

    // MARK: - State

    /// Install state read from disk, never from a cached flag: a model the user
    /// deleted through Settings › iPhone Storage has to read as missing.
    static func installState(
        for id: SpeakerDiarizationEngineID,
        fileManager: FileManager = .default
    ) -> WhisperRecognitionModelInstallState {
        guard let manifest = SpeakerDiarizationEngineArtifacts.manifest(for: id) else {
            // Bundled engine: nothing to install, nothing to verify.
            return .installed
        }
        let directoryURL = artifactDirectoryURL(for: id, fileManager: fileManager)
        guard fileManager.fileExists(atPath: directoryURL.path) else { return .missing }
        return SpeakerDiarizationEngineArtifactVerifier.verify(
            manifest: manifest,
            installedAt: directoryURL,
            fileManager: fileManager
        ) == .verified ? .installed : .missing
    }

    @discardableResult
    static func delete(
        _ id: SpeakerDiarizationEngineID,
        fileManager: FileManager = .default
    ) -> Bool {
        let directoryURL = installDirectoryURL(for: id, fileManager: fileManager)
        guard fileManager.fileExists(atPath: directoryURL.path) else { return true }
        return (try? fileManager.removeItem(at: directoryURL)) != nil
    }

    // MARK: - Download

    /// Fetches one file at a time into a staging directory, verifies the whole
    /// set, then publishes it atomically.
    ///
    /// `onProgress` receives 0…1 by downloaded bytes over the manifest total, so
    /// the picker can show the same percentage shape the STT model rows use.
    static func download(
        _ id: SpeakerDiarizationEngineID,
        session: URLSession = .shared,
        fileManager: FileManager = .default,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        guard let manifest = SpeakerDiarizationEngineArtifacts.manifest(for: id) else {
            throw InstallError.notDownloadable
        }
        guard manifest.entriesAreWellFormed, manifest.manifestDigestIsIntact else {
            throw InstallError.manifestTampered
        }
        if let shortfall = SpeakerDiarizationEngineStartPolicy.downloadSpaceShortfallBytes(
            for: id,
            availableByteCount: availableByteCount(fileManager: fileManager)
        ) {
            throw InstallError.insufficientSpace(shortfallBytes: shortfall)
        }

        let installURL = installDirectoryURL(for: id, fileManager: fileManager)
        let stagingPrefix = ".staging-\(id.rawValue)-"
        removeStaleStagingDirectories(
            in: installURL.deletingLastPathComponent(),
            prefix: stagingPrefix,
            fileManager: fileManager
        )
        let stagingURL = installURL.deletingLastPathComponent()
            .appendingPathComponent(stagingPrefix + UUID().uuidString, isDirectory: true)
        // No resume: any previous staging for this engine is worthless.
        try? fileManager.removeItem(at: stagingURL)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: true)

        var downloadedBytes = 0
        let totalBytes = max(1, manifest.totalByteCount)
        do {
            for entry in manifest.entries {
                if Task.isCancelled { throw InstallError.cancelled }
                guard let url = manifest.downloadURL(for: entry) else {
                    throw InstallError.downloadFailed(path: entry.relativePath)
                }
                let (temporaryURL, response) = try await session.download(from: url)
                if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                    try? fileManager.removeItem(at: temporaryURL)
                    throw InstallError.downloadFailed(path: entry.relativePath)
                }
                let destinationURL = stagingURL
                    .appendingPathComponent(manifest.modelSubdirectory, isDirectory: true)
                    .appendingPathComponent(entry.relativePath, isDirectory: false)
                try fileManager.createDirectory(
                    at: destinationURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try? fileManager.removeItem(at: destinationURL)
                try fileManager.moveItem(at: temporaryURL, to: destinationURL)
                downloadedBytes += entry.byteCount
                onProgress?(min(1, Double(downloadedBytes) / Double(totalBytes)))
            }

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
            try fileManager.createDirectory(
                at: installURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try fileManager.moveItem(at: stagingURL, to: installURL)
            onProgress?(1)
            return installURL
        } catch {
            // Fail clean: never leave a half-written artifact set behind.
            try? fileManager.removeItem(at: stagingURL)
            throw error
        }
    }

    /// REL1116ALL: a staging directory survives only when the process died
    /// mid-install. Removes exactly `<prefix><UUID>` siblings and nothing else.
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
