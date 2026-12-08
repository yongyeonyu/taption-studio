import Foundation

/// One line of the Settings storage breakdown (STRGBD1206).
nonisolated struct AppStorageBreakdownEntry: Equatable, Sendable, Identifiable {
    nonisolated enum Kind: String, Sendable, CaseIterable {
        case appBundle
        case model
        case modelSupport
        case coreMLCache
        case caches
        case temporaryFiles
        case documents
        case otherData
    }

    let id: String
    let kind: Kind
    /// Catalog name of an installed model; `nil` for every other kind.
    let modelName: String?
    let byteCount: Int64
}

nonisolated struct AppStorageBreakdown: Equatable, Sendable {
    static let empty = AppStorageBreakdown(entries: [])

    let entries: [AppStorageBreakdownEntry]

    var totalByteCount: Int64 {
        entries.reduce(0) { $0 + $1.byteCount }
    }
}

/// Where the app's bytes may be. Every URL is optional so a test can describe
/// a container made of temporary folders.
nonisolated struct AppStorageBreakdownRequest: Sendable {
    nonisolated struct ModelDirectory: Sendable {
        /// Directories that share an id are reported as one line (a model that
        /// still has files in its legacy location).
        let id: String
        let name: String
        let url: URL
    }

    var bundleURL: URL?
    var documentsURL: URL?
    var libraryURL: URL?
    var cachesURL: URL?
    var temporaryURL: URL?
    var coreMLCacheURL: URL?
    var modelDirectories: [ModelDirectory] = []
    /// Model stores. Bytes inside them that belong to no listed model
    /// (tokenizers, download staging, archived conflicts) are model support.
    var modelRootURLs: [URL] = []
}

/// Read-only scan that assigns every file of the app to exactly one line, so
/// the lines add up to what the system reports for the app. It never deletes
/// and owns no cache policy; the cache owners stay in
/// `TaptionTemporaryWorkspace.swift`.
nonisolated enum AppStorageBreakdownScanner {
    private nonisolated struct Rule {
        let path: String
        let entryID: String
        let kind: AppStorageBreakdownEntry.Kind
        let modelName: String?
    }

    static func scan(
        _ request: AppStorageBreakdownRequest,
        fileManager: FileManager = .default,
        isCancelled: () -> Bool = { Task.isCancelled }
    ) -> AppStorageBreakdown {
        var rules: [Rule] = []
        func add(
            _ url: URL?,
            _ kind: AppStorageBreakdownEntry.Kind,
            id: String? = nil,
            modelName: String? = nil
        ) {
            guard let url else { return }
            rules.append(Rule(
                path: normalizedPath(url),
                entryID: id ?? kind.rawValue,
                kind: kind,
                modelName: modelName
            ))
        }
        for model in request.modelDirectories {
            add(model.url, .model, id: "model.\(model.id)", modelName: model.name)
        }
        for root in request.modelRootURLs {
            add(root, .modelSupport)
        }
        add(request.coreMLCacheURL, .coreMLCache)
        add(request.cachesURL, .caches)
        add(request.temporaryURL, .temporaryFiles)
        add(request.documentsURL, .documents)
        add(request.bundleURL, .appBundle)
        add(request.libraryURL, .otherData)
        // The most specific location wins: a model folder inside Application
        // Support inside Library is a model, not "other data".
        rules.sort { $0.path.count > $1.path.count }

        let areaPaths = outermostPaths([
            request.bundleURL,
            request.documentsURL,
            request.libraryURL,
            request.cachesURL,
            request.temporaryURL
        ].compactMap { $0 }.map(normalizedPath))

        var byteCounts: [String: Int64] = [:]
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey
        ]
        for areaPath in areaPaths {
            let areaURL = URL(fileURLWithPath: areaPath, isDirectory: true)
            guard let enumerator = fileManager.enumerator(
                at: areaURL,
                includingPropertiesForKeys: keys,
                options: [],
                errorHandler: { _, _ in true }
            ) else { continue }
            // Files of one folder arrive together, so the folder's rule is
            // looked up once per folder instead of once per file.
            var cachedFolderPath: String?
            var cachedRule: Rule?
            for case let fileURL as URL in enumerator {
                if isCancelled() { return .empty }
                guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true else { continue }
                let size = Int64(
                    values.totalFileAllocatedSize
                        ?? values.fileAllocatedSize
                        ?? values.fileSize
                        ?? 0
                )
                let folderURL = fileURL.deletingLastPathComponent()
                if folderURL.path != cachedFolderPath {
                    cachedFolderPath = folderURL.path
                    let folderPath = normalizedPath(folderURL)
                    cachedRule = rules.first { contains($0.path, folderPath) }
                }
                guard let rule = cachedRule else { continue }
                byteCounts[rule.entryID, default: 0] += size
            }
        }

        var entries: [AppStorageBreakdownEntry] = []
        var seen = Set<String>()
        // Report in request order (models first, then the fixed lines), not in
        // the specificity order used for matching.
        let reportOrder: [AppStorageBreakdownEntry.Kind] = [
            .appBundle, .model, .modelSupport, .coreMLCache, .caches,
            .temporaryFiles, .documents, .otherData
        ]
        let modelOrder = request.modelDirectories.map { "model.\($0.id)" }
        let orderedRules = rules.sorted { lhs, rhs in
            let l = reportOrder.firstIndex(of: lhs.kind) ?? 0
            let r = reportOrder.firstIndex(of: rhs.kind) ?? 0
            if l != r { return l < r }
            let lm = modelOrder.firstIndex(of: lhs.entryID) ?? 0
            let rm = modelOrder.firstIndex(of: rhs.entryID) ?? 0
            return lm < rm
        }
        for rule in orderedRules where seen.insert(rule.entryID).inserted {
            let byteCount = byteCounts[rule.entryID] ?? 0
            // A model that is not installed has no line; the fixed lines stay
            // so the list keeps its shape.
            if byteCount == 0, rule.kind == .model || rule.kind == .modelSupport {
                continue
            }
            entries.append(AppStorageBreakdownEntry(
                id: rule.entryID,
                kind: rule.kind,
                modelName: rule.modelName,
                byteCount: byteCount
            ))
        }
        return AppStorageBreakdown(entries: entries)
    }

    private static func normalizedPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static func contains(_ parentPath: String, _ path: String) -> Bool {
        path == parentPath || path.hasPrefix(parentPath.hasSuffix("/") ? parentPath : parentPath + "/")
    }

    /// Drops a folder that lies inside another listed folder, so no file is
    /// walked twice.
    private static func outermostPaths(_ paths: [String]) -> [String] {
        let unique = Array(Set(paths)).sorted()
        return unique.filter { candidate in
            !unique.contains { $0 != candidate && contains($0, candidate) }
        }
    }
}
