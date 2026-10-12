import CryptoKit
import Foundation

/// Verified artifact bytes. Mutations remain serialized by the queue actor.
nonisolated enum BatchCaptionQueueArtifactFiles {
    /// A changed configuration may replace only verified bytes from this item's
    /// prior delivery. Same-name unrelated or externally edited files stay intact.
    static func deliverFile(from source: URL, to destination: URL, proof: BatchCaptionQueueFileProof,
                     replacing previousProof: BatchCaptionQueueFileProof? = nil, fileManager: FileManager) throws {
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
                try Task.checkCancellation()
                try fileManager.moveItem(at: staging, to: coordinated)
            } catch { operationError = error }
        }
        if let error = operationError ?? coordinationError { throw error }
    }

    static func proof(at url: URL) throws -> BatchCaptionQueueFileProof {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var byteCount: Int64 = 0
        while true {
            try Task.checkCancellation()
            guard let bytes = try handle.read(upToCount: 65_536), !bytes.isEmpty else { break }
            hasher.update(data: bytes)
            byteCount += Int64(bytes.count)
        }
        return BatchCaptionQueueFileProof(byteCount: byteCount,
            sha256: hasher.finalize().map { String(format: "%02x", $0) }.joined())
    }

    static func replaceOwnedFile(from source: URL, at destination: URL, fileManager: FileManager,
                                                   expectedProof: BatchCaptionQueueFileProof? = nil) throws {
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).partial")
        defer { try? fileManager.removeItem(at: staging) }
        try fileManager.copyItem(at: source, to: staging)
        if let expectedProof, try Self.proof(at: staging) != expectedProof {
            throw BatchCaptionQueueError.invalidSnapshot
        }
        try Task.checkCancellation()
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staging)
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
    }

}
