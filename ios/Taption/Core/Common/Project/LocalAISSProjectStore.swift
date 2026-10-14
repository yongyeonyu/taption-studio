import CoreGraphics
import Foundation
import TaptionFileSupportKit
import TaptionProjectFormatKit

struct LocalAISSProjectSaveRequest {
    let projectName: String
    let subtitles: [SubtitleSegment]
    let referenceTracks: [AISSProjectReferenceTrackSnapshot]
    let speakerColorMode: SRTSpeakerColorMode
    let styleSettings: SubtitleStyleSettings
    let videoState: VideoPresentationState
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let selectedVideoURL: URL?
    let selectedPhotoLibraryVideoIdentifier: String?
    let selectedPhotoLibraryVideoDisplayName: String?
    let existingProjectURL: URL?
    let nleTimelineClips: [AISSProjectMappedClip]
    let selectedNLEClipID: String?
    let nleTimelinePrimaryFPS: Double?
    let cutBoundaries: [AISSProjectCutBoundary]
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    let markers: [TaptionProjectMarkerRecord]

    init(
        projectName: String,
        subtitles: [SubtitleSegment],
        referenceTracks: [AISSProjectReferenceTrackSnapshot],
        speakerColorMode: SRTSpeakerColorMode,
        styleSettings: SubtitleStyleSettings,
        videoState: VideoPresentationState,
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        selectedVideoURL: URL?,
        selectedPhotoLibraryVideoIdentifier: String?,
        selectedPhotoLibraryVideoDisplayName: String?,
        existingProjectURL: URL?,
        nleTimelineClips: [AISSProjectMappedClip] = [],
        selectedNLEClipID: String? = nil,
        nleTimelinePrimaryFPS: Double? = nil,
        cutBoundaries: [AISSProjectCutBoundary] = [],
        markers: [TaptionProjectMarkerRecord] = []
    ) {
        self.projectName = projectName
        self.subtitles = subtitles
        self.referenceTracks = referenceTracks
        self.speakerColorMode = speakerColorMode
        self.styleSettings = styleSettings
        self.videoState = videoState
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.selectedVideoURL = selectedVideoURL
        self.selectedPhotoLibraryVideoIdentifier = selectedPhotoLibraryVideoIdentifier
        self.selectedPhotoLibraryVideoDisplayName = selectedPhotoLibraryVideoDisplayName
        self.existingProjectURL = existingProjectURL
        self.nleTimelineClips = nleTimelineClips
        self.selectedNLEClipID = selectedNLEClipID
        self.nleTimelinePrimaryFPS = nleTimelinePrimaryFPS
        self.cutBoundaries = cutBoundaries
        self.markers = markers
    }
}

struct LocalAISSProjectSaveResult: Equatable {
    let projectURL: URL
    let finalSRTURL: URL
    let projectName: String
    let subtitleCount: Int
    let referenceTrackCount: Int
}

struct LocalAISSProjectFile: Equatable, Sendable {
    let url: URL
    let modifiedAt: Date
}

nonisolated struct TaptionProjectExportSnapshot: Equatable, Sendable {
    let temporaryDirectoryURL: URL
    let projectArchiveURL: URL
}

nonisolated struct TaptionProjectArchiveLimits: Sendable {
    static let standard = TaptionProjectArchiveLimits(
        maximumEntryCount: 50_000,
        maximumPathByteCount: 4_096,
        maximumEntryByteCount: 1 * 1_024 * 1_024 * 1_024,
        maximumExpandedByteCount: 2 * 1_024 * 1_024 * 1_024,
        maximumCompressedByteCount: 2_200 * 1_024 * 1_024
    )

    let maximumEntryCount: Int
    let maximumPathByteCount: Int
    let maximumEntryByteCount: Int64
    let maximumExpandedByteCount: Int64
    let maximumCompressedByteCount: Int64
}

private nonisolated enum TaptionProjectArchiveFormat {
    static let fileExtension = "taptionarchive"
    static let magic = Data("TAPTIONARCHIVE".utf8)
    static let version: UInt32 = 1
    static let chunkByteCount = 64 * 1_024
}

private nonisolated struct TaptionProjectArchiveSourceEntry {
    let relativePath: String
    let fileURL: URL
    let byteCount: Int64
}

nonisolated enum TaptionProjectFolderTransferError: LocalizedError {
    case invalidProject
    case missingAssets

    var errorDescription: String? {
        switch self {
        case .invalidProject:
            return "This Taption project is invalid."
        case .missingAssets:
            return "This Taption project is missing its assets."
        }
    }
}

