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
        (baseDirectoryURL ?? defaultBaseDirectory(fileManager: fileManager))
            .appendingPathComponent(rootFolderName, isDirectory: true)
    }

    private nonisolated static func defaultBaseDirectory(
        fileManager: FileManager = .default
    ) -> URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    nonisolated static func legacyRootDirectory(
        fileManager: FileManager = .default
    ) -> URL {
        fileManager.temporaryDirectory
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

    nonisolated static func recentProjectsDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("RecentProjects", isDirectory: true)
    }

    nonisolated static func recentProjectsStoreURL(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        recentProjectsDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("recent_projects.json", isDirectory: false)
    }

    nonisolated static func legacyRecentProjectsStoreURL(
        fileManager: FileManager = .default
    ) -> URL {
        legacyRootDirectory(fileManager: fileManager)
            .appendingPathComponent("RecentProjects", isDirectory: true)
            .appendingPathComponent("recent_projects.json", isDirectory: false)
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
