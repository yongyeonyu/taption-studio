import Foundation

struct TaptionTemporaryWorkspaceUsage: Equatable, Sendable {
    let byteCount: Int64
    let fileCount: Int

    nonisolated static let empty = TaptionTemporaryWorkspaceUsage(byteCount: 0, fileCount: 0)

    nonisolated static func == (
        lhs: TaptionTemporaryWorkspaceUsage,
        rhs: TaptionTemporaryWorkspaceUsage
    ) -> Bool {
        lhs.byteCount == rhs.byteCount && lhs.fileCount == rhs.fileCount
    }
}

enum TaptionTemporaryWorkspace {
    private nonisolated static let rootFolderName = "TaptionTemporaryWorkspace"

    nonisolated static func rootDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        (baseDirectoryURL ?? fileManager.temporaryDirectory)
            .appendingPathComponent(rootFolderName, isDirectory: true)
    }

    nonisolated static func diagnosticsDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Diagnostics", isDirectory: true)
    }

    nonisolated static func automationLogDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        diagnosticsDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Automation", isDirectory: true)
    }

    nonisolated static func exportDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Exports", isDirectory: true)
    }

    nonisolated static func videoCompatibilityDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("VideoCompatibility", isDirectory: true)
    }

    nonisolated static func voiceDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Voice", isDirectory: true)
    }

    nonisolated static func ensureDirectory(
        _ directoryURL: URL,
        fileManager: FileManager = .default
    ) throws {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
    }

    nonisolated static func makeScopedDirectory(
        in parentDirectory: URL,
        prefix: String,
        fileManager: FileManager = .default
    ) throws -> URL {
        try ensureDirectory(parentDirectory, fileManager: fileManager)
        let directoryURL = parentDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try ensureDirectory(directoryURL, fileManager: fileManager)
        return directoryURL
    }

    nonisolated static func usage(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> TaptionTemporaryWorkspaceUsage {
        let rootDirectoryURL = rootDirectory(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        )
        guard fileManager.fileExists(atPath: rootDirectoryURL.path) else {
            return .empty
        }

        let enumerator = fileManager.enumerator(
            at: rootDirectoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )

        var byteCount: Int64 = 0
        var fileCount = 0
        while let fileURL = enumerator?.nextObject() as? URL {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            fileCount += 1
            byteCount += Int64(values.fileSize ?? 0)
        }

        return TaptionTemporaryWorkspaceUsage(
            byteCount: byteCount,
            fileCount: fileCount
        )
    }

    /// One filesystem entry considered for the stale-artifact sweep.
    nonisolated struct SweepEntry: Equatable {
        let url: URL
        let modifiedAt: Date
        let size: Int
    }

    /// Pure policy: entries whose last-modified age exceeds `maxAge` at `now`.
    /// Kept side-effect-free so the age cutoff is unit-testable without touching
    /// the filesystem.
    nonisolated static func staleEntries(
        _ entries: [SweepEntry],
        now: Date,
        maxAge: TimeInterval
    ) -> [SweepEntry] {
        entries.filter { now.timeIntervalSince($0.modifiedAt) > maxAge }
    }

    /// Sweeps orphaned video-transcode artifacts (owner storage bloat, KPD-070 #1).
    /// Only the `VideoCompatibility` subtree is touched — those files are purely
    /// derived transcodes, never user content — and only entries older than
    /// `maxAge` are removed, so an in-flight transcode (which finishes in minutes)
    /// is never deleted. Returns how much was reclaimed for logging.
    @discardableResult
    nonisolated static func sweepStaleVideoCompatibilityArtifacts(
        now: Date = Date(),
        maxAge: TimeInterval = 3600,
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> (removedFileCount: Int, removedByteCount: Int) {
        let directory = videoCompatibilityDirectory(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        )
        guard fileManager.fileExists(atPath: directory.path),
              let contents = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
              ) else {
            return (0, 0)
        }
        let entries: [SweepEntry] = contents.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [
                .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileSizeKey
            ]) else {
                return nil
            }
            return SweepEntry(
                url: url,
                modifiedAt: values.contentModificationDate ?? .distantPast,
                size: values.totalFileAllocatedSize ?? values.fileSize ?? 0
            )
        }
        var removedFileCount = 0
        var removedByteCount = 0
        for entry in staleEntries(entries, now: now, maxAge: maxAge) {
            do {
                try fileManager.removeItem(at: entry.url)
                removedFileCount += 1
                removedByteCount += entry.size
            } catch {
                continue
            }
        }
        return (removedFileCount, removedByteCount)
    }

    @discardableResult
    nonisolated static func clear(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let currentUsage = usage(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
        let rootDirectoryURL = rootDirectory(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        )
        if fileManager.fileExists(atPath: rootDirectoryURL.path) {
            try fileManager.removeItem(at: rootDirectoryURL)
        }
        return currentUsage
    }
}
