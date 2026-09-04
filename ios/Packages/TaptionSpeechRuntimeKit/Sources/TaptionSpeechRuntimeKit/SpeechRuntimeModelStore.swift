import CryptoKit
import Foundation

public enum SpeechRuntimeModelInstallState: String, Codable, Equatable, Sendable {
    case missing
    case downloading
    case installed
    case deleting
    case failed
}
public struct SpeechRuntimeModelRecord: Equatable, Sendable {
    public let modelID: SpeechRuntimeModelID
    public let state: SpeechRuntimeModelInstallState
    public let localURL: URL?
    public let checksum: String?
    public let checksumSource: String?
    public let updatedAt: Date

    public init(
        modelID: SpeechRuntimeModelID,
        state: SpeechRuntimeModelInstallState,
        localURL: URL?,
        checksum: String?,
        checksumSource: String?,
        updatedAt: Date
    ) {
        self.modelID = modelID
        self.state = state
        self.localURL = localURL
        self.checksum = checksum
        self.checksumSource = checksumSource
        self.updatedAt = updatedAt
    }
}

public struct SpeechRuntimeModelDownloadPlan: Equatable, Sendable {
    public let modelID: SpeechRuntimeModelID
    public let runtimeVariant: String
    public let modelRepository: String
    public let requiresChecksumVerification: Bool
    public let storesInAppContainer: Bool
    public let downloadsExecutableCode: Bool
}

public enum SpeechRuntimeModelChecksum {
    public static let algorithm = SpeechRuntimeModelCatalog.checksumAlgorithm

    public static func digest(
        for url: URL,
        excludingRelativePaths: Set<String> = []
    ) throws -> String {
        var hasher = SHA256()
        for fileURL in try regularFileURLs(under: url) {
            let relativePath = try relativePath(for: fileURL, under: url)
            guard !excludingRelativePaths.contains(relativePath) else { continue }
            hasher.update(data: Data(relativePath.utf8))
            hasher.update(data: Data([0]))
            try update(&hasher, withContentsOf: fileURL)
            hasher.update(data: Data([0]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func byteCount(
        for url: URL,
        excludingRelativePaths: Set<String> = []
    ) throws -> Int {
        try regularFileURLs(under: url).reduce(0) { count, fileURL in
            let relativePath = try relativePath(for: fileURL, under: url)
            guard !excludingRelativePaths.contains(relativePath) else { return count }
            let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            return count + ((attributes[.size] as? NSNumber)?.intValue ?? 0)
        }
    }

    public static func relativePath(for fileURL: URL, under directoryURL: URL) throws -> String {
        let directoryPath = normalizedDarwinContainerPath(
            directoryURL.standardizedFileURL.resolvingSymlinksInPath().path
        )
        let filePath = normalizedDarwinContainerPath(
            fileURL.standardizedFileURL.resolvingSymlinksInPath().path
        )
        let prefix = directoryPath.hasSuffix("/") ? directoryPath : directoryPath + "/"
        guard filePath.hasPrefix(prefix) else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        return String(filePath.dropFirst(prefix.count))
    }

    private static func regularFileURLs(under url: URL) throws -> [URL] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return try enumerator.compactMap { item in
            guard let fileURL = item as? URL else { return nil }
            return try fileURL.resourceValues(forKeys: keys).isRegularFile == true ? fileURL : nil
        }
        .sorted { $0.path < $1.path }
    }

    private static func normalizedDarwinContainerPath(_ path: String) -> String {
        if path == "/private/var" || path.hasPrefix("/private/var/")
            || path == "/private/tmp" || path.hasPrefix("/private/tmp/") {
            return String(path.dropFirst("/private".count))
        }
        return path
    }

    private static func update(_ hasher: inout SHA256, withContentsOf fileURL: URL) throws {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        while true {
            let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
            guard !chunk.isEmpty else { return }
            hasher.update(data: chunk)
        }
    }
}

public actor SpeechRuntimeModelStore {
    public static let artifactDigestSource = "artifact_digest"
    public static let cachedInstallInfoSource = "cached_install_info"

    private var records: [SpeechRuntimeModelID: SpeechRuntimeModelRecord] = [:]
    private let clock: @Sendable () -> Date

    public init(clock: @escaping @Sendable () -> Date = Date.init) {
        self.clock = clock
    }

    public func record(for modelID: SpeechRuntimeModelID) -> SpeechRuntimeModelRecord {
        records[modelID] ?? SpeechRuntimeModelRecord(
            modelID: modelID,
            state: .missing,
            localURL: nil,
            checksum: nil,
            checksumSource: nil,
            updatedAt: clock()
        )
    }

    public func downloadPlan(for modelID: SpeechRuntimeModelID) -> SpeechRuntimeModelDownloadPlan {
        let descriptor = SpeechRuntimeModelCatalog.descriptor(for: modelID)
        return SpeechRuntimeModelDownloadPlan(
            modelID: modelID,
            runtimeVariant: descriptor?.runtimeVariant ?? "",
            modelRepository: descriptor?.modelRepository ?? "",
            requiresChecksumVerification: descriptor?.requiresChecksum ?? true,
            storesInAppContainer: true,
            downloadsExecutableCode: false
        )
    }

    public func markDownloading(_ modelID: SpeechRuntimeModelID) {
        records[modelID] = record(
            modelID: modelID,
            state: .downloading,
            localURL: nil,
            checksum: nil,
            checksumSource: nil
        )
    }

    public func markInstalled(
        _ modelID: SpeechRuntimeModelID,
        localURL: URL,
        checksum: String,
        checksumSource: String = SpeechRuntimeModelStore.artifactDigestSource
    ) {
        records[modelID] = record(
            modelID: modelID,
            state: .installed,
            localURL: localURL,
            checksum: checksum,
            checksumSource: checksumSource
        )
    }

    public func delete(_ modelID: SpeechRuntimeModelID) {
        records[modelID] = record(
            modelID: modelID,
            state: .missing,
            localURL: nil,
            checksum: nil,
            checksumSource: nil
        )
    }

    private func record(
        modelID: SpeechRuntimeModelID,
        state: SpeechRuntimeModelInstallState,
        localURL: URL?,
        checksum: String?,
        checksumSource: String?
    ) -> SpeechRuntimeModelRecord {
        SpeechRuntimeModelRecord(
            modelID: modelID,
            state: state,
            localURL: localURL,
            checksum: checksum,
            checksumSource: checksumSource,
            updatedAt: clock()
        )
    }
}
