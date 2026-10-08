import Foundation

/// App-owned sandbox history and bookmark-bound collection recovery.
nonisolated enum BatchCaptionQueueDocumentLocations {
    /// Rebase only roots captured by this app, never another app's Documents
    /// merely because its container path has the same shape.
    static func currentAppDocumentsURL(
        for url: URL,
        documents: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
        knownPreviousDocuments: [URL] = []
    ) -> URL {
        var parts = url.standardizedFileURL.pathComponents
        if parts.count > 1, parts[1] == "private" { parts.remove(at: 1) }
        let prefix = ["/", "var", "mobile", "Containers", "Data", "Application"]
        guard url.isFileURL, parts.count >= 8,
              Array(parts.prefix(6)) == prefix,
              UUID(uuidString: parts[6]) != nil, parts[7] == "Documents" else { return url }
        let previous = URL(fileURLWithPath: NSString.path(withComponents: Array(parts.prefix(8))))
        guard ([documents] + knownPreviousDocuments).contains(where: {
            canonicalFilePath($0) == canonicalFilePath(previous)
        }) else { return url }
        return parts.dropFirst(8).reduce(documents) { $0.appendingPathComponent($1) }
    }

    /// Foundation only resolves the /private/var alias for an existing path.
    /// A missing leaf must still compare equal to its readable parent scope.
    static func canonicalFilePath(_ url: URL) -> String {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        if path == "/private/var" { return "/var" }
        if path.hasPrefix("/private/var/") { return String(path.dropFirst("/private".count)) }
        return path
    }

    static func recordedAppDocumentsURL(
        for url: URL, rootURL: URL, fileManager: FileManager = .default
    ) -> URL {
        let root = rootURL
        let record = root.appendingPathComponent("app-document-roots.json")
        let known = (try? JSONDecoder().decode([URL].self, from: Data(contentsOf: record))) ?? []
        return Self.currentAppDocumentsURL(for: url,
            documents: fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0],
            knownPreviousDocuments: known)
    }

    /// Resolve a missing browser path before its caller checks export locks.
    /// Only this queue's validated checkpoint and bookmark can redirect it.
    static func collectionDeletionManifest(
        for manifest: URL, expectedID: UUID, rootURL: URL, fileManager: FileManager = .default
    ) -> URL {
        let root = rootURL
        let manifest = recordedAppDocumentsURL(for: manifest, rootURL: root, fileManager: fileManager)
        guard manifest.isFileURL, manifest.lastPathComponent == "collection.json",
              !fileManager.fileExists(atPath: manifest.path),
              let data = try? Data(contentsOf: root.appendingPathComponent(expectedID.uuidString).appendingPathComponent("queue.json")),
              let saved = try? JSONDecoder().decode(BatchCaptionQueueJob.self, from: data),
              BatchCaptionQueueSnapshotPolicy.isValid(saved, expectedID: expectedID),
              let reference = saved.collectionFolder else { return manifest }
        let recordedFolder = recordedAppDocumentsURL(for: reference.url, rootURL: root, fileManager: fileManager)
        let recordedPath = Self.canonicalFilePath(recordedFolder)
        let resolvedFolder: URL
        if reference.bookmark != nil, let resolved = try? reference.resolve(), resolved.isFileURL {
            resolvedFolder = recordedAppDocumentsURL(for: resolved, rootURL: root, fileManager: fileManager)
        } else {
            // Without a child bookmark, a surviving recorded folder is not
            // proof that its contents moved into another granted parent.
            guard !fileManager.fileExists(atPath: recordedFolder.path) else { return manifest }
            // Older checkpoints may lack a child-folder bookmark. A granted
            // parent's bookmark can still recover its exact recorded suffix.
            var candidates: [String: URL] = [:]
            for grant in saved.folderAccesses where grant.bookmark != nil {
                let recordedRoot = recordedAppDocumentsURL(for: grant.url, rootURL: root, fileManager: fileManager)
                let recordedRootPath = Self.canonicalFilePath(recordedRoot)
                guard recordedPath.hasPrefix(recordedRootPath + "/"),
                      let resolvedRoot = try? grant.resolve(), resolvedRoot.isFileURL else { continue }
                let accessed = resolvedRoot.startAccessingSecurityScopedResource()
                defer { if accessed { resolvedRoot.stopAccessingSecurityScopedResource() } }
                let suffix = String(recordedPath.dropFirst(recordedRootPath.count + 1))
                guard let candidate = try? BatchCaptionCollectionStore.contained(suffix, in: resolvedRoot) else { continue }
                candidates[Self.canonicalFilePath(candidate)] = candidate
            }
            guard candidates.count == 1, let candidate = candidates.values.first else { return manifest }
            resolvedFolder = candidate
        }
        let requestedPath = Self.canonicalFilePath(manifest.deletingLastPathComponent())
        guard requestedPath == recordedPath
                || requestedPath == Self.canonicalFilePath(resolvedFolder) else { return manifest }
        return resolvedFolder.appendingPathComponent("collection.json")
    }

}
