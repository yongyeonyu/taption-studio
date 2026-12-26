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

    /// Waits before re-reading a file whose stamp moved only in its
    /// status-change time (CAP1126S01).
    static let changeTimeRetryDelays: [TimeInterval] = [0.05, 0.1]

    /// Checks both the opened descriptor and path, so a rename/replacement or
    /// in-place write cannot publish a mixed-generation proof.
    ///
    /// iOS re-applies data protection to the files of a renamed folder a few
    /// ms later and bumps only their ctime (CAP1126S01: every `.finalier`
    /// publish). A ctime-only move is re-read after a short wait, at most
    /// `changeTimeRetryDelays.count` times; any other change, or one that
    /// persists, still throws `sourceChanged`.
    public static func proof(at url: URL, chunkSize: Int = 65_536,
                             checkCancellation: () throws -> Void = { try Task.checkCancellation() }) throws -> TaptionFileProof {
        try proof(at: url, chunkSize: chunkSize, checkCancellation: checkCancellation,
                  retryDelays: changeTimeRetryDelays)
    }

    /// `betweenFinalStamps` is a test seam: it runs after the descriptor stamp
    /// and before the path stamp of the final check.
    static func proof(at url: URL, chunkSize: Int, checkCancellation: () throws -> Void,
                      retryDelays: [TimeInterval],
                      betweenFinalStamps: () -> Void = {}) throws -> TaptionFileProof {
        guard chunkSize > 0, chunkSize <= 4 * 1_024 * 1_024 else {
            throw TaptionFileIntegrityError.invalidChunkSize
        }
        var attempt = 0
        while true {
            if let proof = try singleProof(at: url, chunkSize: chunkSize, checkCancellation: checkCancellation,
                                            betweenFinalStamps: betweenFinalStamps) {
                return proof
            }
            guard attempt < retryDelays.count else { throw TaptionFileIntegrityError.sourceChanged }
            Thread.sleep(forTimeInterval: retryDelays[attempt])
            attempt += 1
        }
    }

    /// `nil` when only the status-change time moved during the read.
    private static func singleProof(at url: URL, chunkSize: Int, checkCancellation: () throws -> Void,
                                    betweenFinalStamps: () -> Void) throws -> TaptionFileProof? {
        try checkCancellation()
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let initial = try TaptionFileChangeStamp.read(descriptor: handle.fileDescriptor)
        let opened = try TaptionFileChangeStamp.read(at: url)
        guard opened == initial else {
            if opened.differsOnlyInChangeTime(from: initial) { return nil }
            throw TaptionFileIntegrityError.sourceChanged
        }
        var digest = SHA256()
        var count: Int64 = 0
        while true {
            try checkCancellation()
            guard let data = try handle.read(upToCount: chunkSize), !data.isEmpty else { break }
            // A growing file must not keep the proof reader alive indefinitely.
            guard Int64(data.count) <= initial.byteCount - count else {
                throw TaptionFileIntegrityError.sourceChanged
            }
            digest.update(data: data)
            count += Int64(data.count)
        }
        try checkCancellation()
        guard count == initial.byteCount else { throw TaptionFileIntegrityError.sourceChanged }
        let viaDescriptor = try TaptionFileChangeStamp.read(descriptor: handle.fileDescriptor)
        betweenFinalStamps()
        let viaPath = try TaptionFileChangeStamp.read(at: url)
        guard viaDescriptor == initial, viaPath == initial else {
            // The ctime can move between the two reads, so either stamp may
            // still equal `initial` (CAP1126S01 residual 3/300 on iPad).
            func sameOrChangeTimeOnly(_ stamp: TaptionFileChangeStamp) -> Bool {
                stamp == initial || stamp.differsOnlyInChangeTime(from: initial)
            }
            if sameOrChangeTimeOnly(viaDescriptor), sameOrChangeTimeOnly(viaPath) { return nil }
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
        var stamp = before
        var attempt = 0
        while true {
            let proof = try TaptionFileIntegrity.proof(at: url)
            let after = try TaptionFileChangeStamp.read(at: url)
            if stamp == after {
                entries[key] = .init(stamp: after, proof: proof)
                return proof
            }
            // Same ctime-only allowance as the proof itself (CAP1126S01).
            guard after.differsOnlyInChangeTime(from: stamp),
                  attempt < TaptionFileIntegrity.changeTimeRetryDelays.count else {
                throw TaptionFileIntegrityError.sourceChanged
            }
            Thread.sleep(forTimeInterval: TaptionFileIntegrity.changeTimeRetryDelays[attempt])
            attempt += 1
            stamp = try TaptionFileChangeStamp.read(at: url)
        }
    }
}
