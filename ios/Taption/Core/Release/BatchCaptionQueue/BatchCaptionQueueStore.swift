import CryptoKit
import Foundation

actor BatchCaptionQueueStore {
    let rootURL: URL
    private let fileManager: FileManager

    private struct ProjectDeletion: Codable {
        var groupDeleted = false
        var childEditGenerations: [String: Int] = [:]
    }

    private func projectDeletion(for id: UUID) throws -> ProjectDeletion {
        let url = jobDirectory(id).appendingPathComponent("project-deletion.json")
        guard fileManager.fileExists(atPath: url.path) else { return ProjectDeletion() }
        return try JSONDecoder().decode(ProjectDeletion.self, from: Data(contentsOf: url))
    }

    private func saveProjectDeletion(_ deletion: ProjectDeletion, for id: UUID) throws {
        let directory = jobDirectory(id)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(deletion).write(to: directory.appendingPathComponent("project-deletion.json"), options: .atomic)
    }

    func isCollectionProjectDeleted(for id: UUID) throws -> Bool {
        try projectDeletion(for: id).groupDeleted
    }

    private func retainingUndeletedProjects(in job: BatchCaptionQueueJob) throws -> BatchCaptionQueueJob {
        let deletion = try projectDeletion(for: job.id)
        guard !deletion.groupDeleted else { throw CancellationError() }
        func retained(_ item: BatchCaptionQueueItem) -> BatchCaptionQueueItem {
            guard let deletedGeneration = deletion.childEditGenerations[item.id.uuidString],
                  (item.editGeneration ?? 0) <= deletedGeneration else { return item }
            var result = item
            result.hasUserEdits = false
            result.lastUserEditAt = nil
            return result
        }
        var result = job
        result.items = job.items.map(retained)
        result.archivedItems = job.archivedItems?.map(retained)
        return result
    }

    /// Serialized with checkpoint publication. A durable marker prevents a
    /// canceled worker's late snapshot or a cold restore from recreating data.
    func deleteCollectionProject(at manifest: URL, expectedID: UUID, childID: UUID?) throws -> BatchCaptionQueueJob? {
        let folder = manifest.deletingLastPathComponent()
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let document = try BatchCaptionCollectionStore.deletionDocument(at: manifest, expectedID: expectedID)
        let sources = BatchCaptionCollectionStore.sourceURLs(in: document.queue)
        var deletion = try projectDeletion(for: expectedID)
        if let childID {
            guard let item = document.queue.allItems.first(where: { $0.id == childID }) else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
            deletion.childEditGenerations[childID.uuidString] = max(
                deletion.childEditGenerations[childID.uuidString] ?? 0, item.editGeneration ?? 0)
            try saveProjectDeletion(deletion, for: expectedID)
            let edits = try BatchCaptionCollectionStore.contained("children/\(childID.uuidString)/edits", in: folder)
            try BatchCaptionCollectionStore.deleteNativeProjects(in: edits, preserving: sources)
            let internalEdits = jobDirectory(expectedID).appendingPathComponent("editing").appendingPathComponent(childID.uuidString)
            try BatchCaptionCollectionStore.deleteNativeProjects(in: internalEdits, preserving: sources)
            let updated = try retainingUndeletedProjects(in: document.queue)
            try save(updated)
            return updated
        }
        // Validate each child root before any mutation; never delete the user's
        // selected parent directory as a whole, which may contain source media.
        let childRoots = try document.queue.allItems.map {
            try BatchCaptionCollectionStore.contained("children/\($0.id.uuidString)", in: folder)
        }
        deletion.groupDeleted = true
        try saveProjectDeletion(deletion, for: expectedID)
        for root in childRoots { try BatchCaptionCollectionStore.deleteNativeProjects(in: root, preserving: sources) }
        for name in ["items", "editing"] {
            try BatchCaptionCollectionStore.deleteNativeProjects(in: jobDirectory(expectedID).appendingPathComponent(name), preserving: sources)
        }
        try fileManager.removeItem(at: manifest)
        if try fileManager.contentsOfDirectory(atPath: folder.path).isEmpty { try fileManager.removeItem(at: folder) }
        return nil
    }

    init(rootURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.rootURL = rootURL ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BatchCaptionQueue", isDirectory: true)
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

    func save(_ job: BatchCaptionQueueJob) throws {
        let job = try retainingUndeletedProjects(in: job)
        guard job.schema == BatchCaptionQueueJob.schemaVersion,
              Set(job.allItems.map(\.id)).count == job.allItems.count,
              (job.archivedItems ?? []).allSatisfy({ $0.phase.isSuccessful }) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let directory = jobDirectory(job.id)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try BatchCaptionCollectionStore.publish(job, queueRoot: rootURL)
        try encoder.encode(job).write(to: directory.appendingPathComponent("queue.json"), options: .atomic)
        try Data(job.id.uuidString.utf8).write(to: rootURL.appendingPathComponent("current.txt"), options: .atomic)
    }

    func restore() throws -> BatchCaptionQueueJob? {
        let current = rootURL.appendingPathComponent("current.txt")
        guard fileManager.fileExists(atPath: current.path) else { return nil }
        let identity = try String(contentsOf: current, encoding: .utf8)
        guard let id = UUID(uuidString: identity) else { throw BatchCaptionQueueError.invalidSnapshot }
        guard try !projectDeletion(for: id).groupDeleted else { return nil }
        var job = try JSONDecoder().decode(BatchCaptionQueueJob.self,
            from: Data(contentsOf: jobDirectory(id).appendingPathComponent("queue.json")))
        guard job.schema == BatchCaptionQueueJob.schemaVersion, job.id == id,
              Set(job.allItems.map(\.id)).count == job.allItems.count,
              (job.archivedItems ?? []).allSatisfy({ $0.phase.isSuccessful }) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        if try isPanelDismissed(for: id) {
            job.phase = .stopped
        } else if job.phase == .running {
            job.phase = .paused
        }
        // Automatic foreground recovery belongs to the same live process.
        // A restored queue always waits for the user's explicit Resume.
        job.resumeOnForeground = false
        for index in job.items.indices {
            if job.items[index].phase.isInFlight { job.items[index].phase = .paused }
        }
        return try retainingUndeletedProjects(in: job)
    }

    func itemDirectory(jobID: UUID, itemID: UUID, revisionID: UUID? = nil) throws -> URL {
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
        try itemDirectory(jobID: jobID, itemID: itemID, revisionID: revisionID).appendingPathComponent("project.fcpxml")
    }

    /// A completed item's checkpoint is immutable to the foreground editor.
    /// Publish a complete editable copy once, then preserve subsequent edits.
    func editableProjectURL(jobID: UUID, item: BatchCaptionQueueItem) throws -> URL {
        guard item.canOpen,
              try validatesProject(item.projectProofs, jobID: jobID, itemID: item.id, revisionID: item.artifactRevisionID),
              let proofs = item.projectProofs else { throw BatchCaptionQueueError.invalidSnapshot }
        let destination = BatchCaptionCollectionStore.internalEditingDirectory(jobID: jobID, item: item, queueRoot: rootURL)
        let result = destination.appendingPathComponent("project.fcpxml")
        if fileManager.fileExists(atPath: result.path) { return result }
        try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".staging-" + UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        let original = try projectURL(jobID: jobID, itemID: item.id, revisionID: item.artifactRevisionID)
        try fileManager.copyItem(at: original, to: staging.appendingPathComponent("project.fcpxml"))
        try fileManager.copyItem(at: TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: original),
            to: staging.appendingPathComponent("project.assets", isDirectory: true))
        for (relative, proof) in proofs {
            if relative.hasPrefix("project.assets/"),
               BatchCaptionQueueProjectProofs.isAtomicWaveformStagingAsset(URL(fileURLWithPath: relative).lastPathComponent) { continue }
            guard validates(proof, at: staging.appendingPathComponent(relative)) else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
        }
        // An interrupted copy is never opened. Leave its staging evidence intact.
        try fileManager.moveItem(at: staging, to: destination)
        return result
    }

    func editableProjectURL(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) throws -> URL {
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
        return try retainingUndeletedProjects(in: BatchCaptionCollectionStore.restore(from: url, queueRoot: rootURL))
    }

    func recordUserEdit(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem, project: URL) throws -> Date {
        try BatchCaptionCollectionStore.recordUserEdit(job: job, item: item, project: project)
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
        let target = jobDirectory(jobID).appendingPathComponent("cut-inputs/\(UUID().uuidString)/\(itemID.uuidString)")
        try BatchCaptionCollectionStore.copyNativeProject(from: project, to: target, proofs: proofs)
        return target.appendingPathComponent("project.fcpxml")
    }

    func reanalysisInputURL(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem) throws -> URL {
        if let folder = job.collectionFolder {
            let directory = try folder.resolve()
            let accessed = directory.startAccessingSecurityScopedResource()
            defer { if accessed { directory.stopAccessingSecurityScopedResource() } }
            let target = try BatchCaptionCollectionStore.contained(
                "children/\(item.id.uuidString)/inputs/\(UUID().uuidString)/project.fcpxml", in: directory)
            try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            return target
        }
        return try projectURL(jobID: job.id, itemID: item.id, revisionID: UUID())
    }

    func captureReanalysisProofs(at url: URL) throws -> [String: BatchCaptionQueueFileProof] {
        try BatchCaptionQueueProjectProofs.capture(at: url, fileManager: fileManager)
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
        try Self.replaceOwnedFile(from: source, at: destination, fileManager: fileManager)
        return try Self.proof(at: destination)
    }

    func validates(_ proof: BatchCaptionQueueFileProof?, at url: URL) -> Bool {
        guard let proof, let actual = try? Self.proof(at: url) else { return false }
        return proof == actual
    }

    /// A changed configuration may replace only verified bytes from this item's
    /// prior delivery. Same-name unrelated or externally edited files stay intact.
    func deliverFile(from source: URL, to destination: URL, proof: BatchCaptionQueueFileProof,
                     replacing previousProof: BatchCaptionQueueFileProof? = nil) throws {
        guard try Self.proof(at: source) == proof else { throw BatchCaptionQueueError.invalidSnapshot }
        var coordinationError: NSError?
        var operationError: Error?
        NSFileCoordinator().coordinate(writingItemAt: destination, options: [], error: &coordinationError) { coordinated in
            do {
                if fileManager.fileExists(atPath: coordinated.path) {
                    let existing = try Self.proof(at: coordinated)
                    if existing == proof { return }
                    guard let previousProof, existing == previousProof else { throw BatchCaptionQueueError.outputCollision }
                    try Self.replaceOwnedFile(from: source, at: coordinated, fileManager: fileManager, expectedProof: proof)
                    return
                }
                let staging = coordinated.deletingLastPathComponent()
                    .appendingPathComponent(".taption-queue-\(UUID().uuidString).partial")
                defer { try? fileManager.removeItem(at: staging) }
                try fileManager.copyItem(at: source, to: staging)
                guard try Self.proof(at: staging) == proof else { throw BatchCaptionQueueError.invalidSnapshot }
                try fileManager.moveItem(at: staging, to: coordinated)
            } catch { operationError = error }
        }
        if let error = operationError ?? coordinationError { throw error }
    }

    nonisolated static func proof(at url: URL) throws -> BatchCaptionQueueFileProof {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var byteCount: Int64 = 0
        while let bytes = try handle.read(upToCount: 65_536), !bytes.isEmpty {
            hasher.update(data: bytes)
            byteCount += Int64(bytes.count)
        }
        return BatchCaptionQueueFileProof(byteCount: byteCount,
            sha256: hasher.finalize().map { String(format: "%02x", $0) }.joined())
    }

    nonisolated private static func replaceOwnedFile(from source: URL, at destination: URL, fileManager: FileManager,
                                                   expectedProof: BatchCaptionQueueFileProof? = nil) throws {
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).partial")
        defer { try? fileManager.removeItem(at: staging) }
        try fileManager.copyItem(at: source, to: staging)
        if let expectedProof, try Self.proof(at: staging) != expectedProof {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staging)
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
    }

    nonisolated private func jobDirectory(_ id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }
}
