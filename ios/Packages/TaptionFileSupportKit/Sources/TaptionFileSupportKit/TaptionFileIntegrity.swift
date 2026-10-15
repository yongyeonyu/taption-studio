import CryptoKit
import Foundation

/// Existing queue receipt keys remain byteCount and sha256.
public struct TaptionFileProof: Codable, Equatable, Sendable {
    public let byteCount: Int64
    public let sha256: String

    public init(byteCount: Int64, sha256: String) {
        self.byteCount = byteCount
        self.sha256 = sha256
    }
}

public enum TaptionFileIntegrityError: Error, Equatable {
    case sourceChanged
    case invalidChunkSize
}

public enum TaptionFileIntegrity {
    public static func proof(of data: Data) -> TaptionFileProof {
        .init(byteCount: Int64(data.count), sha256: hex(SHA256.hash(data: data)))
    }

    /// Checks both the opened descriptor and path, so a rename/replacement or
    /// in-place write cannot publish a mixed-generation proof.
    public static func proof(at url: URL, chunkSize: Int = 65_536,
                             checkCancellation: () throws -> Void = { try Task.checkCancellation() }) throws -> TaptionFileProof {
        guard chunkSize > 0, chunkSize <= 4 * 1_024 * 1_024 else {
            throw TaptionFileIntegrityError.invalidChunkSize
        }
        try checkCancellation()
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let initial = try TaptionFileChangeStamp.read(descriptor: handle.fileDescriptor)
        guard try TaptionFileChangeStamp.read(at: url) == initial else {
            throw TaptionFileIntegrityError.sourceChanged
        }
        var digest = SHA256()
        var count: Int64 = 0
        while true {
            try checkCancellation()
            guard let data = try handle.read(upToCount: chunkSize), !data.isEmpty else { break }
            digest.update(data: data)
            count += Int64(data.count)
        }
        try checkCancellation()
        guard count == initial.byteCount,
              try TaptionFileChangeStamp.read(descriptor: handle.fileDescriptor) == initial,
              try TaptionFileChangeStamp.read(at: url) == initial else {
            throw TaptionFileIntegrityError.sourceChanged
        }
        return .init(byteCount: count, sha256: hex(digest.finalize()))
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// A run-scoped memo; source identity is checked on every lookup, and callers
/// still own cancellation, security-scoped access and the memo's lifetime.
public struct TaptionFileProofMemo: Sendable {
    private struct Entry: Sendable {
        let stamp: TaptionFileChangeStamp
        let proof: TaptionFileProof
    }
    private var entries: [String: Entry] = [:]
    public private(set) var hitCount = 0
    public init() {}

    public mutating func proof(at url: URL) throws -> TaptionFileProof {
        try Task.checkCancellation()
        let key = url.resolvingSymlinksInPath().standardizedFileURL.path
        let before = try TaptionFileChangeStamp.read(at: url)
        if let entry = entries[key], entry.stamp == before {
            hitCount += 1
            return entry.proof
        }
        entries.removeValue(forKey: key)
        let proof = try TaptionFileIntegrity.proof(at: url)
        let after = try TaptionFileChangeStamp.read(at: url)
        guard before == after else { throw TaptionFileIntegrityError.sourceChanged }
        entries[key] = .init(stamp: after, proof: proof)
        return proof
    }
}
