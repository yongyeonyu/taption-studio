import Foundation

/// Disk policy for downloaded AI models. An unavailable capacity sample is
/// deliberately non-blocking; the installer still verifies the complete set
/// before publishing it.
public nonisolated enum AIResourcePolicy {
    public static let downloadFreeSpaceHeadroomBytes: Int64 = 256 * 1024 * 1024

    public static func availableByteCount(
        at url: URL,
        fileManager: FileManager = .default
    ) -> Int64? {
        var probeURL = url.standardizedFileURL
        while !fileManager.fileExists(atPath: probeURL.path), probeURL.pathComponents.count > 1 {
            probeURL = probeURL.deletingLastPathComponent()
        }
        return (try? probeURL.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        ))?.volumeAvailableCapacityForImportantUsage
    }

    public static func requiredByteCount(for manifest: AIModelArtifactManifest) -> Int64? {
        let (withModel, overflow) = manifest.totalByteCount.addingReportingOverflow(
            downloadFreeSpaceHeadroomBytes
        )
        return overflow ? nil : withModel
    }

    /// `nil` means that the system did not provide a capacity sample and the
    /// install should proceed. A positive value is the exact shortfall.
    public static func downloadSpaceShortfallBytes(
        for manifest: AIModelArtifactManifest,
        availableByteCount: Int64?
    ) -> Int64? {
        guard let availableByteCount,
              availableByteCount >= 0,
              let requiredByteCount = requiredByteCount(for: manifest) else {
            return nil
        }
        guard availableByteCount < requiredByteCount else { return nil }
        return requiredByteCount - availableByteCount
    }

    public static func hasEnoughDownloadSpace(
        for manifest: AIModelArtifactManifest,
        availableByteCount: Int64?
    ) -> Bool {
        downloadSpaceShortfallBytes(
            for: manifest,
            availableByteCount: availableByteCount
        ) == nil
    }
}
