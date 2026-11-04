import Foundation
import TaptionFileSupportKit

/// One accepted import, as stored. Statuses are not stored: they are recomputed
/// against the live document every time the popup opens.
nonisolated struct ReviewCommentImport: Equatable, Sendable, Codable, Identifiable {
    let id: UUID
    let importedAt: Date
    let packageID: UUID?
    let reviewer: String
    let rejectedCount: Int
    let comments: [ReviewComment]

    enum CodingKeys: String, CodingKey {
        case id
        case importedAt = "imported_at"
        case packageID = "package_id"
        case reviewer
        case rejectedCount = "rejected_count"
        case comments
    }
}

/// The per-project document on disk.
nonisolated struct ReviewCommentLibrary: Equatable, Sendable, Codable {
    static let format = "finalier.review-comments"
    static let currentSchemaVersion = 1
    static let maximumBytes = 4_194_304
    static let maximumImports = 50

    let format: String
    let schemaVersion: Int
    let generation: Int
    let projectID: UUID
    let imports: [ReviewCommentImport]

    enum CodingKeys: String, CodingKey {
        case format
        case schemaVersion = "schema_version"
        case generation
        case projectID = "project_id"
        case imports
    }

    static func empty(projectID: UUID) -> ReviewCommentLibrary {
        ReviewCommentLibrary(format: format, schemaVersion: currentSchemaVersion, generation: 0, projectID: projectID, imports: [])
    }

    var allComments: [ReviewComment] { imports.flatMap(\.comments) }
}

nonisolated enum ReviewCommentStoreError: Error, Equatable {
    /// Written by a newer FINALiER; left untouched.
    case newerLibraryOnDisk(schemaVersion: Int)
}

/// Keeps imported reviewer comments in app storage keyed by project identity
/// (`REVPKG1104`): `Application Support/FINALiER/ReviewComments/<projectID>.json`.
/// Project packages never carry them. Same guarantees as
/// `SubtitleStylePresetStore`: atomic write, newer schema blocks saving, an
/// unreadable file is moved aside before the first write replaces it.
struct ReviewCommentStore: Sendable {
    nonisolated enum LoadState: Equatable, Sendable {
        case missing
        case readable(ReviewCommentLibrary)
        case newerSchemaVersion(Int)
        case unreadable
    }

    let baseDirectoryURL: URL

    init(baseDirectoryURL: URL? = nil) {
        self.baseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
    }

    static let shared = ReviewCommentStore()

    func fileURL(projectID: UUID) -> URL {
        baseDirectoryURL.appendingPathComponent("\(projectID.uuidString.lowercased()).json")
    }

    func loadState(projectID: UUID) -> LoadState {
        let url = SubtitleStylePresetStore.resolvedURL(fileURL(projectID: projectID))
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        do {
            let data = try TaptionBoundedFileReader.read(at: url, maximumBytes: ReviewCommentLibrary.maximumBytes)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let library = try decoder.decode(ReviewCommentLibrary.self, from: data)
            guard library.format == ReviewCommentLibrary.format else { return .unreadable }
            guard library.schemaVersion <= ReviewCommentLibrary.currentSchemaVersion else {
                return .newerSchemaVersion(library.schemaVersion)
            }
            guard library.projectID == projectID else { return .unreadable }
            return .readable(library)
        } catch {
            return .unreadable
        }
    }

    func load(projectID: UUID) -> ReviewCommentLibrary {
        if case .readable(let library) = loadState(projectID: projectID) { return library }
        return .empty(projectID: projectID)
    }

    /// Appends one import as the next generation. Oldest imports fall off past
    /// `maximumImports`.
    @discardableResult
    func append(_ anImport: ReviewCommentImport, projectID: UUID) throws -> ReviewCommentLibrary {
        let current = try writableLibrary(projectID: projectID)
        var imports = current.imports + [anImport]
        if imports.count > ReviewCommentLibrary.maximumImports {
            imports.removeFirst(imports.count - ReviewCommentLibrary.maximumImports)
        }
        return try write(imports: imports, previous: current)
    }

    @discardableResult
    func removeAll(projectID: UUID) throws -> ReviewCommentLibrary {
        let current = try writableLibrary(projectID: projectID)
        return try write(imports: [], previous: current)
    }

    private func writableLibrary(projectID: UUID) throws -> ReviewCommentLibrary {
        switch loadState(projectID: projectID) {
        case .missing: return .empty(projectID: projectID)
        case .readable(let library): return library
        case .newerSchemaVersion(let version): throw ReviewCommentStoreError.newerLibraryOnDisk(schemaVersion: version)
        case .unreadable:
            try preserveUnreadableFile(projectID: projectID)
            return .empty(projectID: projectID)
        }
    }

    private func write(imports: [ReviewCommentImport], previous: ReviewCommentLibrary) throws -> ReviewCommentLibrary {
        let next = ReviewCommentLibrary(
            format: ReviewCommentLibrary.format,
            schemaVersion: ReviewCommentLibrary.currentSchemaVersion,
            generation: previous.generation + 1,
            projectID: previous.projectID,
            imports: imports
        )
        let directory = try Self.ensureDirectory(at: baseDirectoryURL)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(next)
        try data.write(
            to: directory.appendingPathComponent(fileURL(projectID: previous.projectID).lastPathComponent),
            options: .atomic
        )
        return next
    }

    private func preserveUnreadableFile(projectID: UUID) throws {
        let existing = SubtitleStylePresetStore.resolvedURL(fileURL(projectID: projectID))
        let stamp = Int(Date().timeIntervalSince1970)
        let stem = existing.deletingPathExtension().lastPathComponent
        var sidecar = existing.deletingLastPathComponent().appendingPathComponent("\(stem).unreadable-\(stamp).json")
        var attempt = 1
        while FileManager.default.fileExists(atPath: sidecar.path) {
            sidecar = existing.deletingLastPathComponent().appendingPathComponent("\(stem).unreadable-\(stamp)-\(attempt).json")
            attempt += 1
        }
        try FileManager.default.moveItem(at: existing, to: sidecar)
    }

    private static func ensureDirectory(at url: URL) throws -> URL {
        let resolved = SubtitleStylePresetStore.resolvedURL(url)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDirectory), isDirectory.boolValue {
            return resolved
        }
        try FileManager.default.createDirectory(at: resolved, withIntermediateDirectories: true)
        return resolved
    }

    /// Same `FINALiER` root as the style stores; `resolvedURL` reuses whichever
    /// spelling already exists on the simulator.
    private static func defaultBaseDirectoryURL() -> URL {
        let applicationSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return applicationSupport
            .appendingPathComponent("FINALiER", isDirectory: true)
            .appendingPathComponent("ReviewComments", isDirectory: true)
    }
}