nonisolated struct LocalAISSProjectStore {
    private struct ProjectDeletionJournal: Codable {
        static let schemaVersion = 1
        var schema = 1
        let containerName: String
        let projectFilename: String
        let hasAssets: Bool
    }

    private static let deletionQuarantinePrefix = ".taption-project-delete-"
    private static let deletionJournalFilename = "deletion.json"
    private static let deletionCommitFilename = "committed.json"

    private enum DeletionCommitState: Equatable {
        case absent
        case committed
        case indeterminate
    }

    private struct ProjectDeletionRecoveryResult {
        var blockedProjectPaths = Set<String>()
        var hasUnattributedPendingDeletion = false

        func preservesRecentEntry(at url: URL) -> Bool {
            hasUnattributedPendingDeletion
                || blockedProjectPaths.contains(LocalAISSProjectStore.canonicalPath(url))
        }
    }

    let projectDirectoryURL: URL
    private let fileManager: FileManager

    init(
        projectDirectoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        self.projectDirectoryURL = projectDirectoryURL ?? Self.defaultProjectDirectoryURL(fileManager: fileManager)
    }

    static func defaultProjectDirectoryURL(fileManager: FileManager = .default) -> URL {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return documents.appendingPathComponent("project", isDirectory: true)
    }

    /// FCPXML is the sole managed project format. Legacy `.aissproj` files are
    /// intentionally neither listed nor opened.
    static let managedProjectExtensions: Set<String> = ["fcpxml"]

    func isManagedProjectURL(_ url: URL?) -> Bool {
        guard let url,
              url.pathExtension.lowercased() == "fcpxml" else {
            return false
        }
        let projectURL = url.standardizedFileURL
        let folderURL = projectURL.deletingLastPathComponent()
        return Self.canonicalPath(folderURL.deletingLastPathComponent())
                == Self.canonicalPath(projectDirectoryURL)
            && folderURL.lastPathComponent
                == projectURL.deletingPathExtension().lastPathComponent
    }

    func projectFiles() -> [LocalAISSProjectFile] {
        let recovery = recoverPendingProjectDeletions()
        guard let urls = try? fileManager.contentsOfDirectory(
            at: projectDirectoryURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var projectURLs: [URL] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            if values?.isDirectory == true {
                if let projectURL = managedProjectURL(in: url) {
                    guard !recovery.blockedProjectPaths.contains(Self.canonicalPath(projectURL)) else { continue }
                    projectURLs.append(projectURL)
                }
            }
        }

        return projectURLs.compactMap { url in
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
            return LocalAISSProjectFile(
                url: url.standardizedFileURL,
                modifiedAt: values?.contentModificationDate ?? .distantPast
            )
        }
        .sorted { lhs, rhs in
            if lhs.modifiedAt == rhs.modifiedAt {
                return lhs.url.lastPathComponent < rhs.url.lastPathComponent
            }
            return lhs.modifiedAt > rhs.modifiedAt
        }
    }

    static let projectTransferArchiveExtension = TaptionProjectArchiveFormat.fileExtension

    /// Copies a live managed project into one compressed immutable
    /// `.taptionarchive` transport file. The original `.fcpxml` bytes and the
    /// complete generated asset tree are retained inside; source media remains
    /// an external reference by project-format contract. Archive construction is
    /// streamed through bounded chunks so project size does not become memory
    /// usage.
    nonisolated static func makeExportSnapshot(
        of url: URL,
        fileManager: FileManager = .default,
        limits: TaptionProjectArchiveLimits = .standard
    ) throws -> TaptionProjectExportSnapshot {
        let projectURL = url.standardizedFileURL
        let stem = projectURL.deletingPathExtension().lastPathComponent
        guard projectURL.pathExtension.lowercased() == "fcpxml",
              projectURL.deletingLastPathComponent().lastPathComponent == stem,
              fileManager.fileExists(atPath: projectURL.path) else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        let sourceAssetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        guard fileManager.fileExists(atPath: sourceAssetsURL.path) else {
            throw TaptionProjectFolderTransferError.missingAssets
        }
        guard try TaptionFCPXMLProjectAssetsReader.validatedState(
            for: projectURL,
            fileManager: fileManager
        ) != nil else {
            throw TaptionProjectFolderTransferError.invalidProject
        }

        let temporaryDirectoryURL = fileManager.temporaryDirectory
            .appendingPathComponent("TaptionProjectExports", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let projectArchiveURL = temporaryDirectoryURL
            .appendingPathComponent(stem)
            .appendingPathExtension(projectTransferArchiveExtension)
        let uncompressedArchiveURL = temporaryDirectoryURL
            .appendingPathComponent("payload.taptionarchive.raw")
        do {
            try Task.checkCancellation()
            try fileManager.createDirectory(
                at: temporaryDirectoryURL,
                withIntermediateDirectories: true
            )
            var entries = [try archiveSourceEntry(
                relativePath: projectURL.lastPathComponent,
                fileURL: projectURL,
                limits: limits
            )]
            let enumerator = fileManager.enumerator(
                at: sourceAssetsURL,
                includingPropertiesForKeys: [
                    .fileSizeKey,
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ],
                options: []
            )
            while let fileURL = enumerator?.nextObject() as? URL {
                try Task.checkCancellation()
                let values = try fileURL.resourceValues(forKeys: [
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ])
                guard values.isRegularFile == true,
                      values.isSymbolicLink != true else { continue }
                let sourceAssetsPath = canonicalPath(sourceAssetsURL)
                let filePath = canonicalPath(fileURL)
                guard filePath.hasPrefix(sourceAssetsPath + "/") else {
                    throw TaptionProjectFolderTransferError.invalidProject
                }
                let relativePath = String(filePath.dropFirst(sourceAssetsPath.count + 1))
                entries.append(try archiveSourceEntry(
                    relativePath: "\(sourceAssetsURL.lastPathComponent)/\(relativePath)",
                    fileURL: fileURL,
                    limits: limits
                ))
                guard entries.count <= limits.maximumEntryCount else {
                    throw TaptionProjectFolderTransferError.invalidProject
                }
            }
            entries.sort { $0.relativePath < $1.relativePath }
            let totalEntryBytes = try entries.reduce(Int64(0)) { partial, entry in
                let (sum, overflow) = partial.addingReportingOverflow(entry.byteCount)
                guard !overflow,
                      sum <= limits.maximumExpandedByteCount else {
                    throw TaptionProjectFolderTransferError.invalidProject
                }
                return sum
            }
            guard totalEntryBytes <= limits.maximumExpandedByteCount else {
                throw TaptionProjectFolderTransferError.invalidProject
            }
            try writeUncompressedArchive(
                to: uncompressedArchiveURL,
                projectFilename: projectURL.lastPathComponent,
                assetsDirectoryName: sourceAssetsURL.lastPathComponent,
                entries: entries,
                limits: limits,
                fileManager: fileManager
            )
            try TaptionGzip.compressFile(
                at: uncompressedArchiveURL,
                to: projectArchiveURL,
                maximumInputByteCount: limits.maximumExpandedByteCount
            )
            try? fileManager.removeItem(at: uncompressedArchiveURL)
            return TaptionProjectExportSnapshot(
                temporaryDirectoryURL: temporaryDirectoryURL,
                projectArchiveURL: projectArchiveURL
            )
        } catch {
            try? fileManager.removeItem(at: temporaryDirectoryURL)
            throw error
        }
    }

    /// Expands one `.taptionarchive` into an isolated temporary directory,
    /// checks every relative path before writing it, validates the embedded
    /// native project, then imports it through the same collision-safe path as
    /// a folder project. Gzip and every embedded file are CRC-verified while
    /// streaming, with bounded entry count, path length and byte counts.
    func importTaptionProjectArchive(
        at url: URL,
        limits: TaptionProjectArchiveLimits = .standard
    ) throws -> URL {
        let archiveURL = url.standardizedFileURL
        guard archiveURL.pathExtension.lowercased() == Self.projectTransferArchiveExtension,
              fileManager.fileExists(atPath: archiveURL.path) else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        let temporaryRoot = fileManager.temporaryDirectory
            .appendingPathComponent("TaptionProjectImports", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fileManager.removeItem(at: temporaryRoot) }
        try fileManager.createDirectory(at: temporaryRoot, withIntermediateDirectories: true)
        let uncompressedArchiveURL = temporaryRoot
            .appendingPathComponent("payload.taptionarchive.raw")
        do {
            try TaptionGzip.decompressFile(
                at: archiveURL,
                to: uncompressedArchiveURL,
                maximumCompressedByteCount: limits.maximumCompressedByteCount,
                maximumOutputByteCount: limits.maximumExpandedByteCount
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        let expectedProjectPath = try extractUncompressedArchive(
            at: uncompressedArchiveURL,
            to: temporaryRoot,
            limits: limits,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: uncompressedArchiveURL)
        let extractedProjectURL = temporaryRoot.appendingPathComponent(expectedProjectPath)
        guard try TaptionFCPXMLProjectAssetsReader.validatedState(
            for: extractedProjectURL,
            fileManager: fileManager
        ) != nil else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        return try importTaptionProject(at: extractedProjectURL)
    }

    private nonisolated static func archiveSourceEntry(
        relativePath: String,
        fileURL: URL,
        limits: TaptionProjectArchiveLimits
    ) throws -> TaptionProjectArchiveSourceEntry {
        let pathBytes = Data(relativePath.utf8)
        let values = try fileURL.resourceValues(forKeys: [
            .fileSizeKey,
            .isRegularFileKey,
            .isSymbolicLinkKey
        ])
        guard isSafeArchivePath(relativePath),
              !pathBytes.isEmpty,
              pathBytes.count <= limits.maximumPathByteCount,
              values.isRegularFile == true,
              values.isSymbolicLink != true,
              let fileSize = values.fileSize,
              fileSize >= 0,
              Int64(fileSize) <= limits.maximumEntryByteCount else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        return TaptionProjectArchiveSourceEntry(
            relativePath: relativePath,
            fileURL: fileURL,
            byteCount: Int64(fileSize)
        )
    }

    private nonisolated static func writeUncompressedArchive(
        to archiveURL: URL,
        projectFilename: String,
        assetsDirectoryName: String,
        entries: [TaptionProjectArchiveSourceEntry],
        limits: TaptionProjectArchiveLimits,
        fileManager: FileManager
    ) throws {
        guard entries.count <= limits.maximumEntryCount,
              isSafeArchiveComponent(projectFilename),
              isSafeArchiveComponent(assetsDirectoryName) else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        guard fileManager.createFile(atPath: archiveURL.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let output = try FileHandle(forWritingTo: archiveURL)
        defer { try? output.close() }

        try output.write(contentsOf: TaptionProjectArchiveFormat.magic)
        try writeUInt32(TaptionProjectArchiveFormat.version, to: output)
        try writeUInt32(UInt32(entries.count), to: output)
        try writeArchiveString(
            projectFilename,
            to: output,
            maximumByteCount: limits.maximumPathByteCount
        )
        try writeArchiveString(
            assetsDirectoryName,
            to: output,
            maximumByteCount: limits.maximumPathByteCount
        )

        var totalEntryBytes: Int64 = 0
        for entry in entries {
            try Task.checkCancellation()
            try writeArchiveString(
                entry.relativePath,
                to: output,
                maximumByteCount: limits.maximumPathByteCount
            )
            try writeUInt64(UInt64(entry.byteCount), to: output)
            let input = try FileHandle(forReadingFrom: entry.fileURL)
            var crc = TaptionGzip.CRC32Accumulator()
            var remaining = entry.byteCount
            do {
                while remaining > 0 {
                    try Task.checkCancellation()
                    let requestCount = Int(min(
                        Int64(TaptionProjectArchiveFormat.chunkByteCount),
                        remaining
                    ))
                    let chunk = try readExactly(input, byteCount: requestCount)
                    crc.update(chunk)
                    try output.write(contentsOf: chunk)
                    remaining -= Int64(chunk.count)
                    totalEntryBytes += Int64(chunk.count)
                    guard totalEntryBytes <= limits.maximumExpandedByteCount else {
                        throw TaptionProjectFolderTransferError.invalidProject
                    }
                }
            } catch {
                try? input.close()
                throw error
            }
            try input.close()
            try writeUInt32(crc.checksum, to: output)
        }
        try output.synchronize()
    }

    private func extractUncompressedArchive(
        at archiveURL: URL,
        to temporaryRoot: URL,
        limits: TaptionProjectArchiveLimits,
        fileManager: FileManager
    ) throws -> String {
        let input = try FileHandle(forReadingFrom: archiveURL)
        defer { try? input.close() }
        guard try Self.readExactly(
            input,
            byteCount: TaptionProjectArchiveFormat.magic.count
        ) == TaptionProjectArchiveFormat.magic,
              try Self.readUInt32(from: input) == TaptionProjectArchiveFormat.version else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        let entryCount = Int(try Self.readUInt32(from: input))
        guard entryCount > 0,
              entryCount <= limits.maximumEntryCount else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        let projectFilename = try Self.readArchiveString(
            from: input,
            maximumByteCount: limits.maximumPathByteCount
        )
        let assetsDirectoryName = try Self.readArchiveString(
            from: input,
            maximumByteCount: limits.maximumPathByteCount
        )
        guard Self.isSafeArchiveComponent(projectFilename),
              Self.isSafeArchiveComponent(assetsDirectoryName),
              projectFilename.lowercased().hasSuffix(".fcpxml"),
              assetsDirectoryName
                == "\(URL(fileURLWithPath: projectFilename).deletingPathExtension().lastPathComponent).assets" else {
            throw TaptionProjectFolderTransferError.invalidProject
        }

        let assetsPrefix = assetsDirectoryName + "/"
        var relativePaths = Set<String>()
        var totalEntryBytes: Int64 = 0
        for _ in 0..<entryCount {
            try Task.checkCancellation()
            let relativePath = try Self.readArchiveString(
                from: input,
                maximumByteCount: limits.maximumPathByteCount
            )
            guard Self.isSafeArchivePath(relativePath),
                  relativePath == projectFilename || relativePath.hasPrefix(assetsPrefix),
                  relativePaths.insert(relativePath).inserted else {
                throw TaptionProjectFolderTransferError.invalidProject
            }
            let entryByteCountValue = try Self.readUInt64(from: input)
            guard entryByteCountValue <= UInt64(Int64.max) else {
                throw TaptionProjectFolderTransferError.invalidProject
            }
            let entryByteCount = Int64(entryByteCountValue)
            let (newTotal, overflow) = totalEntryBytes.addingReportingOverflow(entryByteCount)
            guard !overflow,
                  entryByteCount <= limits.maximumEntryByteCount,
                  newTotal <= limits.maximumExpandedByteCount else {
                throw TaptionProjectFolderTransferError.invalidProject
            }
            totalEntryBytes = newTotal

            let outputURL = temporaryRoot.appendingPathComponent(relativePath)
            let standardizedOutputURL = outputURL.standardizedFileURL
            let canonicalRootPath = Self.canonicalPath(temporaryRoot) + "/"
            guard Self.canonicalPath(standardizedOutputURL).hasPrefix(canonicalRootPath) else {
                throw TaptionProjectFolderTransferError.invalidProject
            }
            try fileManager.createDirectory(
                at: standardizedOutputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            guard fileManager.createFile(atPath: standardizedOutputURL.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let output = try FileHandle(forWritingTo: standardizedOutputURL)
            var crc = TaptionGzip.CRC32Accumulator()
            var remaining = entryByteCount
            do {
                while remaining > 0 {
                    try Task.checkCancellation()
                    let requestCount = Int(min(
                        Int64(TaptionProjectArchiveFormat.chunkByteCount),
                        remaining
                    ))
                    let chunk = try Self.readExactly(input, byteCount: requestCount)
                    crc.update(chunk)
                    try output.write(contentsOf: chunk)
                    remaining -= Int64(chunk.count)
                }
                try output.synchronize()
                try output.close()
            } catch {
                try? output.close()
                throw error
            }
            guard crc.checksum == (try Self.readUInt32(from: input)) else {
                throw TaptionProjectFolderTransferError.invalidProject
            }
        }
        let trailingData = try input.read(upToCount: 1) ?? Data()
        guard trailingData.isEmpty,
              relativePaths.contains(projectFilename) else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        return projectFilename
    }

    private nonisolated static func writeArchiveString(
        _ value: String,
        to output: FileHandle,
        maximumByteCount: Int
    ) throws {
        let data = Data(value.utf8)
        guard !data.isEmpty,
              data.count <= maximumByteCount,
              data.count <= Int(UInt32.max) else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        try writeUInt32(UInt32(data.count), to: output)
        try output.write(contentsOf: data)
    }

    private nonisolated static func readArchiveString(
        from input: FileHandle,
        maximumByteCount: Int
    ) throws -> String {
        let byteCount = Int(try readUInt32(from: input))
        guard byteCount > 0,
              byteCount <= maximumByteCount,
              let value = String(
                  data: try readExactly(input, byteCount: byteCount),
                  encoding: .utf8
              ) else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        return value
    }

    private nonisolated static func writeUInt32(
        _ value: UInt32,
        to output: FileHandle
    ) throws {
        var littleEndian = value.littleEndian
        try withUnsafeBytes(of: &littleEndian) { bytes in
            try output.write(contentsOf: Data(bytes))
        }
    }

    private nonisolated static func writeUInt64(
        _ value: UInt64,
        to output: FileHandle
    ) throws {
        var littleEndian = value.littleEndian
        try withUnsafeBytes(of: &littleEndian) { bytes in
            try output.write(contentsOf: Data(bytes))
        }
    }

    private nonisolated static func readUInt32(from input: FileHandle) throws -> UInt32 {
        let data = try readExactly(input, byteCount: MemoryLayout<UInt32>.size)
        return data.withUnsafeBytes { bytes in
            bytes.loadUnaligned(as: UInt32.self).littleEndian
        }
    }

    private nonisolated static func readUInt64(from input: FileHandle) throws -> UInt64 {
        let data = try readExactly(input, byteCount: MemoryLayout<UInt64>.size)
        return data.withUnsafeBytes { bytes in
            bytes.loadUnaligned(as: UInt64.self).littleEndian
        }
    }

    private nonisolated static func readExactly(
        _ input: FileHandle,
        byteCount: Int
    ) throws -> Data {
        guard byteCount >= 0 else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        var result = Data()
        result.reserveCapacity(byteCount)
        while result.count < byteCount {
            let chunk = try input.read(upToCount: byteCount - result.count) ?? Data()
            guard !chunk.isEmpty else {
                throw TaptionProjectFolderTransferError.invalidProject
            }
            result.append(chunk)
        }
        return result
    }

    private nonisolated static func isSafeArchiveComponent(_ value: String) -> Bool {
        !value.isEmpty
            && value != "."
            && value != ".."
            && !value.contains("/")
            && !value.contains("\\")
    }

    private nonisolated static func isSafeArchivePath(_ value: String) -> Bool {
        guard !value.isEmpty,
              !value.hasPrefix("/"),
              !value.contains("\\") else {
            return false
        }
        return value.split(separator: "/", omittingEmptySubsequences: false)
            .allSatisfy { component in
                !component.isEmpty && component != "." && component != ".."
            }
    }

    private nonisolated static func canonicalPath(_ url: URL) -> String {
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
        return resolved.standardizedFileURL.path
    }

    /// Imports a validated native project as a new managed local project.
    /// Validation happens before any destination is created; collisions are
    /// restemmed as a unit so manifest paths and canonical SRT names stay valid.
    func importTaptionProject(at url: URL) throws -> URL {
        let sourceProjectURL = url.standardizedFileURL
        guard sourceProjectURL.pathExtension.lowercased() == "fcpxml",
              fileManager.fileExists(atPath: sourceProjectURL.path),
              try TaptionFCPXMLProjectAssetsReader.validatedState(
                for: sourceProjectURL,
                fileManager: fileManager
              ) != nil else {
            throw TaptionProjectFolderTransferError.invalidProject
        }
        if isManagedProjectURL(sourceProjectURL) {
            return sourceProjectURL
        }

        let sourceAssetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(
            for: sourceProjectURL
        )
        guard fileManager.fileExists(atPath: sourceAssetsURL.path) else {
            throw TaptionProjectFolderTransferError.missingAssets
        }

        let oldStem = sourceProjectURL.deletingPathExtension().lastPathComponent
        let newStem = uniqueProjectStem(preferred: safeFilenameStem(oldStem))
        // Import collisions re-stem a native project. Preserve the validated
        // frame snapshot before copying so a Photos-backed, caption-only FCPXML
        // can still reopen from its sidecar after that identity change.
        let frameSnapshot = oldStem == newStem
            ? nil
            : try? frameSnapshotForIdentityChange(projectURL: sourceProjectURL)
        try fileManager.createDirectory(
            at: projectDirectoryURL,
            withIntermediateDirectories: true
        )
        let destinationFolderURL = projectDirectoryURL
            .appendingPathComponent(newStem, isDirectory: true)
        let destinationProjectURL = destinationFolderURL
            .appendingPathComponent("\(newStem).fcpxml")
            .standardizedFileURL
        let destinationAssetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(
            for: destinationProjectURL
        )

        do {
            try fileManager.createDirectory(
                at: destinationFolderURL,
                withIntermediateDirectories: false
            )
            try fileManager.copyItem(
                at: sourceProjectURL,
                to: destinationProjectURL
            )
            try fileManager.copyItem(
                at: sourceAssetsURL,
                to: destinationAssetsURL
            )
            if oldStem != newStem {
                try renameStemDerivedAssetFiles(
                    in: destinationAssetsURL,
                    oldStem: oldStem,
                    newStem: newStem
                )
                try saveFrameSnapshot(frameSnapshot, to: destinationProjectURL)
                rewriteManifestAfterStemChange(
                    projectURL: destinationProjectURL,
                    oldStem: oldStem,
                    newStem: newStem
                )
            }
            return destinationProjectURL
        } catch {
            try? fileManager.removeItem(at: destinationFolderURL)
            throw error
        }
    }

    @discardableResult
    func deleteProject(at url: URL) throws -> Bool {
        let projectURL = url.standardizedFileURL
        // The browser also lists a legacy folder whose FCPXML basename differs
        // from the folder name. Delete only its native document/assets, never
        // an arbitrary containing directory or separately exported media.
        guard projectURL.pathExtension.lowercased() == "fcpxml",
              Self.canonicalPath(projectURL.deletingLastPathComponent().deletingLastPathComponent())
                == Self.canonicalPath(projectDirectoryURL),
              Self.canonicalPath(projectURL).hasPrefix(Self.canonicalPath(projectDirectoryURL) + "/") else { return false }
        let recovery = recoverPendingProjectDeletions()
        guard !recovery.blockedProjectPaths.contains(Self.canonicalPath(projectURL)) else {
            throw Self.projectDeletionFailure(code: 2)
        }
        switch projectURL.pathExtension.lowercased() {
        case "fcpxml":
            return try deleteFCPXMLProject(at: projectURL)
        default:
            return false
        }
    }

    /// Inaccessible projects must remain available for a later deletion retry.
    /// fileExists returns false for both missing files and denied traversal.
    func isProjectMissing(at url: URL) throws -> Bool {
        // A native file in an uncommitted quarantine is recoverable, even when
        // this attempt cannot yet move it back. Do not let the home catalog
        // purge the entry while rollback remains pending.
        if recoverPendingProjectDeletions().preservesRecentEntry(at: url) { return false }
        do {
            _ = try fileManager.attributesOfItem(atPath: url.path)
            return false
        } catch {
            let failure = error as NSError
            guard failure.domain == NSCocoaErrorDomain,
                  [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) else { throw error }
            return true
        }
    }

    private func managedProjectURL(in folderURL: URL) -> URL? {
        let preferred = folderURL.appendingPathComponent(
            "\(folderURL.lastPathComponent).fcpxml"
        )
        if fileManager.fileExists(atPath: preferred.path) {
            return preferred.standardizedFileURL
        }
        let candidates = (try? fileManager.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return candidates.first {
            Self.managedProjectExtensions.contains($0.pathExtension.lowercased())
                && (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true
        }?.standardizedFileURL
    }

    /// Source media and separate SRT/MOV exports are not project documents.
    private func deleteFCPXMLProject(at projectURL: URL) throws -> Bool {
        let containerURL = projectURL.deletingLastPathComponent().standardizedFileURL
        guard try !isProjectMissing(at: projectURL) else { return false }
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let hasAssets = fileManager.fileExists(atPath: assets.path)
        try fileManager.createDirectory(at: projectDirectoryURL, withIntermediateDirectories: true)
        let quarantine = projectDirectoryURL.appendingPathComponent(
            Self.deletionQuarantinePrefix + UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: quarantine, withIntermediateDirectories: false)
        let journalURL = quarantine.appendingPathComponent(Self.deletionJournalFilename)
        let commitURL = quarantine.appendingPathComponent(Self.deletionCommitFilename)
        let journal = ProjectDeletionJournal(
            containerName: containerURL.lastPathComponent,
            projectFilename: projectURL.lastPathComponent,
            hasAssets: hasAssets
        )
        do {
            try Self.writeDeletionJournal(journal, to: journalURL)
            // Stage the document first so an interruption never leaves a
            // visible FCPXML whose required edit assets have already vanished.
            try fileManager.moveItem(at: projectURL, to: quarantine.appendingPathComponent(projectURL.lastPathComponent))
            if hasAssets {
                try fileManager.moveItem(at: assets, to: quarantine.appendingPathComponent(assets.lastPathComponent))
            }
            do {
                try Self.writeDeletionJournal(journal, to: commitURL)
            } catch let commitWriteError {
                switch readDeletionCommitState(at: commitURL, expected: journal, quarantine: quarantine) {
                case .committed:
                    cleanupCommittedDeletion(in: quarantine, journal: journal)
                    removeEmptyProjectContainerIfPossible(containerURL)
                    return true
                case .absent:
                    throw commitWriteError
                case .indeterminate:
                    throw Self.projectDeletionFailure(code: 3, primaryError: commitWriteError)
                }
            }
        } catch let primaryError {
            switch readDeletionCommitState(at: commitURL, expected: journal, quarantine: quarantine) {
            case .committed:
                cleanupCommittedDeletion(in: quarantine, journal: journal)
                removeEmptyProjectContainerIfPossible(containerURL)
                return true
            case .indeterminate:
                // The marker may have reached disk. Preserve the staged pair
                // until recovery can establish whether deletion committed.
                throw Self.projectDeletionFailure(code: 3, primaryError: primaryError)
            case .absent:
                break
            }
            do {
                try restoreUncommittedDeletion(in: quarantine, journal: journal)
            } catch let rollbackError {
                throw Self.projectDeletionFailure(
                    code: 1,
                    underlyingError: rollbackError,
                    primaryError: primaryError
                )
            }
            try? fileManager.removeItem(at: quarantine)
            throw primaryError
        }
        // Once both native paths are staged and the durable commit marker is
        // present, cleanup can retry later without making the project visible.
        cleanupCommittedDeletion(in: quarantine, journal: journal)
        removeEmptyProjectContainerIfPossible(containerURL)
        return true
    }

    private func recoverPendingProjectDeletions() -> ProjectDeletionRecoveryResult {
        var result = ProjectDeletionRecoveryResult()
        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(
                at: projectDirectoryURL, includingPropertiesForKeys: [.isDirectoryKey], options: [])
        } catch {
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain,
               [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) {
                return result
            }
            result.hasUnattributedPendingDeletion = true
            return result
        }
        for quarantine in entries where quarantine.lastPathComponent.hasPrefix(Self.deletionQuarantinePrefix) {
            let values = try? quarantine.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true,
                  Self.isDeletionQuarantineName(quarantine.lastPathComponent) else {
                // An interrupted or foreign quarantine name cannot establish
                // a deletion outcome. Preserve its data and affected recents;
                // never follow a symbolic link to inspect unrelated contents.
                if values?.isDirectory == true, values?.isSymbolicLink != true {
                    result.hasUnattributedPendingDeletion = hasNonemptyOrUnreadableDeletionQuarantine(quarantine)
                        || result.hasUnattributedPendingDeletion
                } else {
                    result.hasUnattributedPendingDeletion = true
                }
                continue
            }
            do {
                let journalURL = quarantine.appendingPathComponent(Self.deletionJournalFilename)
                guard fileManager.fileExists(atPath: journalURL.path) else {
                    // Cleanup can remove the intent after the committed data
                    // has already been deleted. The marker is a duplicate,
                    // validated recovery source for that final cleanup step.
                    let commitURL = quarantine.appendingPathComponent(Self.deletionCommitFilename)
                    if fileManager.fileExists(atPath: commitURL.path) {
                        let committedJournal = try JSONDecoder().decode(
                            ProjectDeletionJournal.self,
                            from: Data(contentsOf: commitURL)
                        )
                        try validateDeletionJournal(committedJournal, quarantine: quarantine)
                        guard readDeletionCommitState(at: commitURL, expected: committedJournal, quarantine: quarantine) == .committed else {
                            result.hasUnattributedPendingDeletion = hasNonemptyOrUnreadableDeletionQuarantine(quarantine)
                                || result.hasUnattributedPendingDeletion
                            continue
                        }
                        cleanupCommittedDeletion(in: quarantine, journal: committedJournal)
                        continue
                    }
                    if (try? fileManager.contentsOfDirectory(atPath: quarantine.path).isEmpty) == true {
                        try? fileManager.removeItem(at: quarantine)
                    } else {
                        result.hasUnattributedPendingDeletion = true
                    }
                    continue
                }
                let journal = try JSONDecoder().decode(ProjectDeletionJournal.self, from: Data(contentsOf: journalURL))
                try validateDeletionJournal(journal, quarantine: quarantine)
                let projectURL = projectDirectoryURL
                    .appendingPathComponent(journal.containerName, isDirectory: true)
                    .appendingPathComponent(journal.projectFilename)
                switch readDeletionCommitState(
                    at: quarantine.appendingPathComponent(Self.deletionCommitFilename),
                    expected: journal,
                    quarantine: quarantine
                ) {
                case .committed:
                    cleanupCommittedDeletion(in: quarantine, journal: journal)
                case .absent:
                    do {
                        try restoreUncommittedDeletion(in: quarantine, journal: journal)
                        try? fileManager.removeItem(at: quarantine)
                    } catch {
                        result.blockedProjectPaths.insert(Self.canonicalPath(projectURL))
                    }
                case .indeterminate:
                    result.blockedProjectPaths.insert(Self.canonicalPath(projectURL))
                }
            } catch {
                // Corrupt or foreign quarantine state is retained untouched.
                if hasNonemptyOrUnreadableDeletionQuarantine(quarantine) {
                    result.hasUnattributedPendingDeletion = true
                }
            }
        }
        return result
    }

    private func hasNonemptyOrUnreadableDeletionQuarantine(_ quarantine: URL) -> Bool {
        do {
            return try !fileManager.contentsOfDirectory(atPath: quarantine.path).isEmpty
        } catch {
            return true
        }
    }

    private func validateDeletionJournal(_ journal: ProjectDeletionJournal, quarantine: URL) throws {
        let rootPath = Self.canonicalPath(projectDirectoryURL)
        let containerURL = projectDirectoryURL.appendingPathComponent(journal.containerName, isDirectory: true)
        let containerValues = try? fileManager.attributesOfItem(atPath: containerURL.path)
        let containerIsSymlink = (containerValues?[.type] as? FileAttributeType) == .typeSymbolicLink
        guard journal.schema == ProjectDeletionJournal.schemaVersion,
              Self.isSinglePathComponent(journal.containerName),
              Self.isSinglePathComponent(journal.projectFilename),
              journal.projectFilename.lowercased().hasSuffix(".fcpxml"),
              Self.canonicalPath(containerURL).hasPrefix(rootPath + "/"),
              !containerIsSymlink,
              Self.canonicalPath(quarantine.deletingLastPathComponent()) == Self.canonicalPath(projectDirectoryURL),
              Self.canonicalPath(quarantine).hasPrefix(Self.canonicalPath(projectDirectoryURL) + "/"),
              Self.isDeletionQuarantineName(quarantine.lastPathComponent) else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    private func restoreUncommittedDeletion(in quarantine: URL, journal: ProjectDeletionJournal) throws {
        try validateDeletionJournal(journal, quarantine: quarantine)
        let container = projectDirectoryURL.appendingPathComponent(journal.containerName, isDirectory: true)
        let project = container.appendingPathComponent(journal.projectFilename)
        let stagedProject = quarantine.appendingPathComponent(journal.projectFilename)
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: project)
        try fileManager.createDirectory(at: container, withIntermediateDirectories: true)
        if journal.hasAssets {
            let stagedAssets = quarantine.appendingPathComponent(assets.lastPathComponent)
            if fileManager.fileExists(atPath: stagedAssets.path) {
                guard !fileManager.fileExists(atPath: assets.path) else { throw CocoaError(.fileWriteFileExists) }
                try fileManager.moveItem(at: stagedAssets, to: assets)
            } else if !fileManager.fileExists(atPath: assets.path) {
                throw CocoaError(.fileReadNoSuchFile)
            }
        }
        if fileManager.fileExists(atPath: stagedProject.path) {
            guard !fileManager.fileExists(atPath: project.path) else { throw CocoaError(.fileWriteFileExists) }
            try fileManager.moveItem(at: stagedProject, to: project)
        } else if !fileManager.fileExists(atPath: project.path) {
            throw CocoaError(.fileReadNoSuchFile)
        }
    }

    private func cleanupCommittedDeletion(in quarantine: URL, journal: ProjectDeletionJournal) {
        do {
            try validateDeletionJournal(journal, quarantine: quarantine)
            let commitURL = quarantine.appendingPathComponent(Self.deletionCommitFilename)
            guard readDeletionCommitState(at: commitURL, expected: journal, quarantine: quarantine) == .committed else { return }
            let stagedProject = quarantine.appendingPathComponent(journal.projectFilename)
            if fileManager.fileExists(atPath: stagedProject.path) { try fileManager.removeItem(at: stagedProject) }
            if journal.hasAssets {
                let projectURL = projectDirectoryURL.appendingPathComponent(journal.containerName, isDirectory: true)
                    .appendingPathComponent(journal.projectFilename)
                let stagedAssets = quarantine.appendingPathComponent(
                    TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL).lastPathComponent)
                if fileManager.fileExists(atPath: stagedAssets.path) { try fileManager.removeItem(at: stagedAssets) }
            }
            let journalURL = quarantine.appendingPathComponent(Self.deletionJournalFilename)
            if fileManager.fileExists(atPath: journalURL.path) {
                try fileManager.removeItem(at: journalURL)
            }
            try fileManager.removeItem(at: commitURL)
            try fileManager.removeItem(at: quarantine)
        } catch {
            // The committed marker remains with any undeleted data, so the next
            // project listing or deletion retries cleanup without restoration.
        }
    }

    private func readDeletionCommitState(
        at url: URL,
        expected journal: ProjectDeletionJournal,
        quarantine: URL
    ) -> DeletionCommitState {
        do {
            let data = try Data(contentsOf: url)
            let marker = try JSONDecoder().decode(ProjectDeletionJournal.self, from: data)
            try validateDeletionJournal(marker, quarantine: quarantine)
            guard marker.containerName == journal.containerName,
                  marker.projectFilename == journal.projectFilename,
                  marker.hasAssets == journal.hasAssets,
                  marker.schema == journal.schema else { return .indeterminate }
            return .committed
        } catch {
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain,
               [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) {
                return .absent
            }
            return .indeterminate
        }
    }

    private func removeEmptyProjectContainerIfPossible(_ containerURL: URL) {
        do {
            if try fileManager.contentsOfDirectory(atPath: containerURL.path).isEmpty {
                try fileManager.removeItem(at: containerURL)
            }
        } catch {
            // The native project is already logically deleted. Empty-container
            // cleanup is opportunistic and must not turn success into failure.
        }
    }

    private static func projectDeletionFailure(
        code: Int,
        underlyingError: Error? = nil,
        primaryError: Error? = nil
    ) -> CocoaError {
        var diagnosticInfo: [String: Any] = [:]
        if let underlyingError { diagnosticInfo[NSUnderlyingErrorKey] = underlyingError }
        if let primaryError { diagnosticInfo["TaptionPrimaryDeletionError"] = primaryError }
        let diagnostic = NSError(
            domain: "Taption.LocalProjectDeletion",
            code: code,
            userInfo: diagnosticInfo
        )
        return CocoaError(.fileWriteNoPermission, userInfo: [NSUnderlyingErrorKey: diagnostic])
    }

    private static func writeDeletionJournal(_ journal: ProjectDeletionJournal, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(journal).write(to: url, options: .atomic)
    }

    private static func isSinglePathComponent(_ value: String) -> Bool {
        !value.isEmpty && value != "." && value != ".."
            && !value.contains("/") && !value.contains("\\")
    }

    private static func isDeletionQuarantineName(_ value: String) -> Bool {
        guard value.hasPrefix(deletionQuarantinePrefix) else { return false }
        return UUID(uuidString: String(value.dropFirst(deletionQuarantinePrefix.count))) != nil
    }

    /// Owner V1: renames a managed project on disk. The result is always a
    /// `<name>/<name>.fcpxml` lightweight project folder with its generated
    /// `<name>.assets` tree. The source media remains externally referenced.
    /// Rewrites the manifest's
    /// asset-directory references (both the bare `base_dir` and the `path`
    /// prefixes) so the reader — which resolves asset paths relative to the
    /// project file — still finds them. Returns the new project URL, or `nil` if
    /// the URL is not a managed `.fcpxml`. A no-op when the name is unchanged.
    @discardableResult
    func renameProject(at url: URL, to newName: String) throws -> URL? {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL),
              projectURL.pathExtension.lowercased() == "fcpxml",
              fileManager.fileExists(atPath: projectURL.path) else {
            return nil
        }
        let oldStem = projectURL.deletingPathExtension().lastPathComponent
        let requestedStem = safeFilenameStem(normalizedProjectName(newName))
        guard requestedStem != oldStem else { return projectURL }
        let newStem = uniqueProjectStem(preferred: requestedStem)
        let destinationFolderURL = projectDirectoryURL
            .appendingPathComponent(newStem, isDirectory: true)
        let destinationURL = destinationFolderURL
            .appendingPathComponent("\(newStem).fcpxml")
            .standardizedFileURL

        // The project file is FCPXML — XML, not JSON. The previous
        // implementation JSON-parsed it here and threw before any file
        // moved, so renaming silently never took effect. The XML references
        // media by bare filename only (never through "<stem>.assets/"), so
        // the file moves untouched; everything stem-derived — the assets
        // directory, the canonical "<stem>.srt", and the manifest's name
        // fields — is renamed alongside it, with rollback if a move fails.
        let oldAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let newAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: destinationURL)
        let frameSnapshot = try frameSnapshotForIdentityChange(projectURL: projectURL)
        try fileManager.createDirectory(at: destinationFolderURL, withIntermediateDirectories: false)
        var movedProject = false
        var movedAssets = false
        var renamedAssetFiles = false
        do {
            try fileManager.moveItem(at: projectURL, to: destinationURL)
            movedProject = true
            if fileManager.fileExists(atPath: oldAssets.path) {
                try fileManager.moveItem(at: oldAssets, to: newAssets)
                movedAssets = true
            }
            try renameStemDerivedAssetFiles(in: newAssets, oldStem: oldStem, newStem: newStem)
            renamedAssetFiles = true
            try saveFrameSnapshot(frameSnapshot, to: destinationURL)
        } catch {
            if renamedAssetFiles {
                try? renameStemDerivedAssetFiles(in: newAssets, oldStem: newStem, newStem: oldStem)
            }
            if movedAssets {
                try? fileManager.moveItem(at: newAssets, to: oldAssets)
            }
            if movedProject {
                try? fileManager.moveItem(at: destinationURL, to: projectURL)
            }
            if (try? fileManager.contentsOfDirectory(atPath: destinationFolderURL.path))?.isEmpty == true {
                try? fileManager.removeItem(at: destinationFolderURL)
            }
            throw error
        }
        removeEmptySourceProjectFolder(for: projectURL)
        rewriteManifestAfterStemChange(
            projectURL: destinationURL,
            oldStem: oldStem,
            newStem: newStem
        )
        return destinationURL
    }

    func projectBrowserMemo(for url: URL) -> String? {
        let metadataURL = projectBrowserMetadataURL(for: url)
        guard let data = try? Data(contentsOf: metadataURL),
              data.count <= 4_096,
              let metadata = try? JSONDecoder().decode(TaptionProjectBrowserMetadataRecord.self, from: data),
              metadata.schemaVersion == TaptionProjectBrowserMetadataRecord.schema else {
            return nil
        }
        let normalized = normalizedProjectMemo(metadata.memo)
        return normalized.isEmpty ? nil : normalized
    }

    @discardableResult
    func editProject(at url: URL, title: String, memo: String) throws -> URL? {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL) else { return nil }
        let metadataURL = projectBrowserMetadataURL(for: projectURL)
        let previousData = try? Data(contentsOf: metadataURL)
        try saveProjectBrowserMemo(memo, for: projectURL)
        do {
            guard let editedURL = try renameProject(at: projectURL, to: title) else {
                restoreProjectBrowserMetadata(previousData, at: metadataURL)
                return nil
            }
            return editedURL
        } catch {
            restoreProjectBrowserMetadata(previousData, at: metadataURL)
            throw error
        }
    }

    private func restoreProjectBrowserMetadata(_ data: Data?, at url: URL) {
        if let data {
            try? data.write(to: url, options: .atomic)
        } else {
            try? fileManager.removeItem(at: url)
        }
    }

    private func projectBrowserMetadataURL(for projectURL: URL) -> URL {
        TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .appendingPathComponent("project-browser-metadata.json")
    }

    private func saveProjectBrowserMemo(_ memo: String, for projectURL: URL) throws {
        let metadataURL = projectBrowserMetadataURL(for: projectURL)
        let normalized = normalizedProjectMemo(memo)
        try fileManager.createDirectory(
            at: metadataURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if normalized.isEmpty {
            if fileManager.fileExists(atPath: metadataURL.path) {
                try fileManager.removeItem(at: metadataURL)
            }
            return
        }
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        try encoder.encode(TaptionProjectBrowserMetadataRecord(memo: normalized))
            .write(to: metadataURL, options: .atomic)
    }

    private func normalizedProjectMemo(_ memo: String) -> String {
        let lineNormalized = memo.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        return String(lineNormalized.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
    }

    /// Owner V1: duplicates a managed project into a new lightweight project
    /// folder with its own copied generated assets. Source video files are not
    /// copied and remain external references.
    @discardableResult
    func duplicateProject(at url: URL) throws -> URL? {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL),
              projectURL.pathExtension.lowercased() == "fcpxml",
              fileManager.fileExists(atPath: projectURL.path) else {
            return nil
        }
        let oldStem = projectURL.deletingPathExtension().lastPathComponent
        let newStem = uniqueProjectStem(preferred: safeFilenameStem("\(oldStem) copy"))
        let destinationFolderURL = projectDirectoryURL
            .appendingPathComponent(newStem, isDirectory: true)
        let destinationURL = destinationFolderURL
            .appendingPathComponent("\(newStem).fcpxml")
            .standardizedFileURL

        // Same FCPXML reality as renameProject: copy the XML file byte-for-
        // byte and re-stem the copied sidecars instead of JSON-rewriting the
        // project file (which is not JSON and used to throw here).
        let oldAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let newAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: destinationURL)
        let frameSnapshot = try frameSnapshotForIdentityChange(projectURL: projectURL)
        try fileManager.createDirectory(at: destinationFolderURL, withIntermediateDirectories: false)
        do {
            try fileManager.copyItem(at: projectURL, to: destinationURL)
            if fileManager.fileExists(atPath: oldAssets.path) {
                try fileManager.copyItem(at: oldAssets, to: newAssets)
            }
            try renameStemDerivedAssetFiles(in: newAssets, oldStem: oldStem, newStem: newStem)
            try saveFrameSnapshot(frameSnapshot, to: destinationURL)
        } catch {
            try? fileManager.removeItem(at: destinationFolderURL)
            throw error
        }
        rewriteManifestAfterStemChange(
            projectURL: destinationURL,
            oldStem: oldStem,
            newStem: newStem
        )
        return destinationURL
    }

    private struct FrameIdentitySnapshot {
        let hydrated: AISSProjectTimelineFrameSidecarStore.Hydrated
        let canonicalFCPXML: Data
        let canonicalSRT: Data
    }

    /// Photos projects can have a caption-only FCPXML spine: their native clip
    /// map lives in these sidecars. A filename change must rebind all three
    /// files together instead of making the valid frame fast path unreachable.
    private func frameSnapshotForIdentityChange(projectURL: URL) throws -> FrameIdentitySnapshot? {
        guard fileManager.fileExists(
            atPath: AISSProjectTimelineFrameSidecarStore.manifestURL(projectURL: projectURL).path
        ) else { return nil }
        let canonicalFCPXML = try Data(contentsOf: projectURL)
        let canonicalSRT = try Data(contentsOf: TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL))
        guard case .restored(let hydrated) = AISSProjectTimelineFrameSidecarStore.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent,
            canonicalFCPXMLData: canonicalFCPXML,
            canonicalSRTData: canonicalSRT,
            fileManager: fileManager
        ) else { throw CocoaError(.fileReadCorruptFile) }
        return FrameIdentitySnapshot(hydrated: hydrated, canonicalFCPXML: canonicalFCPXML, canonicalSRT: canonicalSRT)
    }

    private func saveFrameSnapshot(_ snapshot: FrameIdentitySnapshot?, to projectURL: URL) throws {
        guard let snapshot else { return }
        let hydrated = snapshot.hydrated
        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let staging = assets.appendingPathComponent(".frame-identity-\(UUID().uuidString)", isDirectory: true)
        let stagedProject = staging.appendingPathComponent(projectURL.lastPathComponent)
        // The canonical writer may invalidate a torn manifest. Run it in an
        // isolated directory first, retaining the original triple until every
        // replacement can be committed. No failed write consumes native data.
        guard AISSProjectTimelineFrameSidecarStore.save(
            subtitleRecords: hydrated.subtitles,
            clipRecords: hydrated.clips,
            timelineFillerState: hydrated.manifest.timelineFillerState ?? .empty,
            fps: hydrated.manifest.fps,
            totalFrames: hydrated.manifest.totalFrames,
            canonicalFCPXMLData: snapshot.canonicalFCPXML,
            canonicalSRTData: snapshot.canonicalSRT,
            saveGeneration: hydrated.manifest.saveGeneration,
            projectIdentity: projectURL.lastPathComponent,
            projectURL: stagedProject,
            fileManager: fileManager
        ) else {
            try? fileManager.removeItem(at: staging)
            throw CocoaError(.fileWriteUnknown)
        }
        let stagedAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: stagedProject)
        let filenames = [
            AISSProjectTimelineFrameSidecarStore.subtitleSidecarFilename,
            AISSProjectTimelineFrameSidecarStore.clipSidecarFilename,
            AISSProjectTimelineFrameSidecarStore.manifestFilename
        ]
        var backedUp: [String] = []
        do {
            for filename in filenames {
                let destination = assets.appendingPathComponent(filename)
                try fileManager.moveItem(at: destination, to: staging.appendingPathComponent(filename))
                backedUp.append(filename)
                try fileManager.moveItem(at: stagedAssets.appendingPathComponent(filename), to: destination)
            }
        } catch {
            var rollbackComplete = true
            for filename in backedUp.reversed() {
                do {
                    let destination = assets.appendingPathComponent(filename)
                    if fileManager.fileExists(atPath: destination.path) {
                        try fileManager.removeItem(at: destination)
                    }
                    try fileManager.moveItem(at: staging.appendingPathComponent(filename), to: destination)
                } catch { rollbackComplete = false }
            }
            if rollbackComplete { try? fileManager.removeItem(at: staging) }
            throw error
        }
        try? fileManager.removeItem(at: staging)
    }

    /// Reads the project manifest and rewrites every asset-directory reference
    /// from `<fromAssetStem>.assets` to `<toAssetStem>.assets`.
    /// Renames the stem-derived files inside an assets directory. Per-track
    /// subtitle files and the VAD asset use fixed names and stay put. A
    /// missing file is not an error — older projects may predate a sidecar.
    private func renameStemDerivedAssetFiles(
        in assetsURL: URL,
        oldStem: String,
        newStem: String
    ) throws {
        let oldSRT = assetsURL.appendingPathComponent("\(oldStem).srt")
        let newSRT = assetsURL.appendingPathComponent("\(newStem).srt")
        let oldBackupSRT = assetsURL.appendingPathComponent("\(oldStem).backup.srt")
        let newBackupSRT = assetsURL.appendingPathComponent("\(newStem).backup.srt")
        let stemDerivedPairs = [
            (oldSRT, newSRT),
            (oldBackupSRT, newBackupSRT),
            (
                SubtitleMetadataSidecar.sidecarURL(forSRTURL: oldSRT),
                SubtitleMetadataSidecar.sidecarURL(forSRTURL: newSRT)
            )
        ]
        var renamed: [(URL, URL)] = []
        do {
            for (oldURL, newURL) in stemDerivedPairs where fileManager.fileExists(atPath: oldURL.path) {
                try fileManager.moveItem(at: oldURL, to: newURL)
                renamed.append((oldURL, newURL))
            }
        } catch {
            for (oldURL, newURL) in renamed.reversed() {
                try? fileManager.moveItem(at: newURL, to: oldURL)
            }
            throw error
        }
    }

    private func removeEmptySourceProjectFolder(for projectURL: URL) {
        let containerURL = projectURL.deletingLastPathComponent().standardizedFileURL
        guard containerURL != projectDirectoryURL.standardizedFileURL,
              containerURL.deletingLastPathComponent().standardizedFileURL
                == projectDirectoryURL.standardizedFileURL,
              ((try? fileManager.contentsOfDirectory(atPath: containerURL.path)) ?? []).isEmpty else {
            return
        }
        try? fileManager.removeItem(at: containerURL)
    }

    /// Rewrites the real manifest schema (`taption.fcpxml_project_assets.v1`):
    /// `project_filename` plus each entry's stem-prefixed `relative_path`.
    /// Entry hashes stay valid — the contents did not change, only names.
    /// Best-effort by design: no reader resolves paths through the manifest
    /// (it is an identity/hash ledger), and the renamed project must not be
    /// rolled back over unreadable ledger metadata.
    private func rewriteManifestAfterStemChange(
        projectURL: URL,
        oldStem: String,
        newStem: String
    ) {
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: projectURL)
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(TaptionProjectAssetManifest.self, from: data) else {
            return
        }
        let renamed = manifest.renamingProject(
            from: oldStem,
            to: newStem,
            projectFilename: projectURL.lastPathComponent
        )
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        do {
            let encoded = try encoder.encode(renamed)
            try encoded.write(to: manifestURL, options: .atomic)
        } catch {
            // Renaming the project folder already succeeded by this point, so a
            // stale manifest is a silent divergence: the folder moves but the
            // asset list still points at the old name. Log it so it can be seen.
            AutomationLogger.shared.log(
                "project_asset_manifest_rename_write_failed",
                fields: [
                    "status": .string("error"),
                    "path": .string(AutomationLogger.pathTail(manifestURL)),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    }

    /// A project-folder name that does not collide with an existing folder.
    private func uniqueProjectStem(preferred: String) -> String {
        var candidate = preferred
        var suffix = 1
        while stemIsTaken(candidate) {
            candidate = "\(preferred)_\(suffix)"
            suffix += 1
        }
        return candidate
    }

    private func stemIsTaken(_ stem: String) -> Bool {
        let projectFolder = projectDirectoryURL.appendingPathComponent(stem, isDirectory: true)
        return fileManager.fileExists(atPath: projectFolder.path)
    }

    /// New native projects are lightweight folders. Only generated project
    /// artifacts live here; source videos remain external absolute references.
    func newFCPXMLProjectURL(projectName: String) -> URL {
        let stem = uniqueProjectStem(preferred: safeFilenameStem(normalizedProjectName(projectName)))
        return projectDirectoryURL
            .appendingPathComponent(stem, isDirectory: true)
            .appendingPathComponent("\(stem).fcpxml")
            .standardizedFileURL
    }

    @MainActor
    func save(_ request: LocalAISSProjectSaveRequest) throws -> LocalAISSProjectSaveResult {
        try fileManager.createDirectory(at: projectDirectoryURL, withIntermediateDirectories: true)

        let projectName = normalizedProjectName(request.projectName)
        let projectURL = resolvedProjectURL(
            projectName: projectName,
            existingProjectURL: request.existingProjectURL
        )
        let assetDirectoryName = "\(projectURL.deletingPathExtension().lastPathComponent).assets"
        let subtitlesDirectory = projectURL
            .deletingLastPathComponent()
            .appendingPathComponent(assetDirectoryName, isDirectory: true)
            .appendingPathComponent("subtitles", isDirectory: true)
        try fileManager.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)

        let finalSRTURL = subtitlesDirectory.appendingPathComponent("final.srt")
        let finalContent = SRTExport.contents(
            for: request.subtitles,
            speakerColorMode: request.speakerColorMode,
            styleSettings: request.styleSettings
        )
        try finalContent.write(to: finalSRTURL, atomically: true, encoding: .utf8)

        let finalRelativePath = "\(assetDirectoryName)/subtitles/final.srt"
        let referenceTracks = try writeReferenceTracks(
            request.referenceTracks,
            assetDirectoryName: assetDirectoryName,
            subtitlesDirectory: subtitlesDirectory
        )
        let manifest = projectManifest(
            request: request,
            projectName: projectName,
            assetDirectoryName: assetDirectoryName,
            finalRelativePath: finalRelativePath,
            referenceTracks: referenceTracks
        )
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: projectURL, options: .atomic)

        return LocalAISSProjectSaveResult(
            projectURL: projectURL,
            finalSRTURL: finalSRTURL,
            projectName: projectName,
            subtitleCount: request.subtitles.filter { !$0.isGap }.count,
            referenceTrackCount: referenceTracks.count
        )
    }

    private func resolvedProjectURL(projectName: String, existingProjectURL: URL?) -> URL {
        if isManagedProjectURL(existingProjectURL), let existingProjectURL {
            return existingProjectURL.standardizedFileURL
        }

        let baseName = safeFilenameStem(projectName)
        return projectDirectoryURL.appendingPathComponent("\(baseName).aissproj").standardizedFileURL
    }

    private func writeReferenceTracks(
        _ tracks: [AISSProjectReferenceTrackSnapshot],
        assetDirectoryName: String,
        subtitlesDirectory: URL
    ) throws -> [[String: Any]] {
        var written: [[String: Any]] = []
        var usedNames = Set(["final"])
        for (index, snapshot) in tracks.enumerated() {
            guard let content = referenceTrackContent(snapshot) else { continue }
            let base = safeFilenameStem(snapshot.track.key.isEmpty ? "reference_\(index + 1)" : snapshot.track.key)
            let uniqueBase = uniqueName(base, usedNames: &usedNames)
            let filename = "\(uniqueBase).srt"
            let url = subtitlesDirectory.appendingPathComponent(filename)
            try content.write(to: url, atomically: true, encoding: .utf8)
            written.append([
                "key": uniqueBase,
                "path": "\(assetDirectoryName)/subtitles/\(filename)",
                "format": snapshot.track.format,
                "source": snapshot.source,
                "segment_count": snapshot.preservedSegmentCount,
                "signature": ""
            ])
        }
        return written
    }

    private func referenceTrackContent(_ snapshot: AISSProjectReferenceTrackSnapshot) -> String? {
        if let rawContent = snapshot.rawContent {
            return rawContent
        }
        guard let trackURL = snapshot.trackURL else { return nil }
        return try? String(contentsOf: trackURL, encoding: .utf8)
    }

    @MainActor
    private func projectManifest(
        request: LocalAISSProjectSaveRequest,
        projectName: String,
        assetDirectoryName: String,
        finalRelativePath: String,
        referenceTracks: [[String: Any]]
    ) -> [String: Any] {
        let fps = FrameClockSync.normalizeFPS(request.nleTimelinePrimaryFPS ?? request.videoState.fps)
        let nleClips = request.nleTimelineClips.filter(\.isVideoTimelineClip)
        let hasNLETimeline = !nleClips.isEmpty
        let subtitleDuration = request.subtitles.map(\.end).max() ?? 0
        let nleTimelineEndFrame = nleClips.map(\.timelineEndFrame).max() ?? 0
        let baseDuration = max(request.videoState.durationFrameTime, subtitleDuration)
        let totalFrames = max(
            request.videoState.totalFrames,
            nleTimelineEndFrame,
            FrameClockSync.frameCount(duration: baseDuration, fps: fps)
        )
        let duration = max(baseDuration, FrameClockSync.time(for: totalFrames, fps: fps))
        let width = max(0, Int(request.videoState.resolution.width.rounded()))
        let height = max(0, Int(request.videoState.resolution.height.rounded()))
        let media = mediaDescriptor(for: request)
        let primaryClipPath = nleClips.first.map(sourcePath) ?? media.path
        let primaryDisplayName = nonEmpty(nleClips.first?.displayName) ?? media.displayName
        let mode = hasNLETimeline ? "multiclip" : "single"
        let cutBoundaryPayload = cutBoundaryPayload(
            for: request.cutBoundaries,
            fps: fps,
            totalFrames: totalFrames
        )
        let analysis: [String: Any] = [
            "cut_boundary_schema": "cut_boundary.v1",
            "cut_boundaries": cutBoundaryPayload.confirmed,
            "cut_boundary_provisional_schema": "cut_boundary.provisional.v1",
            "cut_boundary_provisional_boundaries": cutBoundaryPayload.provisional,
            "marker_schema": "marker.v1",
            "markers": markerPayload(for: request.markers, fps: fps, totalFrames: totalFrames)
        ]
        let mediaFiles = hasNLETimeline
            ? orderedUnique(nleClips.map(sourcePath).filter { !$0.isEmpty })
            : (media.path.isEmpty ? [] : [media.path])
        let finalTrack: [String: Any] = [
            "key": "final",
            "path": finalRelativePath,
            "format": "srt",
            "source": "FINAL",
            "segment_count": request.subtitles.filter { !$0.isGap }.count,
            "signature": ""
        ]
        var tracks: [String: Any] = ["final": finalTrack]
        for track in referenceTracks {
            guard let key = track["key"] as? String else { continue }
            tracks[key] = track
        }

        return [
            "app": "taption",
            "version": "1",
            "phase": "mobile",
            "project_name": projectName,
            "storage_schema": "external_srt",
            "mode": mode,
            "analysis": analysis,
            "video": [
                "primary_path": primaryClipPath,
                "media_source": hasNLETimeline ? mediaSource(for: primaryClipPath) : media.source,
                "photo_library_identifier": media.photoLibraryIdentifier,
                "display_name": primaryDisplayName,
                "media_kind": "video",
                "duration_sec": duration,
                "primary_fps": fps,
                "frame_duration": FrameTimeQuantizer.frameDurationSeconds(fps: fps),
                "total_frames": totalFrames,
                "width": width,
                "height": height,
                "resolution": width > 0 && height > 0 ? "\(width)x\(height)" : "",
                "clip_count": hasNLETimeline ? nleClips.count : (media.path.isEmpty ? 0 : 1)
            ],
            "timeline": [
                "total_duration": duration,
                "timebase": [
                    "unit": "frame",
                    "primary_fps": fps,
                    "total_frames": totalFrames
                ],
                "tracks": hasNLETimeline
                    ? timelineTracks(for: nleClips)
                    : fallbackTimelineTracks(
                        mediaPath: media.path,
                        duration: duration,
                        totalFrames: totalFrames,
                        fps: fps,
                        width: width,
                        height: height
                    )
            ],
            "subtitles": [
                "srt_path": finalRelativePath,
                "storage": "external_srt",
                "segment_count": request.subtitles.filter { !$0.isGap }.count,
                "segment_signature": "",
                "external_tracks": ["final": finalTrack]
            ],
            "asset_storage": [
                "mode": "external_srt",
                "base_dir": assetDirectoryName,
                "timebase": [
                    "unit": "frame",
                    "primary_fps": fps
                ],
                "tracks": tracks
            ],
            "editor_state": [
                "schema": "taption_local_project_v1",
                "mode": mode,
                "media_files": mediaFiles,
                "multiclip": [
                    "selected_clip_id": request.selectedNLEClipID ?? "",
                    "clip_count": hasNLETimeline ? nleClips.count : 0,
                    "primary_fps": fps
                ],
                "video_canvas": request.videoCanvasDisplaySettings.projectManifestDictionary,
                "analysis": analysis,
                "subtitles": [
                    "storage": "external_srt",
                    "srt_path": finalRelativePath,
                    "segment_count": request.subtitles.filter { !$0.isGap }.count
                ],
                "stt": [
                    "external_tracks": Dictionary<String, Any>(
                        uniqueKeysWithValues: referenceTracks.compactMap { track in
                            guard let key = track["key"] as? String else { return nil }
                            return (key, track)
                        }
                    )
                ],
                "workspace": [
                    "last_playhead": request.videoState.currentFrameTime
                ]
            ]
        ]
    }

    private func cutBoundaryPayload(
        for boundaries: [AISSProjectCutBoundary],
        fps: Double,
        totalFrames: Int
    ) -> (confirmed: [[String: Any]], provisional: [[String: Any]]) {
        var confirmed: [[String: Any]] = []
        var provisional: [[String: Any]] = []
        let resolvedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = max(1, totalFrames)
        for boundary in boundaries.sorted(by: cutBoundarySort) {
            let frame = FrameClockSync.clampedFrame(boundary.frame, totalFrames: resolvedTotalFrames)
            guard frame > 0, frame < resolvedTotalFrames else { continue }
            let row = cutBoundaryRow(
                boundary,
                frame: frame,
                fps: resolvedFPS
            )
            switch boundary.kind {
            case .exact:
                confirmed.append(row)
            case .detected:
                provisional.append(row)
            }
        }
        return (confirmed, provisional)
    }

    private func cutBoundaryRow(
        _ boundary: AISSProjectCutBoundary,
        frame: Int,
        fps: Double
    ) -> [String: Any] {
        let resolvedFPS = FrameClockSync.normalizeFPS(boundary.fps > 0 ? boundary.fps : fps)
        let time = boundary.time > 0
            ? boundary.time
            : FrameClockSync.time(for: frame, fps: resolvedFPS)
        return [
            "timeline_frame": frame,
            "frame": frame,
            "timeline_sec": time,
            "time": time,
            "timeline_frame_rate": resolvedFPS,
            "fps": resolvedFPS,
            "source": nonEmpty(boundary.source) ?? "taption",
            "detector": nonEmpty(boundary.detector) ?? "timeline-cut-boundary-store",
            "status": nonEmpty(boundary.status) ?? (boundary.kind == .exact ? "confirmed" : "provisional")
        ]
    }

    private func cutBoundarySort(_ lhs: AISSProjectCutBoundary, _ rhs: AISSProjectCutBoundary) -> Bool {
        if lhs.frame == rhs.frame {
            return lhs.kind.rawValue < rhs.kind.rawValue
        }
        return lhs.frame < rhs.frame
    }

    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    private func markerPayload(
        for markers: [TaptionProjectMarkerRecord],
        fps: Double,
        totalFrames: Int
    ) -> [[String: Any]] {
        let resolvedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = max(0, totalFrames)
        var seenFrames = Set<Int>()
        var rows: [[String: Any]] = []
        for marker in markers.sorted(by: { $0.frame < $1.frame }) {
            let frame = FrameClockSync.clampedFrame(marker.frame, totalFrames: resolvedTotalFrames)
            guard !seenFrames.contains(frame) else { continue }
            seenFrames.insert(frame)
            let markerFPS = FrameClockSync.normalizeFPS(marker.fps > 0 ? marker.fps : resolvedFPS)
            let time = marker.time > 0
                ? marker.time
                : FrameClockSync.time(for: frame, fps: markerFPS)
            rows.append([
                "id": nonEmpty(marker.id) ?? "marker-\(frame)",
                "frame": frame,
                "timeline_frame": frame,
                "time": time,
                "timeline_sec": time,
                "fps": markerFPS,
                "frame_rate": markerFPS,
                "label": marker.label,
                "color": nonEmpty(marker.color) ?? TaptionProjectMarkerRecord.defaultColor
            ])
        }
        return rows
    }

    private func fallbackTimelineTracks(
        mediaPath: String,
        duration: TimeInterval,
        totalFrames: Int,
        fps: Double,
        width: Int,
        height: Int
    ) -> [[String: Any]] {
        guard !mediaPath.isEmpty else { return [] }
        return [[
            "id": "primary_video",
            "type": "video",
            "order": 0,
            "clips": [[
                "id": "clip_1",
                "order": 0,
                "type": "video",
                "source_path": mediaPath,
                "timeline_start": 0,
                "timeline_end": duration,
                "timeline_start_frame": 0,
                "timeline_end_frame": totalFrames,
                "source_duration": duration,
                "source_start": 0,
                "source_end": duration,
                "source_start_frame": 0,
                "source_end_frame": totalFrames,
                "fps": fps,
                "width": width,
                "height": height,
                "source_frame_count": totalFrames,
                "source_media_frame_count": totalFrames,
                "source_media_duration": duration
            ]]
        ]]
    }

    private func timelineTracks(for clips: [AISSProjectMappedClip]) -> [[String: Any]] {
        let groups = Dictionary(grouping: clips) { clip in
            "\(clip.timelineTrackOrder)|\(clip.timelineTrackType)|\(clip.timelineTrackID)"
        }
        return groups.values
            .compactMap { group -> [String: Any]? in
                guard let first = group.first else { return nil }
                let orderedClips = group.sorted { lhs, rhs in
                    if lhs.order == rhs.order {
                        return lhs.timelineStartFrame < rhs.timelineStartFrame
                    }
                    return lhs.order < rhs.order
                }
                return [
                    "id": first.timelineTrackID,
                    "type": first.timelineTrackType,
                    "order": first.timelineTrackOrder,
                    "clips": orderedClips.map(timelineClip)
                ]
            }
            .sorted { lhs, rhs in
                let lhsOrder = lhs["order"] as? Int ?? 0
                let rhsOrder = rhs["order"] as? Int ?? 0
                if lhsOrder == rhsOrder {
                    return (lhs["id"] as? String ?? "") < (rhs["id"] as? String ?? "")
                }
                return lhsOrder < rhsOrder
            }
    }

    private func timelineClip(_ clip: AISSProjectMappedClip) -> [String: Any] {
        let size = clip.sourceSize ?? .zero
        let width = max(0, Int(size.width.rounded()))
        let height = max(0, Int(size.height.rounded()))
        return [
            "id": clip.id,
            "order": clip.order,
            "type": clip.kind.rawValue,
            "source_path": sourcePath(for: clip),
            "display_name": clip.displayName,
            "timeline_start": clip.timelineStart,
            "timeline_end": clip.timelineEnd,
            "timeline_start_frame": clip.timelineStartFrame,
            "timeline_end_frame": clip.timelineEndFrame,
            "source_duration": clip.sourceDuration,
            "source_start": clip.sourceStart,
            "source_end": clip.sourceEnd,
            "source_start_frame": clip.sourceStartFrame,
            "source_end_frame": clip.sourceEndFrame,
            "source_frame_count": clip.sourceFrameCount,
            "source_media_frame_count": clip.sourceMediaFrameCount,
            "source_media_duration": clip.sourceMediaDuration,
            "fps": FrameClockSync.normalizeFPS(clip.fps),
            "width": width,
            "height": height,
            "source_instance_id": clip.sourceInstanceID
        ]
    }

    private func mediaDescriptor(for request: LocalAISSProjectSaveRequest) -> (
        path: String,
        source: String,
        photoLibraryIdentifier: String,
        displayName: String
    ) {
        if let identifier = request.selectedPhotoLibraryVideoIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !identifier.isEmpty {
            // DEX-184: encode the PHAsset id into the URL *path* (`ph:///…`,
            // empty authority) with `.alphanumerics`, never the authority/host,
            // so iOS host case-folding cannot corrupt the case-sensitive
            // uppercase UUID. Matches the per-clip encoder / decoder.
            let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? identifier
            let displayName = nonEmpty(request.selectedPhotoLibraryVideoDisplayName)
                ?? request.videoState.sourceName
            return ("ph:///\(encoded)", "photo_library", identifier, displayName)
        }
        if let selectedVideoURL = request.selectedVideoURL {
            return (
                selectedVideoURL.standardizedFileURL.path,
                "file",
                "",
                selectedVideoURL.lastPathComponent
            )
        }
        return ("", "", "", request.videoState.sourceName)
    }

    private func sourcePath(for clip: AISSProjectMappedClip) -> String {
        guard let sourceURL = clip.sourceURL else { return "" }
        if sourceURL.scheme?.lowercased() == "ph" {
            return sourceURL.absoluteString
        }
        return sourceURL.standardizedFileURL.path
    }

    private func mediaSource(for path: String) -> String {
        if path.lowercased().hasPrefix("ph://") {
            return "photo_library"
        }
        return path.isEmpty ? "" : "file"
    }

    private func orderedUnique(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for value in values {
            guard !seen.contains(value) else { continue }
            seen.insert(value)
            ordered.append(value)
        }
        return ordered
    }

    private func normalizedProjectName(_ name: String) -> String {
        nonEmpty(name) ?? "Untitled Project"
    }

    private func safeFilenameStem(_ value: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let sanitized = value
            .components(separatedBy: invalid)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return nonEmpty(sanitized) ?? "Untitled Project"
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private func uniqueName(_ base: String, usedNames: inout Set<String>) -> String {
        var candidate = base
        var suffix = 1
        while usedNames.contains(candidate) {
            candidate = "\(base)_\(suffix)"
            suffix += 1
        }
        usedNames.insert(candidate)
        return candidate
    }
}
