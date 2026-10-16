import Foundation
import Synchronization
import TaptionFinalierPackageIO

struct InjectedCrash: Error, Equatable {}

private enum Decision { case proceed, crashNow, failNow(POSIXErrorCode), dead, crashAfter }

enum FileOp: String, Sendable {
    case attributes, createDirectory, contents, readFile, readBytes, hashFile
    case writeFile, copyFile, synchronize, moveItem, removeItem, setModificationDate, markExcluded
}

/// Wraps the real file system. Counts every throwing operation so tests can
/// kill the "process" before/after any step, fail one operation with a chosen
/// error (ENOSPC, EIO), override capacity and report items as not downloaded.
final class FaultFileSystem: FinalierPackageFileSystem, @unchecked Sendable {
    enum Plan: Sendable {
        case none
        case crashBefore(Int)
        case crashAfter(Int)
        /// Fail the n-th (1-based) occurrence of `op` once, then behave normally.
        case fail(op: FileOp, occurrence: Int, errno: POSIXErrorCode)
    }

    struct State {
        var count = 0
        var perOp: [FileOp: Int] = [:]
        var crashed = false
        var commitDone = false
        var log: [String] = []
    }

    let real = FinalierLocalFileSystem()
    private let state = Mutex(State())
    private let overrides = Mutex<(capacity: Int64?, notDownloaded: Set<String>)>((nil, []))
    let plan: Plan

    init(plan: Plan = .none) { self.plan = plan }

    var operationCount: Int { state.withLock { $0.count } }
    var crashed: Bool { state.withLock { $0.crashed } }
    var commitDone: Bool { state.withLock { $0.commitDone } }
    var log: [String] { state.withLock { $0.log } }
    func occurrences(_ op: FileOp) -> Int { state.withLock { $0.perOp[op] ?? 0 } }

    func setCapacity(_ value: Int64?) { overrides.withLock { $0.capacity = value } }
    func setNotDownloaded(suffixes: Set<String>) { overrides.withLock { $0.notDownloaded = suffixes } }

    private func run<T>(_ op: FileOp, _ detail: String, _ body: () throws -> T) throws -> T {
        let decision: Decision = state.withLock { state in
            if state.crashed { return .dead }
            state.count += 1
            state.perOp[op, default: 0] += 1
            state.log.append("\(op.rawValue) \(detail)")
            switch plan {
            case .crashBefore(let n) where n == state.count:
                state.crashed = true
                return .crashNow
            case .crashAfter(let n) where n == state.count:
                return .crashAfter
            case .fail(let target, let occurrence, let code)
                where target == op && state.perOp[op] == occurrence:
                return .failNow(code)
            default:
                return .proceed
            }
        }
        switch decision {
        case .dead, .crashNow: throw InjectedCrash()
        case .failNow(let code): throw POSIXError(code)
        case .proceed, .crashAfter: break
        }
        let value = try body()
        if case .crashAfter = decision {
            state.withLock { $0.crashed = true }
            throw InjectedCrash()
        }
        return value
    }

    func itemExists(at url: URL) -> Bool { real.itemExists(at: url) }

    func attributes(at url: URL) throws -> FinalierFileAttributes {
        try run(.attributes, url.lastPathComponent) { try real.attributes(at: url) }
    }

    func availability(at url: URL) -> FinalierFileAvailability {
        let blocked = overrides.withLock { $0.notDownloaded }
        if blocked.contains(where: { url.path.hasSuffix($0) }) { return .notDownloaded }
        return real.availability(at: url)
    }

    func availableCapacity(at url: URL) -> Int64? {
        overrides.withLock { $0.capacity } ?? real.availableCapacity(at: url)
    }

    func createDirectory(at url: URL) throws {
        try run(.createDirectory, url.lastPathComponent) { try real.createDirectory(at: url) }
    }

    func contentsOfDirectory(at url: URL) throws -> [String] {
        try run(.contents, url.lastPathComponent) { try real.contentsOfDirectory(at: url) }
    }

    func readFile(at url: URL) throws -> Data {
        try run(.readFile, url.lastPathComponent) { try real.readFile(at: url) }
    }

    func readBytes(at url: URL, offset: Int64, length: Int) throws -> Data {
        try run(.readBytes, url.lastPathComponent) { try real.readBytes(at: url, offset: offset, length: length) }
    }

    func hashFile(at url: URL, isCancelled: @Sendable () -> Bool) throws -> (sha256: String, byteSize: Int64) {
        try run(.hashFile, url.lastPathComponent) { try real.hashFile(at: url, isCancelled: isCancelled) }
    }

    func writeFile(_ data: Data, to url: URL) throws {
        try run(.writeFile, url.lastPathComponent) { try real.writeFile(data, to: url) }
    }

    func copyFile(from source: URL, to destination: URL, isCancelled: @Sendable () -> Bool) throws {
        try run(.copyFile, destination.lastPathComponent) {
            try real.copyFile(from: source, to: destination, isCancelled: isCancelled)
        }
    }

    func synchronize(at url: URL) throws {
        try run(.synchronize, url.lastPathComponent) { try real.synchronize(at: url) }
    }

    func moveItem(at source: URL, to destination: URL) throws {
        let isCommit = destination.deletingLastPathComponent().lastPathComponent == "Generations"
        try run(.moveItem, "\(source.lastPathComponent) -> \(destination.lastPathComponent)") {
            try real.moveItem(at: source, to: destination)
            if isCommit { state.withLock { $0.commitDone = true } }
        }
    }

    func removeItem(at url: URL) throws {
        try run(.removeItem, url.lastPathComponent) { try real.removeItem(at: url) }
    }

    func setModificationDate(_ date: Date, at url: URL) throws {
        try run(.setModificationDate, url.lastPathComponent) { try real.setModificationDate(date, at: url) }
    }

    func markExcludedFromSync(at url: URL) throws {
        try run(.markExcluded, url.lastPathComponent) { try real.markExcludedFromSync(at: url) }
    }

    func isExcludedFromSync(at url: URL) -> Bool { real.isExcludedFromSync(at: url) }
}
