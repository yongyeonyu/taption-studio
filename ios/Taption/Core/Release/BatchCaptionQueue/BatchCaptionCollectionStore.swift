import Foundation
import TaptionFileSupportKit
import FinalierProjectFormatKit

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

    static func currentAppDocumentsURL(
        for url: URL,
        documents: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
        knownPreviousDocuments: [URL] = []
    ) -> URL {
        BatchCaptionQueueDocumentLocations.currentAppDocumentsURL(for: url,
            documents: documents, knownPreviousDocuments: knownPreviousDocuments)
    }

    static func canonicalFilePath(_ url: URL) -> String {
        BatchCaptionQueueDocumentLocations.canonicalFilePath(url)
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
        try nativeProjectDeletionURLs(in: directory, protectedPaths: protectedSourcePaths(sources), fileManager: fm)
    }

    /// Canonicalizing a source walks every path component on disk. A group
    /// preflight scans many roots against the same sources, so it computes the
    /// protected set once; duplicates do not change the containment checks.
    static func protectedSourcePaths(_ sources: [URL]) -> [String] {
        var seen = Set<String>()
        return sources.map(canonicalFilePath).filter { seen.insert($0).inserted }
    }

    static func nativeProjectDeletionURLs(
        in directory: URL, protectedPaths: [String], fileManager fm: FileManager = .default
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
            if url.lastPathComponent == "project.finalier", values.isDirectory == true {
                // A package is one owned unit; never walked as separate files.
                enumerator.skipDescendants()
                let packagePath = canonicalFilePath(url)
                guard !protectedPaths.contains(where: { $0 == packagePath || $0.hasPrefix(packagePath + "/") }) else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
                assets.append(url)
            } else if url.lastPathComponent == "user-edit.json", values.isDirectory != true {
                receipts.append(url)
            }
        }
        // Resolve the entire bounded native tree before changing any bytes.
        if let enumerationError { throw enumerationError }
        return documents + assets + receipts
    }

    /// Every recorded and resolved source location, in item order. A device
    /// bookmark resolution is a ~30 ms security-scope round trip, so each
    /// distinct reference resolves once and the distinct set resolves on
    /// `sourceResolutionWidth` concurrent lanes; the returned list (order,
    /// duplicates, fallbacks) is the same as resolving every item in turn.
    /// `resolve` is a test seam.
    static func sourceURLs(
        in job: BatchCaptionQueueJob,
        documents: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
        knownPreviousDocuments: [URL] = [],
        resolve: @escaping @Sendable (BatchCaptionQueueAccessReference) throws -> URL = { try $0.resolve() }
    ) -> [URL] {
        let references = sourceReferences(in: job)
        let resolved = resolveDistinct(references, resolve: resolve, isCancelled: { false }) ?? [:]
        return expand(references, resolved: resolved, documents: documents,
            knownPreviousDocuments: knownPreviousDocuments)
    }

    /// The deletion preflight variant: identical list, but a cancelled task
    /// stops every lane before its next resolution and throws instead of
    /// returning a partially resolved (under-protected) list.
    static func cancellableSourceURLs(
        in job: BatchCaptionQueueJob,
        documents: URL,
        knownPreviousDocuments: [URL] = [],
        resolve: @escaping @Sendable (BatchCaptionQueueAccessReference) throws -> URL = { try $0.resolve() }
    ) throws -> [URL] {
        try Task.checkCancellation()
        let references = sourceReferences(in: job)
        // Only Task-equivalent API is used off-thread, and only while this
        // call blocks inside the closure, so the handle never outlives it.
        let resolved = withUnsafeCurrentTask { task -> [SourceReferenceKey: URL]? in
            let handle = CurrentTaskHandle(task: task)
            return resolveDistinct(references, resolve: resolve, isCancelled: { handle.isCancelled })
        }
        guard let resolved else { throw CancellationError() }
        try Task.checkCancellation()
        return expand(references, resolved: resolved, documents: documents,
            knownPreviousDocuments: knownPreviousDocuments)
    }

    /// Lanes bound concurrent security-scope requests; each lane resolves its
    /// share in turn, so the preflight waits at most ceil(distinct / width)
    /// sequential resolutions.
    static let sourceResolutionWidth = 8

    /// Stride assignment: index `i` runs on lane `i % width`.
    static func sourceResolutionLanes(count: Int, width: Int = sourceResolutionWidth) -> [[Int]] {
        guard count > 0 else { return [] }
        let laneCount = min(max(width, 1), count)
        return (0..<laneCount).map { lane in Array(stride(from: lane, to: count, by: laneCount)) }
    }

    private static func sourceReferences(in job: BatchCaptionQueueJob) -> [BatchCaptionQueueAccessReference] {
        job.allItems.flatMap { item -> [BatchCaptionQueueAccessReference] in
            var references: [BatchCaptionQueueAccessReference] = []
            if case .file(let reference) = item.source { references.append(reference) }
            if let original = item.originalSource { references.append(original) }
            return references
        }
    }

    private static func expand(
        _ references: [BatchCaptionQueueAccessReference], resolved: [SourceReferenceKey: URL],
        documents: URL, knownPreviousDocuments: [URL]
    ) -> [URL] {
        references.flatMap { reference in
            [reference.url, resolved[SourceReferenceKey(reference)] ?? reference.url]
                .flatMap { [$0, currentAppDocumentsURL(for: $0, documents: documents,
                    knownPreviousDocuments: knownPreviousDocuments)] }
        }
    }

    private struct SourceReferenceKey: Hashable {
        let url: URL
        let bookmark: Data?

        init(_ reference: BatchCaptionQueueAccessReference) {
            url = reference.url
            bookmark = reference.bookmark
        }
    }

    /// A failed or stale resolution keeps the recorded URL, exactly as the
    /// per-item `(try? resolve) ?? url` fallback did. Returns nil when
    /// cancelled, never a partial map.
    private static func resolveDistinct(
        _ references: [BatchCaptionQueueAccessReference],
        resolve: @escaping @Sendable (BatchCaptionQueueAccessReference) throws -> URL,
        isCancelled: @escaping @Sendable () -> Bool
    ) -> [SourceReferenceKey: URL]? {
        var seen = Set<SourceReferenceKey>()
        let distinct = references.filter { seen.insert(SourceReferenceKey($0)).inserted }
        let lanes = sourceResolutionLanes(count: distinct.count)
        let state = ResolutionState(count: distinct.count)
        let runLane: @Sendable (Int) -> Void = { lane in
            for index in lanes[lane] {
                if isCancelled() { state.cancel(); return }
                let reference = distinct[index]
                state.store((try? resolve(reference)) ?? reference.url, at: index)
            }
        }
        if lanes.count == 1 {
            runLane(0)
        } else {
            DispatchQueue.concurrentPerform(iterations: lanes.count, execute: runLane)
        }
        guard !isCancelled(), let results = state.completed() else { return nil }
        var resolved: [SourceReferenceKey: URL] = [:]
        for (index, reference) in distinct.enumerated() { resolved[SourceReferenceKey(reference)] = results[index] }
        return resolved
    }

    private final class ResolutionState: @unchecked Sendable {
        private let lock = NSLock()
        private var results: [URL?]
        private var cancelled = false

        init(count: Int) { results = Array(repeating: nil, count: count) }

        func store(_ url: URL, at index: Int) { lock.lock(); results[index] = url; lock.unlock() }
        func cancel() { lock.lock(); cancelled = true; lock.unlock() }

        /// Nil unless every distinct reference finished without cancellation.
        func completed() -> [URL]? {
            lock.lock(); defer { lock.unlock() }
            guard !cancelled else { return nil }
            let finished = results.compactMap { $0 }
            return finished.count == results.count ? finished : nil
        }
    }

    /// `isCancelled` is Task-equivalent API, safe from another thread while
    /// the owning `withUnsafeCurrentTask` closure is still blocked.
    private struct CurrentTaskHandle: @unchecked Sendable {
        let task: UnsafeCurrentTask?
        var isCancelled: Bool { task?.isCancelled ?? false }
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
                    relative.hasPrefix("children/\($0.id.uuidString)/") && relative.hasSuffix("/project.finalier")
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

    /// Returns the re-created folder reference when the recorded bookmark was
    /// stale or unresolvable; the caller persists it with the queue snapshot.
    @discardableResult
    static func publish(_ job: BatchCaptionQueueJob, queueRoot: URL, trace: ProjectOperationTrace? = nil, reportProgress: Bool = true) throws -> BatchCaptionQueueAccessReference? {
        var proofMemo = TaptionFileProofMemo()
        return try publish(job, queueRoot: queueRoot, trace: trace, reportProgress: reportProgress, proofMemo: &proofMemo)
    }

    @discardableResult
    static func publish(_ job: BatchCaptionQueueJob, queueRoot: URL, trace: ProjectOperationTrace? = nil, reportProgress: Bool = true,
                        proofMemo: inout TaptionFileProofMemo) throws -> BatchCaptionQueueAccessReference? {
        var verified = VerifiedCheckpoints()
        return try publish(job, queueRoot: queueRoot, trace: trace, reportProgress: reportProgress,
                           proofMemo: &proofMemo, verified: &verified)
    }

    /// Checkpoints this session verified in a group folder, with the change
    /// stamp of every file the verification read. A later save reuses one
    /// only while its identity, folder and every stamp are unchanged, so an
    /// unchanged item costs a few `stat`s instead of path containment and
    /// proof checks (QUESAV1126, owner choice B). Any rewrite, replacement or
    /// removal of one of those files misses and takes the full verification.
    struct VerifiedCheckpoints: Sendable {
        fileprivate struct Entry: Sendable {
            let identity: String
            let folderPath: String
            let relative: String
            let checkpoint: URL
            let stamps: [URL: TaptionFileChangeStamp]
            var verifiedSecond: Int64
        }
        fileprivate var entries: [UUID: Entry] = [:]
        private(set) var skipCount = 0

        init() {}

        fileprivate mutating func reuse(
            _ item: BatchCaptionQueueItem, identity: String, folder: URL, memo: inout TaptionFileProofMemo
        ) -> Entry? {
            guard var entry = entries[item.id], entry.identity == identity, entry.folderPath == folder.path,
                  entry.stamps.allSatisfy({ (try? TaptionFileChangeStamp.read(at: $0.key)) == $0.value }) else {
                entries.removeValue(forKey: item.id)
                return nil
            }
            // A same-size rewrite can retain both timestamps on a whole-second
            // volume. Use fresh proofs until a verification starts after that
            // second. Older files and subsecond volumes keep the stat-only path.
            if entry.stamps.values.contains(where: {
                $0.changedNanoseconds == 0 && $0.changedSeconds >= entry.verifiedSecond
            }) {
                let start = Int64(Date().timeIntervalSince1970)
                guard BatchCaptionCollectionStore.checkpointIsComplete(item, in: entry.checkpoint),
                      BatchCaptionCollectionStore.checkpointStamps(item, in: entry.checkpoint) == entry.stamps else {
                    entries.removeValue(forKey: item.id)
                    // A failed recheck must not fall back to the same stale proof.
                    memo = TaptionFileProofMemo()
                    return nil
                }
                entry.verifiedSecond = start
                entries[item.id] = entry
            }
            skipCount += 1
            return entry
        }
    }

    /// `proofMemo` lets repeated saves skip rehashing checkpoint files whose
    /// change stamp is unchanged; any rewrite or replacement is hashed again.
    @discardableResult
    static func publish(_ job: BatchCaptionQueueJob, queueRoot: URL, trace: ProjectOperationTrace? = nil, reportProgress: Bool = true,
                        proofMemo: inout TaptionFileProofMemo,
                        verified: inout VerifiedCheckpoints) throws -> BatchCaptionQueueAccessReference? {
        guard let reference = job.collectionFolder else { return nil }
        var job = job
        let trace = (trace ?? ProjectOperationTrace("group_create")).adding(["job_id": .string(job.id.uuidString)])
        var stage = "resolve_group_folder"
        var itemID: UUID?
        do {
            let folder: URL
            var refreshed: BatchCaptionQueueAccessReference?
            var rebased = false
            do {
                let resolution = try reference.resolveRefreshing()
                folder = resolution.url
                refreshed = resolution.refreshed
            } catch {
                // An app-owned Documents folder needs no grant: its recorded
                // (rebased) path stays valid when the bookmark does not.
                let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                let candidate = BatchCaptionQueueDocumentLocations.recordedAppDocumentsURL(for: reference.url, rootURL: queueRoot)
                guard canonicalFilePath(candidate).hasPrefix(canonicalFilePath(documents) + "/") else { throw error }
                folder = candidate
                rebased = true
            }
            let accessed = folder.startAccessingSecurityScopedResource()
            defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
            let fm = FileManager.default
            stage = "create_group_folder"
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if rebased { refreshed = .init(url: folder) }
            if let refreshed { job.collectionFolder = refreshed }
            let manifestURL = folder.appendingPathComponent("collection.json")
            let firstPublication = !fm.fileExists(atPath: manifestURL.path)
            let verbose = reportProgress || firstPublication
            if verbose { trace.log("publish_group", fields: ["manifest_path": .string(manifestURL.path),
                "first_publication": .bool(firstPublication), "item_count": .int(job.allItems.count)]) }
            stage = "validate_existing_group"
            if !firstPublication {
                let existing = try JSONDecoder().decode(Document.self, from: Data(contentsOf: manifestURL))
                guard existing.manifest.id == job.id else { throw BatchCaptionQueueError.outputCollision }
            }
            var children: [TaptionCollectionChild] = []
            stage = "publish_group_children"
            for item in job.allItems {
                itemID = item.id
                // Only a snapshot item names a checkpoint; others publish no path.
                var relative: String?
                if item.hasProjectSnapshot {
                    let identity = checkpointDirectory(item)
                    if let reused = verified.reuse(item, identity: identity, folder: folder, memo: &proofMemo) {
                        relative = reused.relative
                    } else {
                        let published = try publishedCheckpointDirectory(item, in: folder, memo: &proofMemo)
                        relative = published.relative
                        let checkpoint = published.url
                        let verifiedSecond = Int64(Date().timeIntervalSince1970)
                        let before = checkpointStamps(item, in: checkpoint)
                        if checkpointIsComplete(item, in: checkpoint, memo: &proofMemo) {
                            // Remember it only if no file moved while it was verified.
                            if let before, checkpointStamps(item, in: checkpoint) == before {
                                verified.entries[item.id] = .init(identity: identity, folderPath: folder.path,
                                    relative: published.relative, checkpoint: checkpoint, stamps: before,
                                    verifiedSecond: verifiedSecond)
                            }
                        } else {
                            let source = internalDirectory(job: job, item: item, queueRoot: queueRoot)
                            guard BatchCaptionQueueProjectProofs.validates(item.projectProofs, in: source, memo: &proofMemo) else {
                                throw BatchCaptionQueueError.invalidSnapshot
                            }
                            try copyCheckpoint(from: source, to: checkpoint, item: item)
                        }
                    }
                }
                let editingRelative = editingProjectPath(item)
                var hasEditedProject = false
                if item.hasIndividualProject {
                    let editing = try contained(editingRelative, in: folder)
                    let previousEditing = internalEditingDirectory(jobID: job.id, item: item, queueRoot: queueRoot)
                        .appendingPathComponent("project.finalier")
                    if !fm.fileExists(atPath: editing.path), fm.fileExists(atPath: previousEditing.path) {
                        let editedProofs = try BatchCaptionQueueProjectProofs.capture(at: previousEditing, fileManager: fm)
                        try copyNativeProject(from: previousEditing, to: editing.deletingLastPathComponent(), proofs: editedProofs)
                    }
                    hasEditedProject = fm.fileExists(atPath: editing.path)
                }
                let projectPath = hasEditedProject ? editingRelative : relative.map { $0 + "/project.finalier" }
                children.append(TaptionCollectionChild(id: item.id, title: item.displayName,
                    projectRelativePath: projectPath, editGeneration: item.editGeneration ?? 0,
                    analysisGeneration: item.analysisGeneration ?? 0, settingsFingerprint: item.settingsFingerprint))
            }
            itemID = nil
            stage = "write_group_manifest"
            let manifest = TaptionCollectionManifest(id: job.id, title: folder.lastPathComponent,
                activeChildID: job.collectionActiveItemID, children: children)
            _ = try manifest.validated()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            // Children are durable before the one parent publication point.
            try encoder.encode(Document(manifest: manifest, queue: job)).write(to: manifestURL, options: .atomic)
            if verbose { trace.log("publish_group", "ok", fields: ["child_count": .int(children.count)]) }
            return refreshed
        } catch {
            trace.log(stage, "failed", fields: ["item_id": .string(itemID?.uuidString ?? "")], error: error)
            throw error
        }
    }

    static func restore(from manifestURL: URL, queueRoot: URL) throws -> BatchCaptionQueueJob {
        let folder = manifestURL.deletingLastPathComponent()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: manifestURL))
        _ = try document.manifest.validated()
        var job = document.queue
        guard BatchCaptionQueueSnapshotPolicy.isValid(job, expectedID: document.manifest.id),
              document.manifest.children.map(\.id) == job.allItems.map(\.id) else {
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
        return BatchCaptionQueueSnapshotPolicy.recovered(job)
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
        guard FinalierProjectPaths.canonicalPackageURL(target).path
                == FinalierProjectPaths.canonicalPackageURL(project.resolvingSymlinksInPath()).path else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let receipt = UserEditReceipt(jobID: job.id, itemID: item.id,
            analysisGeneration: item.analysisGeneration ?? 0, savedAt: Date(),
            projectProof: try BatchCaptionQueueProjectProofs.packageProof(at: target))
        let marker = try contained(editingProjectPath(item).replacingOccurrences(of: "/project.finalier", with: "/user-edit.json"), in: folder)
        try JSONEncoder().encode(receipt).write(to: marker, options: .atomic)
        return receipt.savedAt
    }

    private static func recoverUserEdit(in item: inout BatchCaptionQueueItem, job: BatchCaptionQueueJob, folder: URL) throws {
        let project = try contained(editingProjectPath(item), in: folder)
        let marker = try contained(editingProjectPath(item).replacingOccurrences(of: "/project.finalier", with: "/user-edit.json"), in: folder)
        guard FileManager.default.fileExists(atPath: marker.path) else { return }
        guard let size = try marker.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 16_384 else { return }
        let data = try Data(contentsOf: marker)
        guard data.count < 16_384,
              let receipt = try? JSONDecoder().decode(UserEditReceipt.self, from: data),
              receipt.jobID == job.id, receipt.itemID == item.id,
              receipt.analysisGeneration == (item.analysisGeneration ?? 0),
              (try? BatchCaptionQueueProjectProofs.packageProof(at: project)) == receipt.projectProof else { return }
        item.hasUserEdits = true
        item.lastUserEditAt = receipt.savedAt
        item.editGeneration = max(1, item.editGeneration ?? 0)
    }

    static func contained(_ relative: String, in folder: URL) throws -> URL {
        do {
            let url = try TaptionContainedPath.resolve(relative, in: folder)
            // One spelling for a package URL (no trailing slash) so `URL ==`
            // agrees across every owner.
            return FinalierProjectPaths.isPackageURL(url) ? FinalierProjectPaths.canonicalPackageURL(url) : url
        } catch { throw BatchCaptionQueueError.invalidSnapshot }
    }

    private static func checkpointDirectory(_ item: BatchCaptionQueueItem) -> String {
        // Canonical FCPXML can stay byte-identical while saved frame/cache
        // sidecars advance. Every durable file participates in this immutable
        // checkpoint identity; otherwise the next stage collides with the old
        // copy and prevents publishing both the collection and queue state.
        let identity = TaptionCheckpointDigest.collection(project: item.projectProofs ?? [:],
            subtitle: item.srtProof, movie: item.movieProof)
        return "children/\(item.id.uuidString)/revisions/\(item.artifactRevisionID?.uuidString ?? "legacy")/\(identity)"
    }

    private static func legacyCheckpointDirectory(_ item: BatchCaptionQueueItem) -> String {
        let ledgerProof = item.projectProofs?.keys
            .filter { $0.hasSuffix("/generation.json") }
            .sorted().last
            .flatMap { item.projectProofs?[$0] }
        let identity = [ledgerProof?.sha256,
                        item.srtProof?.sha256, item.movieProof?.sha256].compactMap { $0 }.joined(separator: "-")
        return "children/\(item.id.uuidString)/revisions/\(item.artifactRevisionID?.uuidString ?? "legacy")/\(identity.isEmpty ? "pending" : identity)"
    }

    /// The checkpoint's relative path and its resolved URL, each resolved once.
    private static func publishedCheckpointDirectory(_ item: BatchCaptionQueueItem, in folder: URL,
                                                     memo: inout TaptionFileProofMemo) throws -> (relative: String, url: URL) {
        let current = checkpointDirectory(item)
        let currentURL = try contained(current, in: folder)
        if FileManager.default.fileExists(atPath: currentURL.path) { return (current, currentURL) }
        let legacy = legacyCheckpointDirectory(item)
        let legacyURL = try contained(legacy, in: folder)
        // An unchanged, fully verified legacy bundle already owns its bytes.
        // Reuse it instead of duplicating large retained MOVs on upgrade. A new
        // sidecar generation fails this proof check and takes the new identity.
        return checkpointIsComplete(item, in: legacyURL, memo: &memo) ? (legacy, legacyURL) : (current, currentURL)
    }

    /// Change stamps of every file `checkpointIsComplete` reads, at the same
    /// resolved locations; nil when any of them is missing or escapes.
    private static func checkpointStamps(_ item: BatchCaptionQueueItem, in directory: URL) -> [URL: TaptionFileChangeStamp]? {
        guard let proofs = item.projectProofs, !proofs.isEmpty else { return nil }
        let resolved = directory.resolvingSymlinksInPath().standardizedFileURL
        var urls: [URL] = []
        for relative in proofs.keys {
            guard let url = try? TaptionContainedPath.resolve(relative, in: resolved, syntax: .fileSystem) else { return nil }
            urls.append(url)
        }
        for (name, proof) in [("captions.srt", item.srtProof), ("captions.mov", item.movieProof)] where proof != nil {
            urls.append(directory.appendingPathComponent(name))
        }
        var stamps: [URL: TaptionFileChangeStamp] = [:]
        for url in urls {
            guard let stamp = try? TaptionFileChangeStamp.read(at: url) else { return nil }
            stamps[url] = stamp
        }
        return stamps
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
        "children/\(item.id.uuidString)/edits/\(item.analysisGeneration ?? 0)/project.finalier"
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
              relative.hasSuffix("/project.finalier") else { throw BatchCaptionQueueError.invalidSnapshot }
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
        try copyNativeProject(from: source.appendingPathComponent("project.finalier"), to: target, proofs: item.projectProofs)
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
        var memo = TaptionFileProofMemo()
        return checkpointIsComplete(item, in: directory, memo: &memo)
    }

    private static func checkpointIsComplete(_ item: BatchCaptionQueueItem, in directory: URL,
                                             memo: inout TaptionFileProofMemo) -> Bool {
        guard BatchCaptionQueueProjectProofs.validates(item.projectProofs, in: directory, memo: &memo) else { return false }
        for (name, proof) in [("captions.srt", item.srtProof), ("captions.mov", item.movieProof)] {
            guard let proof else { continue }
            guard (try? memo.proof(at: directory.appendingPathComponent(name))) == proof else { return false }
        }
        return true
    }

    static func copyNativeProject(from project: URL, to target: URL,
                                          proofs: [String: BatchCaptionQueueFileProof]?) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: target.appendingPathComponent("project.finalier").path) {
            guard BatchCaptionQueueProjectProofs.validates(proofs, in: target) else { throw BatchCaptionQueueError.outputCollision }
            return
        }
        let parent = target.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".collection-" + UUID().uuidString)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        // One generation (the proven one), its blobs and managed media; never a
        // directory copy of the whole source package.
        do {
            try BatchCaptionQueueProjectProofs.writeSnapshot(of: project, to: staging, proofs: proofs)
            guard BatchCaptionQueueProjectProofs.validates(proofs, in: staging) else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
            try fm.moveItem(at: staging, to: target)
        } catch {
            // A failed snapshot or rename must not leave its staging copy behind.
            try? fm.removeItem(at: staging)
            throw error
        }
    }
}
