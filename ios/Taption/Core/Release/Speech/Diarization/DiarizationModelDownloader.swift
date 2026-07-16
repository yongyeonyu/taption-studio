import Foundation

nonisolated enum DiarizationModelDownloadError: Error, Equatable {
    case notProvisioned
    case artifactURLUnavailable(String)
    case integrityMismatch(expectedChecksum: String, actualChecksum: String, expectedBytes: Int, actualBytes: Int)
}

/// Downloads a diarization model's artifacts from the Taption self-mirror,
/// file-by-file (no archive dependency), then gates the installed directory
/// against the descriptor's pinned `sha256-directory-v1` digest + byte count —
/// the same integrity contract the Whisper models use.
///
/// The network primitive is injectable so the download/verify/install pipeline is
/// fully unit-testable against a local mirror.
actor DiarizationModelDownloader {
    typealias ArtifactFetcher = @Sendable (URL) async throws -> Data

    private let fetchArtifact: ArtifactFetcher
    private let fileManager: FileManager

    init(
        fileManager: FileManager = .default,
        fetchArtifact: @escaping ArtifactFetcher = DiarizationModelDownloader.defaultFetcher
    ) {
        self.fileManager = fileManager
        self.fetchArtifact = fetchArtifact
    }

    static let defaultFetcher: ArtifactFetcher = { url in
        let (data, _) = try await URLSession.shared.data(from: url)
        return data
    }

    /// Fetches, verifies, and installs `descriptor` into a per-model directory
    /// under `baseURL`. Returns the installed model directory URL. Throws and
    /// removes the partial directory on integrity mismatch.
    func download(
        _ descriptor: DiarizationModelDescriptor,
        baseURL: URL,
        installedAt: Date
    ) async throws -> URL {
        guard descriptor.isRuntimeDownloadSupported else {
            throw DiarizationModelDownloadError.notProvisioned
        }

        let modelDirectoryURL = DiarizationModelStorage.modelDirectoryURL(
            for: descriptor.id,
            baseURL: baseURL
        )
        // Start from a clean directory so a re-download can't blend with stale files.
        try? fileManager.removeItem(at: modelDirectoryURL)
        try fileManager.createDirectory(at: modelDirectoryURL, withIntermediateDirectories: true)

        do {
            for relativePath in descriptor.artifactRelativePaths {
                guard let artifactURL = descriptor.artifactURL(forRelativePath: relativePath) else {
                    throw DiarizationModelDownloadError.artifactURLUnavailable(relativePath)
                }
                let data = try await fetchArtifact(artifactURL)
                let destinationURL = modelDirectoryURL.appendingPathComponent(relativePath)
                try fileManager.createDirectory(
                    at: destinationURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: destinationURL, options: .atomic)
            }

            let digest = try WhisperRecognitionModelChecksum.digest(
                for: modelDirectoryURL,
                excludingRelativePaths: DiarizationModelStorage.checksumExcludedRelativePaths
            )
            let byteCount = try WhisperRecognitionModelChecksum.byteCount(
                for: modelDirectoryURL,
                excludingRelativePaths: DiarizationModelStorage.checksumExcludedRelativePaths
            )
            guard descriptor.matches(checksum: digest, byteCount: byteCount) else {
                try? fileManager.removeItem(at: modelDirectoryURL)
                throw DiarizationModelDownloadError.integrityMismatch(
                    expectedChecksum: descriptor.checksum,
                    actualChecksum: digest,
                    expectedBytes: descriptor.expectedByteCount,
                    actualBytes: byteCount
                )
            }

            let info = DiarizationModelInstallInfo(
                modelID: descriptor.id,
                checksum: digest,
                checksumAlgorithm: descriptor.checksumAlgorithm,
                byteCount: byteCount,
                installedAt: installedAt
            )
            try DiarizationModelStorage.writeInstallInfo(info, forModelDirectory: modelDirectoryURL)
            return modelDirectoryURL
        } catch {
            try? fileManager.removeItem(at: modelDirectoryURL)
            throw error
        }
    }
}
