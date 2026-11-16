import Foundation

public nonisolated enum AIModelInstallState: String, Codable, Equatable, Sendable {
    case missing
    case installed
}

public nonisolated enum AIModelInstallError: Error, Equatable, Sendable {
    case unknownModel
    case manifestTampered
    case insufficientSpace(shortfallBytes: Int64)
    case downloadFailed(path: String)
    case verificationFailed(String)
    case cancelled
    case publishFailed
}

public typealias AIModelDownload = @Sendable (URL) async throws -> (URL, URLResponse)

/// Installs the exact catalog manifest into the app container.
public nonisolated enum AIModelInstaller {
    public static let modelDirectoryName = "AIModels"

    public static func baseURL(fileManager: FileManager = .default) -> URL {
        let root = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return root.appendingPathComponent(modelDirectoryName, isDirectory: true)
    }

    public static func installDirectoryURL(
        for id: AIModelID,
        rootURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> URL {
        (rootURL ?? baseURL(fileManager: fileManager))
            .appendingPathComponent(id.rawValue, isDirectory: true)
    }

    public static func availableByteCount(
        rootURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Int64? {
        AIResourcePolicy.availableByteCount(
            at: rootURL ?? baseURL(fileManager: fileManager),
            fileManager: fileManager
        )
    }

    public static func installState(
        for id: AIModelID,
        rootURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> AIModelInstallState {
        guard let manifest = AIModelCatalogStore.manifest(for: id) else { return .missing }
        return installState(
            for: id,
            manifest: manifest,
            rootURL: rootURL,
            fileManager: fileManager
        )
    }

    public static func installState(
        for id: AIModelID,
        manifest: AIModelArtifactManifest,
        rootURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> AIModelInstallState {
        let installURL = installDirectoryURL(for: id, rootURL: rootURL, fileManager: fileManager)
        guard fileManager.fileExists(atPath: installURL.path) else { return .missing }
        return AIModelArtifactVerifier.verify(
            manifest: manifest,
            installedAt: installURL,
            fileManager: fileManager
        ) == .verified ? .installed : .missing
    }

    @discardableResult
    public static func delete(
        _ id: AIModelID,
        rootURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Bool {
        let installURL = installDirectoryURL(for: id, rootURL: rootURL, fileManager: fileManager)
        guard fileManager.fileExists(atPath: installURL.path) else { return true }
        return (try? fileManager.removeItem(at: installURL)) != nil
    }

    /// Downloads the approved catalog manifest. The model remains unavailable
    /// until every file is verified and the complete directory is published.
    public static func install(
        _ id: AIModelID,
        rootURL: URL? = nil,
        session: URLSession = .shared,
        fileManager: FileManager = .default,
        availableByteCount: Int64? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        guard let manifest = AIModelCatalogStore.manifest(for: id) else {
            throw AIModelInstallError.unknownModel
        }
        return try await install(
            id,
            manifest: manifest,
            rootURL: rootURL,
            fileManager: fileManager,
            availableByteCount: availableByteCount,
            downloader: { url in try await session.download(from: url) },
            onProgress: onProgress
        )
    }

    /// Injectable downloader seam for deterministic lifecycle tests and for a
    /// future managed downloader that adds its own cache policy.
    public static func install(
        _ id: AIModelID,
        manifest: AIModelArtifactManifest,
        rootURL: URL? = nil,
        fileManager: FileManager = .default,
        availableByteCount: Int64? = nil,
        downloader: @escaping AIModelDownload,
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> URL {
        guard manifest.entriesAreWellFormed, manifest.manifestDigestIsIntact else {
            throw AIModelInstallError.manifestTampered
        }

        let installURL = installDirectoryURL(for: id, rootURL: rootURL, fileManager: fileManager)
        let capacity = availableByteCount
            ?? Self.availableByteCount(rootURL: rootURL, fileManager: fileManager)
        if let shortfall = AIResourcePolicy.downloadSpaceShortfallBytes(
            for: manifest,
            availableByteCount: capacity
        ) {
            throw AIModelInstallError.insufficientSpace(shortfallBytes: shortfall)
        }

        let parentURL = installURL.deletingLastPathComponent()
        let stagingPrefix = ".staging-\(id.rawValue)-"
        let stagingURL = parentURL.appendingPathComponent(
            stagingPrefix + UUID().uuidString,
            isDirectory: true
        )
        try fileManager.createDirectory(at: parentURL, withIntermediateDirectories: true)
        // REL1116ALL: re-downloadable multi-gigabyte models stay out of backups.
        var backupValues = URLResourceValues()
        backupValues.isExcludedFromBackup = true
        var backupExcludedURL = parentURL
        try? backupExcludedURL.setResourceValues(backupValues)
        removeStaleStagingDirectories(
            in: parentURL,
            prefix: stagingPrefix,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: stagingURL)
        try fileManager.createDirectory(at: stagingURL, withIntermediateDirectories: true)

        var downloadedByteCount: Int64 = 0
        let totalByteCount = max(1, manifest.totalByteCount)
        onProgress?(0)

        do {
            for entry in manifest.entries {
                try Task.checkCancellation()
                guard let url = manifest.downloadURL(for: entry) else {
                    throw AIModelInstallError.downloadFailed(path: entry.relativePath)
                }

                let (temporaryURL, response): (URL, URLResponse)
                do {
                    (temporaryURL, response) = try await downloader(url)
                } catch is CancellationError {
                    throw AIModelInstallError.cancelled
                } catch {
                    throw AIModelInstallError.downloadFailed(path: entry.relativePath)
                }
                try Task.checkCancellation()

                if let httpResponse = response as? HTTPURLResponse,
                   httpResponse.statusCode != 200 {
                    try? fileManager.removeItem(at: temporaryURL)
                    throw AIModelInstallError.downloadFailed(path: entry.relativePath)
                }

                let destinationURL = stagingURL.appendingPathComponent(
                    entry.relativePath,
                    isDirectory: false
                )
                do {
                    try fileManager.createDirectory(
                        at: destinationURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try? fileManager.removeItem(at: destinationURL)
                    do {
                        try fileManager.moveItem(at: temporaryURL, to: destinationURL)
                    } catch {
                        try fileManager.copyItem(at: temporaryURL, to: destinationURL)
                        try? fileManager.removeItem(at: temporaryURL)
                    }
                } catch {
                    try? fileManager.removeItem(at: temporaryURL)
                    throw AIModelInstallError.downloadFailed(path: entry.relativePath)
                }

                downloadedByteCount += entry.byteCount
                onProgress?(min(1, Double(downloadedByteCount) / Double(totalByteCount)))
            }

            let stagedResult = AIModelArtifactVerifier.verify(
                manifest: manifest,
                installedAt: stagingURL,
                fileManager: fileManager
            )
            guard stagedResult == .verified else {
                throw AIModelInstallError.verificationFailed(String(describing: stagedResult))
            }
            try Task.checkCancellation()

            do {
                if fileManager.fileExists(atPath: installURL.path) {
                    _ = try fileManager.replaceItemAt(installURL, withItemAt: stagingURL)
                } else {
                    try fileManager.moveItem(at: stagingURL, to: installURL)
                }
            } catch {
                throw AIModelInstallError.publishFailed
            }

            let publishedResult = AIModelArtifactVerifier.verify(
                manifest: manifest,
                installedAt: installURL,
                fileManager: fileManager
            )
            guard publishedResult == .verified else {
                throw AIModelInstallError.verificationFailed(
                    "published_readback_\(String(describing: publishedResult))"
                )
            }
            onProgress?(1)
            return installURL
        } catch {
            try? fileManager.removeItem(at: stagingURL)
            if error is CancellationError || Task.isCancelled {
                throw AIModelInstallError.cancelled
            }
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
