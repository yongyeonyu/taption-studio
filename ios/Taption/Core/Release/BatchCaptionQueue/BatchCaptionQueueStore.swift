import Foundation
import TaptionFileSupportKit

actor BatchCaptionQueueStore {
    let rootURL: URL
    private let fileManager: FileManager
    /// Checkpoint proofs of the most recently published queue, keyed by file
    /// change stamp, so a save does not rehash unchanged items. Reset per job.
    /// `verified` names the checkpoints this session already verified, so an
    /// unchanged item is reused by its file stamps alone (QUESAV1126).
    private var publicationProofs: (jobID: UUID, memo: TaptionFileProofMemo,
                                    verified: BatchCaptionCollectionStore.VerifiedCheckpoints)?
    /// Checkpoint file proofs reused instead of rehashed for the current job.
    var publicationProofReuseCount: Int { publicationProofs?.memo.hitCount ?? 0 }
    /// Checkpoints reused by unchanged file stamps instead of re-verified.
    var publicationCheckpointReuseCount: Int { publicationProofs?.verified.skipCount ?? 0 }

    nonisolated private static func defaultRootURL(fileManager: FileManager) -> URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BatchCaptionQueue", isDirectory: true)
    }

    nonisolated static func currentAppDocumentsURL(
        for url: URL, rootURL: URL? = nil, fileManager: FileManager = .default
    ) -> URL {
        BatchCaptionQueueDocumentLocations.recordedAppDocumentsURL(for: url,
            rootURL: rootURL ?? defaultRootURL(fileManager: fileManager), fileManager: fileManager)
    }

    nonisolated static func collectionDeletionManifest(
        for manifest: URL, expectedID: UUID, rootURL: URL? = nil, fileManager: FileManager = .default
    ) -> URL {
        BatchCaptionQueueDocumentLocations.collectionDeletionManifest(for: manifest, expectedID: expectedID,
            rootURL: rootURL ?? defaultRootURL(fileManager: fileManager), fileManager: fileManager)
    }

    private func appDocumentRoots() throws -> [URL] {
        let record = rootURL.appendingPathComponent("app-document-roots.json")
        guard fileManager.fileExists(atPath: record.path) else { return [] }
        return try JSONDecoder().decode([URL].self, from: Data(contentsOf: record))
    }

    private func rememberAppDocuments() throws {
        var known = try appDocumentRoots()
        let current = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        guard !known.contains(where: {
            BatchCaptionCollectionStore.canonicalFilePath($0) == BatchCaptionCollectionStore.canonicalFilePath(current)
        }) else { return }
        known.append(current)
        try JSONEncoder().encode(known).write(to: rootURL.appendingPathComponent("app-document-roots.json"), options: .atomic)
    }

    private func requirePublicationAllowed(for id: UUID) throws {
        try projectDeletion(for: id).requirePublicationAllowed()
    }

    private func projectDeletion(for id: UUID) throws -> BatchCaptionProjectDeletionState {
        let url = jobDirectory(id).appendingPathComponent("project-deletion.json")
        guard fileManager.fileExists(atPath: url.path) else { return BatchCaptionProjectDeletionState() }
        return try JSONDecoder().decode(BatchCaptionProjectDeletionState.self, from: Data(contentsOf: url))
    }

    private func saveProjectDeletion(_ deletion: BatchCaptionProjectDeletionState, for id: UUID) throws {
        let directory = jobDirectory(id)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(deletion).write(to: directory.appendingPathComponent("project-deletion.json"), options: .atomic)
    }

    func isCollectionProjectDeleted(for id: UUID) throws -> Bool {
        try projectDeletion(for: id).groupDeleted
    }

    private func retainingUndeletedProjects(in job: BatchCaptionQueueJob) throws -> BatchCaptionQueueJob {
        try projectDeletion(for: job.id).retainingUndeletedProjects(in: job)
    }

    /// Serialized with publication. Preflight preserves rejected deletions;
    /// durable pending intent blocks resurrection after a partial remove.
    func deleteCollectionProject(at manifest: URL, expectedID: UUID, childID: UUID?, trace: ProjectOperationTrace? = nil) throws -> BatchCaptionQueueJob? {
        let trace = (trace ?? ProjectOperationTrace("project_delete")).adding([
            "job_id": .string(expectedID.uuidString), "child_id": .string(childID?.uuidString ?? ""),
            "manifest_path": .string(manifest.path)
        ])
        var stage = "resolve_delete_path"
        trace.log(stage)
        do {
            let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let knownDocuments = try appDocumentRoots()
            func relocated(_ url: URL) -> URL {
                BatchCaptionCollectionStore.currentAppDocumentsURL(for: url, documents: documents,
                    knownPreviousDocuments: knownDocuments)
            }
            let manifest = Self.collectionDeletionManifest(for: relocated(manifest), expectedID: expectedID,
                rootURL: rootURL, fileManager: fileManager)
            let folder = manifest.deletingLastPathComponent()
            let accessed = folder.startAccessingSecurityScopedResource()
            defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
            var ancestorScopes: [URL] = []
            defer { for url in ancestorScopes { url.stopAccessingSecurityScopedResource() } }
            // A recovered child URL may require its selected parent's grant even
            // for the first manifest read, before the missing-document fallback.
            if let data = try? Data(contentsOf: jobDirectory(expectedID).appendingPathComponent("queue.json")),
               let saved = try? JSONDecoder().decode(BatchCaptionQueueJob.self, from: data),
               saved.id == expectedID, saved.schema == BatchCaptionQueueJob.schemaVersion {
                let manifestPath = BatchCaptionCollectionStore.canonicalFilePath(manifest)
                for grant in saved.folderAccesses {
                    guard let root = try? grant.resolve(),
                          manifestPath.hasPrefix(BatchCaptionCollectionStore.canonicalFilePath(root) + "/") else { continue }
                    if root.startAccessingSecurityScopedResource() { ancestorScopes.append(root) }
                }
            }
            stage = "read_delete_manifest"
            trace.log(stage, fields: ["resolved_manifest_path": .string(manifest.path),
                "security_scope_started": .bool(accessed), "ancestor_scope_count": .int(ancestorScopes.count)])
            let queue: BatchCaptionQueueJob
            let manifestWasMissing: Bool
            do {
                queue = try BatchCaptionCollectionStore.deletionDocument(at: manifest, expectedID: expectedID).queue
                manifestWasMissing = false
            } catch {
                let failure = error as NSError
                guard failure.domain == NSCocoaErrorDomain,
                      [NSFileReadNoSuchFileError, NSFileNoSuchFileError].contains(failure.code),
                      manifest.lastPathComponent == "collection.json" else { throw error }
                stage = "recover_delete_checkpoint"
                trace.log(stage)
                let saved = try JSONDecoder().decode(BatchCaptionQueueJob.self,
                    from: Data(contentsOf: jobDirectory(expectedID).appendingPathComponent("queue.json")))
                guard BatchCaptionQueueSnapshotPolicy.isValid(saved, expectedID: expectedID),
                      let reference = saved.collectionFolder else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
                let resolvedFolder = (try? reference.resolve()).map(relocated)
                let boundFolder = Self.collectionDeletionManifest(for: reference.url.appendingPathComponent("collection.json"),
                    expectedID: expectedID, rootURL: rootURL, fileManager: fileManager).deletingLastPathComponent()
                let requestedPath = BatchCaptionCollectionStore.canonicalFilePath(folder)
                guard requestedPath == BatchCaptionCollectionStore.canonicalFilePath(relocated(reference.url))
                        || resolvedFolder.map(BatchCaptionCollectionStore.canonicalFilePath) == requestedPath
                        || BatchCaptionCollectionStore.canonicalFilePath(boundFolder) == requestedPath else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
                var roots = [documents]
                let manifestPath = BatchCaptionCollectionStore.canonicalFilePath(manifest)
                for reference in saved.folderAccesses {
                    // The persisted URL can predate a folder/container move.
                    // Only the resolved grant bounds the missing-file proof.
                    guard let root = try? reference.resolve(),
                          manifestPath.hasPrefix(BatchCaptionCollectionStore.canonicalFilePath(root) + "/") else { continue }
                    if root.startAccessingSecurityScopedResource() { ancestorScopes.append(root) }
                    roots.append(root)
                }
                var provedMissing = false
                for root in roots where manifestPath.hasPrefix(BatchCaptionCollectionStore.canonicalFilePath(root) + "/") {
                    if try BatchCaptionCollectionStore.provesMissingDocument(at: manifest, within: root, fileManager: fileManager) {
                        provedMissing = true
                        break
                    }
                }
                guard provedMissing else { throw error }
                queue = saved
                manifestWasMissing = true
            }
            stage = "preflight_delete_paths"
            trace.log(stage, fields: ["manifest_missing": .bool(manifestWasMissing), "item_count": .int(queue.allItems.count)])
            var sources = try BatchCaptionCollectionStore.cancellableSourceURLs(in: queue, documents: documents,
                knownPreviousDocuments: knownDocuments)
            if let reference = queue.collectionFolder {
                let recordedPath = BatchCaptionCollectionStore.canonicalFilePath(relocated(reference.url))
                let folderPath = BatchCaptionCollectionStore.canonicalFilePath(folder)
                if recordedPath != folderPath {
                    // Preserve originals stored inside a relocated project's assets
                    // even when their own old reference has no usable bookmark.
                    let relocatedSources = try sources.compactMap { source -> URL? in
                        let path = BatchCaptionCollectionStore.canonicalFilePath(source)
                        guard path.hasPrefix(recordedPath + "/") else { return nil }
                        return try BatchCaptionCollectionStore.contained(String(path.dropFirst(recordedPath.count + 1)), in: folder)
                    }
                    sources.append(contentsOf: relocatedSources)
                }
            }
            var deletion = try projectDeletion(for: expectedID)
            if let childID {
                guard let item = queue.allItems.first(where: { $0.id == childID }) else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
                let edits = try BatchCaptionCollectionStore.contained("children/\(childID.uuidString)/edits", in: folder)
                let internalEdits = jobDirectory(expectedID).appendingPathComponent("editing").appendingPathComponent(childID.uuidString)
                let paths = try deletionURLs(in: [edits, internalEdits], preserving: sources)
                stage = "record_delete_intent"
                trace.log(stage, fields: ["native_file_count": .int(paths.count)])
                deletion.beginChild(childID, generation: item.editGeneration ?? 0)
                try saveProjectDeletion(deletion, for: expectedID)
                stage = "remove_native_projects"
                trace.log(stage)
                for url in paths { try fileManager.removeItem(at: url) }
                stage = "complete_delete_intent"
                deletion.completeChild(childID)
                try saveProjectDeletion(deletion, for: expectedID)
                var updated = try retainingUndeletedProjects(in: queue)
                // Publish to the validated folder just operated on, not a stale
                // bookmark or an original folder embedded in a copied manifest.
                updated.collectionFolder = .init(url: folder)
                try save(updated, publishingCollection: !manifestWasMissing, selectingAsCurrent: false, trace: trace)
                trace.log("delete_storage", "ok")
                return updated
            }
            // Validate each child root before any mutation; never delete the user's
            // selected parent directory as a whole, which may contain source media.
            let childRoots = try queue.allItems.map {
                try BatchCaptionCollectionStore.contained("children/\($0.id.uuidString)", in: folder)
            }
            let internalRoots = ["items", "editing"].map { jobDirectory(expectedID).appendingPathComponent($0) }
            let paths = try deletionURLs(in: childRoots + internalRoots, preserving: sources)
            stage = "record_delete_intent"
            trace.log(stage, fields: ["native_file_count": .int(paths.count), "preserved_source_count": .int(sources.count)])
            deletion.beginGroup()
            try saveProjectDeletion(deletion, for: expectedID)
            stage = "remove_native_projects"
            trace.log(stage)
            for url in paths { try fileManager.removeItem(at: url) }
            stage = "remove_group_manifest"
            trace.log(stage)
            if !manifestWasMissing { try fileManager.removeItem(at: manifest) }
            if fileManager.fileExists(atPath: folder.path),
               try fileManager.contentsOfDirectory(atPath: folder.path).isEmpty { try fileManager.removeItem(at: folder) }
            stage = "complete_delete_intent"
            deletion.completeGroup()
            try saveProjectDeletion(deletion, for: expectedID)
            trace.log("delete_storage", "ok")
            return nil
        } catch {
            trace.log(stage, error is CancellationError ? "cancelled" : "failed", error: error)
            throw error
        }
    }

    private func deletionURLs(in roots: [URL], preserving sources: [URL]) throws -> [URL] {
        var seen = Set<String>()
        let protectedPaths = BatchCaptionCollectionStore.protectedSourcePaths(sources)
        return try roots.flatMap {
            try BatchCaptionCollectionStore.nativeProjectDeletionURLs(in: $0, protectedPaths: protectedPaths,
                fileManager: fileManager)
        }.filter { seen.insert(BatchCaptionCollectionStore.canonicalFilePath($0)).inserted }
    }

    init(rootURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.rootURL = rootURL ?? Self.defaultRootURL(fileManager: fileManager)
    }

    /// Explicit dismissal is a small, synchronous local write. It cannot wait
    /// behind an active worker's project publication or be undone by its late
    /// queue snapshot. Native projects and collection manifests are unchanged.
    nonisolated func setPanelDismissed(_ dismissed: Bool, for jobID: UUID) throws {
        let directory = jobDirectory(jobID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(dismissed).write(
            to: directory.appendingPathComponent("panel-dismissed.json"), options: .atomic)
    }

    nonisolated func isPanelDismissed(for jobID: UUID) throws -> Bool {
        let url = jobDirectory(jobID).appendingPathComponent("panel-dismissed.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        return try JSONDecoder().decode(Bool.self, from: Data(contentsOf: url))
    }

    /// Removed (not archived) cards. The tombstone is written synchronously
    /// before the removal is published, so a failed or late save, a cold
    /// restore or a group reopen cannot bring the card back. Item IDs are never
    /// reused: every import creates a fresh identity.
    nonisolated func recordRemovedItems(_ ids: Set<UUID>, for jobID: UUID) throws {
        guard !ids.isEmpty else { return }
        let merged = try removedItemIDs(for: jobID).union(ids)
        let directory = jobDirectory(jobID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(merged.map(\.uuidString).sorted()).write(
            to: directory.appendingPathComponent("removed-items.json"), options: .atomic)
    }

    nonisolated func removedItemIDs(for jobID: UUID) throws -> Set<UUID> {
        let url = jobDirectory(jobID).appendingPathComponent("removed-items.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let names = try JSONDecoder().decode([String].self, from: Data(contentsOf: url))
        return Set(try names.map {
            guard let id = UUID(uuidString: $0) else { throw BatchCaptionQueueError.invalidSnapshot }
            return id
        })
    }

    private func retainingUnremovedItems(in job: BatchCaptionQueueJob) throws -> BatchCaptionQueueJob {
        let removed = try removedItemIDs(for: job.id)
        guard !removed.isEmpty else { return job }
        var result = job
        result.items.removeAll { removed.contains($0.id) }
        result.archivedItems?.removeAll { removed.contains($0.id) }
        if let active = result.collectionActiveItemID, removed.contains(active) { result.collectionActiveItemID = nil }
        return result
    }

    func save(_ job: BatchCaptionQueueJob, publishingCollection: Bool = true,
              selectingAsCurrent: Bool = true, trace: ProjectOperationTrace? = nil) throws {
        let firstSave = !fileManager.fileExists(atPath: jobDirectory(job.id).appendingPathComponent("queue.json").path)
        let verbose = trace != nil || firstSave
        let trace = (trace ?? ProjectOperationTrace(firstSave ? "queue_create" : "queue_save")).adding([
            "job_id": .string(job.id.uuidString), "item_count": .int(job.allItems.count)
        ])
        var stage = "validate_queue_snapshot"
        if verbose { trace.log(stage) }
        do {
            var job = try retainingUnremovedItems(in: retainingUndeletedProjects(in: job))
            if publishingCollection { try requirePublicationAllowed(for: job.id) }
            try BatchCaptionQueueSnapshotPolicy.validate(job)
            let directory = jobDirectory(job.id)
            stage = "prepare_queue_directory"
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try rememberAppDocuments()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            stage = "publish_group"
            if publishingCollection {
                let previous = publicationProofs?.jobID == job.id ? publicationProofs : nil
                var memo = previous?.memo ?? TaptionFileProofMemo()
                var verified = previous?.verified ?? BatchCaptionCollectionStore.VerifiedCheckpoints()
                defer { publicationProofs = (jobID: job.id, memo: memo, verified: verified) }
                if let refreshed = try BatchCaptionCollectionStore.publish(job, queueRoot: rootURL, trace: trace,
                    reportProgress: verbose, proofMemo: &memo, verified: &verified) {
                    // Persist the re-created bookmark so the next cold restore resolves it.
                    job.collectionFolder = refreshed
                }
            }
            stage = "write_queue_snapshot"
            if verbose { trace.log(stage) }
            try encoder.encode(job).write(to: directory.appendingPathComponent("queue.json"), options: .atomic)
            stage = "select_current_queue"
            if selectingAsCurrent {
                try Data(job.id.uuidString.utf8).write(to: rootURL.appendingPathComponent("current.txt"), options: .atomic)
            }
            if verbose { trace.log("save_queue", "ok", fields: ["first_save": .bool(firstSave)]) }
        } catch {
            trace.log(stage, error is CancellationError ? "cancelled" : "failed", error: error)
            throw error
        }
    }

    func restore() throws -> BatchCaptionQueueJob? {
        collectStaleCutInputs()
        let current = rootURL.appendingPathComponent("current.txt")
        guard fileManager.fileExists(atPath: current.path) else { return nil }
        let identity = try String(contentsOf: current, encoding: .utf8)
        guard let id = UUID(uuidString: identity) else { throw BatchCaptionQueueError.invalidSnapshot }
        completePendingProjectDeletion(for: id)
        guard try !projectDeletion(for: id).groupDeleted else { return nil }
        var job = try JSONDecoder().decode(BatchCaptionQueueJob.self,
            from: Data(contentsOf: jobDirectory(id).appendingPathComponent("queue.json")))
        try BatchCaptionQueueSnapshotPolicy.validate(job, expectedID: id)
        job = BatchCaptionQueueSnapshotPolicy.recovered(job, panelDismissed: try isPanelDismissed(for: id))
        return try retainingUnremovedItems(in: retainingUndeletedProjects(in: job))
    }

    /// A partial removal leaves a durable intent that blocks every later
    /// publication of this queue. Removal is idempotent, so a cold restore
    /// finishes the recorded deletion; an unavailable folder keeps the intent
    /// for an explicit retry. Sources and retained SRT/MOVs stay protected by
    /// the same preflight.
    private func completePendingProjectDeletion(for id: UUID) {
        guard let pending = try? projectDeletion(for: id).pending,
              let data = try? Data(contentsOf: jobDirectory(id).appendingPathComponent("queue.json")),
              let saved = try? JSONDecoder().decode(BatchCaptionQueueJob.self, from: data),
              BatchCaptionQueueSnapshotPolicy.isValid(saved, expectedID: id),
              let reference = saved.collectionFolder else { return }
        let manifest = reference.url.appendingPathComponent("collection.json")
        if pending.group {
            _ = try? deleteCollectionProject(at: manifest, expectedID: id, childID: nil)
            return
        }
        // Each child completes its own intent; only the last one can republish.
        for childID in pending.childEditGenerations.keys.sorted().compactMap({ UUID(uuidString: $0) }) {
            _ = try? deleteCollectionProject(at: manifest, expectedID: id, childID: childID)
        }
    }

    func itemDirectory(jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> URL {
        try requirePublicationAllowed(for: jobID)
        var directory = jobDirectory(jobID).appendingPathComponent("items", isDirectory: true)
            .appendingPathComponent(itemID.uuidString, isDirectory: true)
        if let revisionID {
            directory = directory.appendingPathComponent("revisions", isDirectory: true)
                .appendingPathComponent(revisionID.uuidString, isDirectory: true)
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    func projectURL(jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> URL {
        try itemDirectory(jobID: jobID, itemID: itemID, revisionID: revisionID).appendingPathComponent("project.finalier")
    }

    /// A completed item's checkpoint is immutable to the foreground editor.
    /// Publish a complete editable copy once, then preserve subsequent edits.
    func editableProjectURL(jobID: UUID, item: BatchCaptionQueueItem) throws -> URL {
        try requirePublicationAllowed(for: jobID)
        guard item.canOpen,
              try validatesProject(item.projectProofs, jobID: jobID, itemID: item.id, revisionID: item.artifactRevisionID),
              let proofs = item.projectProofs else { throw BatchCaptionQueueError.invalidSnapshot }
        let destination = BatchCaptionCollectionStore.internalEditingDirectory(jobID: jobID, item: item, queueRoot: rootURL)
        let result = destination.appendingPathComponent("project.finalier")
        if fileManager.fileExists(atPath: result.path) { return result }
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".staging-" + UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        let original = try projectURL(jobID: jobID, itemID: item.id, revisionID: item.artifactRevisionID)
        try BatchCaptionQueueProjectProofs.writeSnapshot(of: original, to: staging, proofs: proofs)
        for (relative, proof) in proofs {
            guard validates(proof, at: staging.appendingPathComponent(relative)) else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
        }
        // An interrupted copy is never opened. Leave its staging evidence intact.
        try fileManager.moveItem(at: staging, to: destination)
        return result
    }

    func editableProjectURL(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) throws -> URL {
        try requirePublicationAllowed(for: job.id)
        guard item.canOpen,
              try validatesProject(item.projectProofs, jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let checkpoint = try projectURL(jobID: job.id, itemID: item.id, revisionID: item.artifactRevisionID)
        if let external = try BatchCaptionCollectionStore.editableProject(job: job, item: item, checkpoint: checkpoint) {
            return external
        }
        return try editableProjectURL(jobID: job.id, item: item)
    }

    func restoreCollection(from url: URL) throws -> BatchCaptionQueueJob {
        let folder = url.deletingLastPathComponent()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let document = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self, from: Data(contentsOf: url))
        guard try !projectDeletion(for: document.queue.id).groupDeleted else { throw CancellationError() }
        // Group restore imports native checkpoints. A partial deletion must be
        // retried before any importer can recreate them.
        if try projectDeletion(for: document.queue.id).pending?.group == true {
            throw BatchCaptionQueueError.interrupted
        }
        return try retainingUnremovedItems(in: retainingUndeletedProjects(in:
            BatchCaptionCollectionStore.restore(from: url, queueRoot: rootURL)))
    }

    func recordUserEdit(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem, project: URL) throws -> Date {
        try requirePublicationAllowed(for: job.id)
        return try BatchCaptionCollectionStore.recordUserEdit(job: job, item: item, project: project)
    }

    func collectionProjectEntries(for job: BatchCaptionQueueJob) throws -> [RecentProjectEntry] {
        let job = try retainingUndeletedProjects(in: job)
        guard let reference = job.collectionFolder else { return [] }
        let folder = try reference.resolve()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let manifest = folder.appendingPathComponent("collection.json")
        guard fileManager.fileExists(atPath: manifest.path) else { return [] }
        let savedAt = (try? manifest.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        var entries = [RecentProjectEntry(id: "collection:\(job.id.uuidString)", displayName: folder.lastPathComponent,
            path: manifest.path, bookmarkData: try? folder.bookmarkData(options: [.minimalBookmark],
                includingResourceValuesForKeys: nil, relativeTo: nil), lastOpenedAt: savedAt,
            sourceKind: .collectionProject)]
        for item in job.allItems where item.hasIndividualProject {
            guard let project = try BatchCaptionCollectionStore.individualProjectURL(job: job, item: item),
                  fileManager.fileExists(atPath: project.path) else { continue }
            let videoPath: String?
            let photoIdentifier: String?
            switch item.source {
            case .file(let file): videoPath = file.url.path; photoIdentifier = nil
            case .photos(let identifier): videoPath = nil; photoIdentifier = identifier
            }
            entries.append(RecentProjectEntry(id: "collection:\(job.id.uuidString):child:\(item.id.uuidString)", displayName: item.displayName,
                path: project.path, bookmarkData: try? project.bookmarkData(options: [.minimalBookmark],
                    includingResourceValuesForKeys: nil, relativeTo: nil),
                lastOpenedAt: item.lastUserEditAt ?? savedAt, sourceKind: .collectionChildProject,
                videoPath: videoPath, photoLibraryVideoIdentifier: photoIdentifier))
        }
        return entries
    }

    func cutInputSnapshot(from project: URL, jobID: UUID, itemID: UUID) throws -> URL {
        let proofs = try BatchCaptionQueueProjectProofs.capture(at: project, fileManager: fileManager)
        let allocation = UUID()
        Self.liveCutInputs.insert(allocation)
        let target = jobDirectory(jobID).appendingPathComponent("cut-inputs/\(allocation.uuidString)/\(itemID.uuidString)")
        try BatchCaptionCollectionStore.copyNativeProject(from: project, to: target, proofs: proofs)
        return target.appendingPathComponent("project.finalier")
    }

    /// Cut inputs are derived copies that only this process's export and
    /// preparation session reference (in memory). Every allocation made by an
    /// earlier process is therefore unreferenced and is removed; allocations of
    /// the current process, queue checkpoints, collection folders and sources
    /// are never touched. Only `<job>/cut-inputs/<UUID>` entries are candidates.
    func collectStaleCutInputs() {
        guard let jobs = try? fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: nil) else { return }
        for job in jobs where UUID(uuidString: job.lastPathComponent) != nil {
            let inputs = job.appendingPathComponent("cut-inputs", isDirectory: true)
            guard let values = try? inputs.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true,
                  let entries = try? fileManager.contentsOfDirectory(at: inputs, includingPropertiesForKeys: nil) else { continue }
            for entry in entries {
                guard let allocation = UUID(uuidString: entry.lastPathComponent),
                      !Self.liveCutInputs.contains(allocation) else { continue }
                try? fileManager.removeItem(at: entry)
            }
        }
    }

    nonisolated private static let liveCutInputs = LiveCutInputs()

    /// Process-wide, so a second store instance never collects a live copy.
    nonisolated private final class LiveCutInputs: @unchecked Sendable {
        private let lock = NSLock()
        private var allocations = Set<UUID>()
        func insert(_ id: UUID) { lock.lock(); allocations.insert(id); lock.unlock() }
        func contains(_ id: UUID) -> Bool { lock.lock(); defer { lock.unlock() }; return allocations.contains(id) }
    }

    func reanalysisInputURL(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) throws -> URL {
        try requirePublicationAllowed(for: job.id)
        if let folder = job.collectionFolder {
            let directory = try folder.resolve()
            let accessed = directory.startAccessingSecurityScopedResource()
            defer { if accessed { directory.stopAccessingSecurityScopedResource() } }
            let target = try BatchCaptionCollectionStore.contained(
                "children/\(item.id.uuidString)/inputs/\(UUID().uuidString)/project.finalier", in: directory)
            try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            return target
        }
        return try projectURL(jobID: job.id, itemID: item.id, revisionID: UUID())
    }

    func captureReanalysisProofs(at url: URL) throws -> [String: BatchCaptionQueueFileProof] {
        try BatchCaptionQueueProjectProofs.capture(at: url, fileManager: fileManager)
    }

    func subtitleRegenerationInput(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) throws
        -> BatchCaptionQueueSubtitleRegenerationInput {
        let project = try editableProjectURL(job: job, item: item)
        let proofs = try BatchCaptionQueueProjectProofs.capture(at: project, fileManager: fileManager)
        // copyNativeProject atomically moves into a new directory; the input
        // URL allocator already creates its parent for direct project writers.
        let allocated = try reanalysisInputURL(job: job, item: item)
        let input = allocated.deletingLastPathComponent().appendingPathComponent("snapshot/project.finalier")
        try BatchCaptionCollectionStore.copyNativeProject(from: project,
            to: input.deletingLastPathComponent(), proofs: proofs)
        return .init(jobID: job.id, original: item, project: input,
            proofs: try captureReanalysisProofs(at: input), collectionFolder: job.collectionFolder)
    }

    func srtURL(jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> URL {
        try itemDirectory(jobID: jobID, itemID: itemID, revisionID: revisionID).appendingPathComponent("captions.srt")
    }

    func movieURL(jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> URL {
        try itemDirectory(jobID: jobID, itemID: itemID, revisionID: revisionID).appendingPathComponent("captions.mov")
    }

    func captureProjectProofs(jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> [String: BatchCaptionQueueFileProof] {
        try BatchCaptionQueueProjectProofs.capture(at: projectURL(jobID: jobID, itemID: itemID, revisionID: revisionID), fileManager: fileManager)
    }

    func validatesProject(_ proofs: [String: BatchCaptionQueueFileProof]?, jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> Bool {
        BatchCaptionQueueProjectProofs.validates(proofs, in: try itemDirectory(jobID: jobID, itemID: itemID, revisionID: revisionID))
    }

    nonisolated static func relativeProjectPath(file: URL, directory: URL) throws -> String {
        try BatchCaptionQueueProjectProofs.relativeProjectPath(file: file, directory: directory)
    }

    func recordPhotosReceipt(_ identifier: String, jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws {
        guard !identifier.isEmpty else { throw BatchCaptionQueueError.ambiguousDelivery }
        let directory = try itemDirectory(jobID: jobID, itemID: itemID, revisionID: revisionID)
        try Data(identifier.utf8).write(to: directory.appendingPathComponent("photos-receipt.txt"), options: .atomic)
    }

    func photosReceipt(jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> String? {
        let url = try itemDirectory(jobID: jobID, itemID: itemID, revisionID: revisionID).appendingPathComponent("photos-receipt.txt")
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try String(contentsOf: url, encoding: .utf8)
    }

    func writeSRT(_ content: String, jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> BatchCaptionQueueFileProof {
        let url = try srtURL(jobID: jobID, itemID: itemID, revisionID: revisionID)
        try Data(content.utf8).write(to: url, options: .atomic)
        return try Self.proof(at: url)
    }

    func retainMovie(from source: URL, jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> BatchCaptionQueueFileProof {
        let destination = try movieURL(jobID: jobID, itemID: itemID, revisionID: revisionID)
        try BatchCaptionQueueArtifactFiles.replaceOwnedFile(from: source, at: destination, fileManager: fileManager)
        return try Self.proof(at: destination)
    }

    func validates(_ proof: BatchCaptionQueueFileProof?, at url: URL) -> Bool {
        guard let proof, let actual = try? Self.proof(at: url) else { return false }
        return proof == actual
    }

    func deliverFile(from source: URL, to destination: URL, proof: BatchCaptionQueueFileProof,
                     replacing previousProof: BatchCaptionQueueFileProof? = nil) throws {
        try BatchCaptionQueueArtifactFiles.deliverFile(from: source, to: destination, proof: proof,
            replacing: previousProof, fileManager: fileManager)
    }

    nonisolated static func proof(at url: URL) throws -> BatchCaptionQueueFileProof {
        try BatchCaptionQueueArtifactFiles.proof(at: url)
    }

    nonisolated private func jobDirectory(_ id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }
}
