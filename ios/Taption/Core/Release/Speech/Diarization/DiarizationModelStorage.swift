import Foundation

/// On-device storage layout for downloaded speaker-diarization models.
///
/// Mirrors the Whisper menu-model storage: a per-model directory under the app's
/// Documents container, with a JSON install-info sidecar recording the verified
/// checksum. Kept as pure `FileManager` helpers so it is unit-testable with a
/// temp base URL.
nonisolated enum DiarizationModelStorage {
    nonisolated static func baseURL(fileManager: FileManager) -> URL {
        let baseURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseURL.appendingPathComponent("DiarizationModels", isDirectory: true)
    }

    nonisolated static func modelDirectoryURL(
        for id: DiarizationModelID,
        baseURL: URL
    ) -> URL {
        baseURL.appendingPathComponent(id.rawValue, isDirectory: true)
    }

    nonisolated static func modelDirectoryURL(
        for id: DiarizationModelID,
        fileManager: FileManager
    ) -> URL {
        modelDirectoryURL(for: id, baseURL: baseURL(fileManager: fileManager))
    }

    nonisolated static func installInfoURL(forModelDirectory modelDirectoryURL: URL) -> URL {
        modelDirectoryURL.appendingPathComponent(DiarizationModelCatalog.installInfoFilename)
    }

    /// Whether every declared artifact for `descriptor` is present in `modelDirectoryURL`.
    nonisolated static func isCompleteModelDirectory(
        _ modelDirectoryURL: URL,
        descriptor: DiarizationModelDescriptor,
        fileManager: FileManager
    ) -> Bool {
        guard !descriptor.artifactRelativePaths.isEmpty else { return false }
        return descriptor.artifactRelativePaths.allSatisfy { relativePath in
            let fileURL = modelDirectoryURL.appendingPathComponent(relativePath)
            return fileManager.fileExists(atPath: fileURL.path)
        }
    }

    nonisolated static func loadInstallInfo(
        forModelDirectory modelDirectoryURL: URL
    ) -> DiarizationModelInstallInfo? {
        let url = installInfoURL(forModelDirectory: modelDirectoryURL)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(DiarizationModelInstallInfo.self, from: data)
    }

    nonisolated static func writeInstallInfo(
        _ info: DiarizationModelInstallInfo,
        forModelDirectory modelDirectoryURL: URL
    ) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(info)
        try data.write(to: installInfoURL(forModelDirectory: modelDirectoryURL), options: .atomic)
    }

    /// The install-info file is a Taption sidecar, not part of the pinned artifact
    /// digest — excluded when re-computing the directory checksum.
    nonisolated static var checksumExcludedRelativePaths: Set<String> {
        [DiarizationModelCatalog.installInfoFilename]
    }
}
