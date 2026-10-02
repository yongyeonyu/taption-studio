import CryptoKit
import Foundation

actor BatchCaptionQueueStore {
    let rootURL: URL
    private let fileManager: FileManager

    init(rootURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.rootURL = rootURL ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BatchCaptionQueue", isDirectory: true)
    }

    func save(_ job: BatchCaptionQueueJob) throws {
        guard job.schema == BatchCaptionQueueJob.schemaVersion,
              Set(job.allItems.map(\.id)).count == job.allItems.count,
              (job.archivedItems ?? []).allSatisfy({ $0.phase.isSuccessful }) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        let directory = jobDirectory(job.id)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(job).write(to: directory.appendingPathComponent("queue.json"), options: .atomic)
        try Data(job.id.uuidString.utf8).write(to: rootURL.appendingPathComponent("current.txt"), options: .atomic)
    }

    func restore() throws -> BatchCaptionQueueJob? {
        let current = rootURL.appendingPathComponent("current.txt")
        guard fileManager.fileExists(atPath: current.path) else { return nil }
        let identity = try String(contentsOf: current, encoding: .utf8)
        guard let id = UUID(uuidString: identity) else { throw BatchCaptionQueueError.invalidSnapshot }
        var job = try JSONDecoder().decode(BatchCaptionQueueJob.self,
            from: Data(contentsOf: jobDirectory(id).appendingPathComponent("queue.json")))
        guard job.schema == BatchCaptionQueueJob.schemaVersion, job.id == id,
              Set(job.allItems.map(\.id)).count == job.allItems.count,
              (job.archivedItems ?? []).allSatisfy({ $0.phase.isSuccessful }) else {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        if job.phase == .running {
            job.phase = .paused
        }
        // Automatic foreground recovery belongs to the same live process.
        // A restored queue always waits for the user's explicit Resume.
        job.resumeOnForeground = false
        for index in job.items.indices {
            if job.items[index].phase.isInFlight { job.items[index].phase = .paused }
        }
        return job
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
        let editingRoot = jobDirectory(jobID).appendingPathComponent("editing", isDirectory: true)
        let destination = editingRoot.appendingPathComponent(item.id.uuidString, isDirectory: true)
        let result = destination.appendingPathComponent("project.fcpxml")
        if fileManager.fileExists(atPath: result.path) { return result }
        try fileManager.createDirectory(at: editingRoot, withIntermediateDirectories: true)
        let staging = editingRoot.appendingPathComponent(".staging-" + UUID().uuidString, isDirectory: true)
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

    private func jobDirectory(_ id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }
}
