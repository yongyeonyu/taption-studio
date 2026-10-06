import CryptoKit
import Foundation
import TaptionProjectFormatKit

/// Files-owned collection publication. The queue actor serializes every caller.
/// Native children retain their existing FCPXML save journal and asset contracts.
nonisolated enum BatchCaptionCollectionStore {
    struct Document: Codable {
        var manifest: TaptionCollectionManifest
        var queue: BatchCaptionQueueJob
    }

    struct OriginalBinding: Sendable {
        let proxyURL: URL
        let original: BatchCaptionQueueAccessReference
    }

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

    /// fileExists alone also returns false for denied or unavailable providers.
    /// Read an authorized ancestor and each existing component before treating
    /// a missing name as proof; never walk above that authorization boundary.
    static func provesMissingDocument(
        at document: URL, within root: URL, fileManager: FileManager = .default
    ) throws -> Bool {
        let root = URL(fileURLWithPath: canonicalFilePath(root), isDirectory: true)
        let document = URL(fileURLWithPath: canonicalFilePath(document))
        guard document.path.hasPrefix(root.path + "/") else { return false }
        let components = document.pathComponents.dropFirst(root.pathComponents.count)
        var directory = root
        for (index, component) in components.enumerated() {
            let children = try fileManager.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard let child = children.first(where: { $0.lastPathComponent == component }) else { return true }
            let values = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true else { throw BatchCaptionQueueError.invalidSnapshot }
            if index == components.count - 1 { return false }
            guard values.isDirectory == true else { throw BatchCaptionQueueError.invalidSnapshot }
            directory = child
        }
        return false
    }

    static func deletionDocument(at manifestURL: URL, expectedID: UUID) throws -> Document {
        guard manifestURL.lastPathComponent == "collection.json" else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: manifestURL))
        _ = try document.manifest.validated()
        guard document.manifest.id == expectedID, document.queue.id == expectedID,
              document.queue.schema == BatchCaptionQueueJob.schemaVersion,
              document.manifest.children.map(\.id) == document.queue.allItems.map(\.id),
              Set(document.queue.allItems.map(\.id)).count == document.queue.allItems.count else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        return document
    }

    /// Only native documents, generated assets and edit receipts are owned by
    /// project deletion. Retained SRT/MOVs and all source references survive.
    static func deleteNativeProjects(in directory: URL, preserving sources: [URL]) throws {
        let fm = FileManager.default
        for url in try nativeProjectDeletionURLs(in: directory, preserving: sources, fileManager: fm) {
            try fm.removeItem(at: url)
        }
    }

    /// A group preflights every tree before recording intent or changing bytes.
    static func nativeProjectDeletionURLs(
        in directory: URL, preserving sources: [URL], fileManager fm: FileManager = .default
    ) throws -> [URL] {
        // fileExists also returns false when a parent denies traversal. Only
        // an explicit missing-file error permits an empty deletion plan.
        do {
            _ = try fm.attributesOfItem(atPath: directory.path)
        } catch {
            let failure = error as NSError
            guard failure.domain == NSCocoaErrorDomain,
                  [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code) else { throw error }
            return []
        }
        let root = directory.resolvingSymlinksInPath().standardizedFileURL
        let protectedPaths = sources.map(canonicalFilePath)
        var enumerationError: Error?
        guard let enumerator = fm.enumerator(at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [],
            errorHandler: { _, error in enumerationError = error; return false }) else {
            throw enumerationError ?? BatchCaptionQueueError.invalidSnapshot
        }
        var documents: [URL] = []
        var assets: [URL] = []
        var receipts: [URL] = []
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            // Never follow an external link, even if a child was moved manually.
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            if url.lastPathComponent == "project.assets", values.isDirectory == true {
                enumerator.skipDescendants()
                let assetPath = canonicalFilePath(url)
                guard !protectedPaths.contains(where: { $0 == assetPath || $0.hasPrefix(assetPath + "/") }) else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
                assets.append(url)
            } else if url.lastPathComponent == "project.fcpxml", values.isDirectory != true {
                documents.append(url)
            } else if url.lastPathComponent == "user-edit.json", values.isDirectory != true {
                receipts.append(url)
            }
        }
        // Resolve the entire bounded native tree before changing any bytes.
        if let enumerationError { throw enumerationError }
        return documents + assets + receipts
    }

    static func sourceURLs(
        in job: BatchCaptionQueueJob,
        documents: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
        knownPreviousDocuments: [URL] = []
    ) -> [URL] {
        job.allItems.flatMap { item -> [URL] in
            var references: [BatchCaptionQueueAccessReference] = []
            if case .file(let reference) = item.source { references.append(reference) }
            if let original = item.originalSource { references.append(original) }
            return references.flatMap { reference in
                [reference.url, (try? reference.resolve()) ?? reference.url]
                    .flatMap { [$0, currentAppDocumentsURL(for: $0, documents: documents,
                        knownPreviousDocuments: knownPreviousDocuments)] }
            }
        }
    }

    static func originalBinding(for project: URL) throws -> OriginalBinding? {
        var folder = project.deletingLastPathComponent()
        for _ in 0..<6 {
            let manifest = folder.appendingPathComponent("collection.json")
            if FileManager.default.fileExists(atPath: manifest.path) {
                let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: manifest))
                _ = try document.manifest.validated()
                guard document.queue.id == document.manifest.id else { throw BatchCaptionQueueError.invalidSnapshot }
                let relative = try BatchCaptionQueueStore.relativeProjectPath(file: project, directory: folder)
                guard let item = document.queue.allItems.first(where: {
                    relative.hasPrefix("children/\($0.id.uuidString)/") && relative.hasSuffix("/project.fcpxml")
                }), case .file(let proxy) = item.source,
                      ["lrf", "lrv"].contains(proxy.url.pathExtension.lowercased()) else { return nil }
                guard let original = item.originalSource else {
                    throw SmartCutVideoExportError.incompatibleSources("collection_proxy_original_not_linked")
                }
                return OriginalBinding(proxyURL: (try? proxy.resolve()) ?? proxy.url, original: original)
            }
            let parent = folder.deletingLastPathComponent()
            if parent.path == folder.path { break }
            folder = parent
        }
        return nil
    }

    static func publish(_ job: BatchCaptionQueueJob, queueRoot: URL) throws {
        guard let reference = job.collectionFolder else { return }
        let folder = try reference.resolve()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifestURL = folder.appendingPathComponent("collection.json")
        if fm.fileExists(atPath: manifestURL.path) {
            let existing = try JSONDecoder().decode(Document.self, from: Data(contentsOf: manifestURL))
            guard existing.manifest.id == job.id else { throw BatchCaptionQueueError.outputCollision }
        }
        var children: [TaptionCollectionChild] = []
        for item in job.allItems {
            let relative = try publishedCheckpointDirectory(item, in: folder)
            let source = internalDirectory(job: job, item: item, queueRoot: queueRoot)
            let checkpoint = try contained(relative, in: folder)
            if item.hasProjectSnapshot {
                if !checkpointIsComplete(item, in: checkpoint) {
                    guard BatchCaptionQueueProjectProofs.validates(item.projectProofs, in: source) else {
                        throw BatchCaptionQueueError.invalidSnapshot
                    }
                    try copyCheckpoint(from: source, to: checkpoint, item: item)
                }
            }
            let editingRelative = editingProjectPath(item)
            let editing = try contained(editingRelative, in: folder)
            let previousEditing = internalEditingDirectory(jobID: job.id, item: item, queueRoot: queueRoot)
                .appendingPathComponent("project.fcpxml")
            if item.hasIndividualProject, !fm.fileExists(atPath: editing.path), fm.fileExists(atPath: previousEditing.path) {
                let editedProofs = try BatchCaptionQueueProjectProofs.capture(at: previousEditing, fileManager: fm)
                try copyNativeProject(from: previousEditing, to: editing.deletingLastPathComponent(), proofs: editedProofs)
            }
            let projectPath = item.hasIndividualProject && fm.fileExists(atPath: editing.path) ? editingRelative
                : (item.hasProjectSnapshot ? relative + "/project.fcpxml" : nil)
            children.append(TaptionCollectionChild(id: item.id, title: item.displayName,
                projectRelativePath: projectPath, editGeneration: item.editGeneration ?? 0,
                analysisGeneration: item.analysisGeneration ?? 0, settingsFingerprint: item.settingsFingerprint))
        }
        let manifest = TaptionCollectionManifest(id: job.id, title: folder.lastPathComponent,
            activeChildID: job.collectionActiveItemID, children: children)
        _ = try manifest.validated()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        // Children are durable before the one parent publication point.
        try encoder.encode(Document(manifest: manifest, queue: job)).write(to: manifestURL, options: .atomic)
    }

    static func restore(from manifestURL: URL, queueRoot: URL) throws -> BatchCaptionQueueJob {
        let folder = manifestURL.deletingLastPathComponent()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: manifestURL))
        _ = try document.manifest.validated()
        var job = document.queue
        guard job.schema == BatchCaptionQueueJob.schemaVersion, job.id == document.manifest.id,
              document.manifest.children.map(\.id) == job.allItems.map(\.id),
              Set(job.allItems.map(\.id)).count == job.allItems.count,
              (job.archivedItems ?? []).allSatisfy({ $0.phase.isSuccessful }) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        // Validate all selected paths before importing any checkpoint.
        for child in document.manifest.children {
            if let path = child.projectRelativePath {
                let project = try contained(path, in: folder)
                guard FileManager.default.fileExists(atPath: project.path) else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
            }
        }
        // Reject uncontained reanalysis inputs before importing any child.
        for index in job.items.indices { try restoreInput(in: &job.items[index], folder: folder) }
        if job.archivedItems != nil {
            for index in job.archivedItems!.indices { try restoreInput(in: &job.archivedItems![index], folder: folder) }
        }
        for item in job.allItems where item.hasProjectSnapshot {
            let source = try restoredCheckpointDirectory(item, in: folder)
            try copyCheckpoint(from: source,
                to: internalDirectory(job: job, item: item, queueRoot: queueRoot), item: item)
        }
        job.collectionFolder = .init(url: folder)
        for index in job.items.indices {
            var item = job.items[index]
            try recoverUserEdit(in: &item, job: job, folder: folder)
            job.items[index] = item
        }
        if job.archivedItems != nil {
            for index in job.archivedItems!.indices {
                var item = job.archivedItems![index]
                try recoverUserEdit(in: &item, job: job, folder: folder)
                job.archivedItems![index] = item
            }
        }
        job.collectionActiveItemID = document.manifest.activeChildID
        if job.phase == .running { job.phase = .paused }
        job.resumeOnForeground = false
        for index in job.items.indices where job.items[index].phase.isInFlight {
            job.items[index].phase = .paused
        }
        return job
    }

    static func editableProject(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem,
                                checkpoint: URL) throws -> URL? {
        guard let reference = job.collectionFolder else { return nil }
        let folder = try reference.resolve()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let target = try contained(editingProjectPath(item), in: folder)
        if FileManager.default.fileExists(atPath: target.path) {
            // An old record has no explicit edit flag. Preserve its existing
            // working document without registering it as a new individual.
            return item.hasIndividualProject || item.hasUserEdits == nil ? target : nil
        }
        guard item.hasIndividualProject else { return nil }
        try copyNativeProject(from: checkpoint, to: target.deletingLastPathComponent(), proofs: item.projectProofs)
        return target
    }

    /// No directory or native project is created merely to open a queue card.
    static func individualProjectURL(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) throws -> URL? {
        guard let reference = job.collectionFolder else { return nil }
        return try contained(editingProjectPath(item), in: reference.resolve())
    }

    private struct UserEditReceipt: Codable {
        let jobID: UUID
        let itemID: UUID
        let analysisGeneration: Int
        let savedAt: Date
        let projectProof: BatchCaptionQueueFileProof
    }

    /// A completed native write is recoverable even if the process stops before
    /// publishing the parent's edited flag. The immutable analysis stays intact.
    static func recordUserEdit(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem, project: URL) throws -> Date {
        guard let reference = job.collectionFolder else { throw BatchCaptionQueueError.invalidSnapshot }
        let folder = try reference.resolve()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let target = try contained(editingProjectPath(item), in: folder)
        guard target.standardizedFileURL == project.resolvingSymlinksInPath().standardizedFileURL else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let receipt = UserEditReceipt(jobID: job.id, itemID: item.id,
            analysisGeneration: item.analysisGeneration ?? 0, savedAt: Date(),
            projectProof: try BatchCaptionQueueStore.proof(at: target))
        let marker = try contained(editingProjectPath(item).replacingOccurrences(of: "/project.fcpxml", with: "/user-edit.json"), in: folder)
        try JSONEncoder().encode(receipt).write(to: marker, options: .atomic)
        return receipt.savedAt
    }

    private static func recoverUserEdit(in item: inout BatchCaptionQueueItem, job: BatchCaptionQueueJob, folder: URL) throws {
        let project = try contained(editingProjectPath(item), in: folder)
        let marker = try contained(editingProjectPath(item).replacingOccurrences(of: "/project.fcpxml", with: "/user-edit.json"), in: folder)
        guard FileManager.default.fileExists(atPath: marker.path) else { return }
        guard let size = try marker.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 16_384 else { return }
        let data = try Data(contentsOf: marker)
        guard data.count < 16_384,
              let receipt = try? JSONDecoder().decode(UserEditReceipt.self, from: data),
              receipt.jobID == job.id, receipt.itemID == item.id,
              receipt.analysisGeneration == (item.analysisGeneration ?? 0),
              (try? BatchCaptionQueueStore.proof(at: project)) == receipt.projectProof else { return }
        item.hasUserEdits = true
        item.lastUserEditAt = receipt.savedAt
        item.editGeneration = max(1, item.editGeneration ?? 0)
    }

    static func contained(_ relative: String, in folder: URL) throws -> URL {
        let root = folder.resolvingSymlinksInPath().standardizedFileURL
        let components = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard !relative.isEmpty, !relative.contains("\\"), !relative.contains(":"), !relative.contains("%"),
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        // Resolving one nonexistent leaf does not reliably resolve its existing
        // symlink ancestors. Resolve each prefix before appending the next part.
        var result = root
        for component in components {
            result = result.appendingPathComponent(String(component)).resolvingSymlinksInPath().standardizedFileURL
            guard result.path.hasPrefix(root.path + "/") else { throw BatchCaptionQueueError.invalidSnapshot }
        }
        return result
    }

    private static func checkpointDirectory(_ item: BatchCaptionQueueItem) -> String {
        // Canonical FCPXML can stay byte-identical while saved frame/cache
        // sidecars advance. Every durable file participates in this immutable
        // checkpoint identity; otherwise the next stage collides with the old
        // copy and prevents publishing both the collection and queue state.
        var digest = SHA256()
        digest.update(data: Data("taption.collection.checkpoint.v2\0".utf8))
        var hasProof = false
        for path in (item.projectProofs ?? [:]).keys.sorted() {
            guard let proof = item.projectProofs?[path] else { continue }
            digest.update(data: Data("\(path)\0\(proof.byteCount)\0\(proof.sha256)\0".utf8))
            hasProof = true
        }
        for (path, proof) in [("captions.srt", item.srtProof), ("captions.mov", item.movieProof)] {
            guard let proof else { continue }
            digest.update(data: Data("\(path)\0\(proof.byteCount)\0\(proof.sha256)\0".utf8))
            hasProof = true
        }
        let identity = hasProof ? digest.finalize().map { String(format: "%02x", $0) }.joined() : "pending"
        return "children/\(item.id.uuidString)/revisions/\(item.artifactRevisionID?.uuidString ?? "legacy")/\(identity)"
    }

    private static func legacyCheckpointDirectory(_ item: BatchCaptionQueueItem) -> String {
        let identity = [item.projectProofs?["project.fcpxml"]?.sha256,
                        item.srtProof?.sha256, item.movieProof?.sha256].compactMap { $0 }.joined(separator: "-")
        return "children/\(item.id.uuidString)/revisions/\(item.artifactRevisionID?.uuidString ?? "legacy")/\(identity.isEmpty ? "pending" : identity)"
    }

    private static func publishedCheckpointDirectory(_ item: BatchCaptionQueueItem, in folder: URL) throws -> String {
        let current = checkpointDirectory(item)
        if FileManager.default.fileExists(atPath: try contained(current, in: folder).path) { return current }
        let legacy = legacyCheckpointDirectory(item)
        // An unchanged, fully verified legacy bundle already owns its bytes.
        // Reuse it instead of duplicating large retained MOVs on upgrade. A new
        // sidecar generation fails this proof check and takes the new identity.
        return checkpointIsComplete(item, in: try contained(legacy, in: folder)) ? legacy : current
    }

    private static func restoredCheckpointDirectory(_ item: BatchCaptionQueueItem, in folder: URL) throws -> URL {
        let current = try contained(checkpointDirectory(item), in: folder)
        if checkpointIsComplete(item, in: current) { return current }
        // Existing collections keep their original paths. Accept them only
        // when the complete native and output proof sets still match.
        let legacy = try contained(legacyCheckpointDirectory(item), in: folder)
        guard checkpointIsComplete(item, in: legacy) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        return legacy
    }

    private static func editingProjectPath(_ item: BatchCaptionQueueItem) -> String {
        "children/\(item.id.uuidString)/edits/\(item.analysisGeneration ?? 0)/project.fcpxml"
    }

    static func internalEditingDirectory(jobID: UUID, item: BatchCaptionQueueItem, queueRoot: URL) -> URL {
        var root = queueRoot.appendingPathComponent(jobID.uuidString).appendingPathComponent("editing")
            .appendingPathComponent(item.id.uuidString)
        if let generation = item.analysisGeneration, generation > 0 {
            root = root.appendingPathComponent("generations").appendingPathComponent(String(generation))
        }
        return root
    }

    private static func restoreInput(in item: inout BatchCaptionQueueItem, folder: URL) throws {
        guard item.reanalysisProject != nil || item.reanalysisInputRelativePath != nil else { return }
        guard let relative = item.reanalysisInputRelativePath,
              relative.hasPrefix("children/\(item.id.uuidString)/inputs/"),
              relative.hasSuffix("/project.fcpxml") else { throw BatchCaptionQueueError.invalidSnapshot }
        let project = try contained(relative, in: folder)
        guard BatchCaptionQueueProjectProofs.validates(item.reanalysisInputProofs, in: project.deletingLastPathComponent()) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        item.reanalysisProject = .init(url: project)
    }

    private static func internalDirectory(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem, queueRoot: URL) -> URL {
        var url = queueRoot.appendingPathComponent(job.id.uuidString)
            .appendingPathComponent("items").appendingPathComponent(item.id.uuidString)
        if let revision = item.artifactRevisionID {
            url = url.appendingPathComponent("revisions").appendingPathComponent(revision.uuidString)
        }
        return url
    }

    private static func copyCheckpoint(from source: URL, to target: URL, item: BatchCaptionQueueItem) throws {
        try copyNativeProject(from: source.appendingPathComponent("project.fcpxml"), to: target, proofs: item.projectProofs)
        for (name, proof) in [("captions.srt", item.srtProof), ("captions.mov", item.movieProof)] {
            guard let proof else { continue }
            let original = source.appendingPathComponent(name), destination = target.appendingPathComponent(name)
            guard try BatchCaptionQueueStore.proof(at: original) == proof else { throw BatchCaptionQueueError.invalidSnapshot }
            if FileManager.default.fileExists(atPath: destination.path) {
                guard try BatchCaptionQueueStore.proof(at: destination) == proof else { throw BatchCaptionQueueError.outputCollision }
            } else { try FileManager.default.copyItem(at: original, to: destination) }
        }
    }

    private static func checkpointIsComplete(_ item: BatchCaptionQueueItem, in directory: URL) -> Bool {
        guard BatchCaptionQueueProjectProofs.validates(item.projectProofs, in: directory) else { return false }
        return [("captions.srt", item.srtProof), ("captions.mov", item.movieProof)].allSatisfy { name, proof in
            guard let proof else { return true }
            return (try? BatchCaptionQueueStore.proof(at: directory.appendingPathComponent(name))) == proof
        }
    }

    static func copyNativeProject(from project: URL, to target: URL,
                                          proofs: [String: BatchCaptionQueueFileProof]?) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: target.appendingPathComponent("project.fcpxml").path) {
            guard BatchCaptionQueueProjectProofs.validates(proofs, in: target) else { throw BatchCaptionQueueError.outputCollision }
            return
        }
        let parent = target.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".collection-" + UUID().uuidString)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        try fm.copyItem(at: project, to: staging.appendingPathComponent("project.fcpxml"))
        try fm.copyItem(at: TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: project),
            to: staging.appendingPathComponent("project.assets"))
        guard BatchCaptionQueueProjectProofs.validates(proofs, in: staging) else { throw BatchCaptionQueueError.invalidSnapshot }
        try fm.moveItem(at: staging, to: target)
    }
}
