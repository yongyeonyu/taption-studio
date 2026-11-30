import CryptoKit
import Foundation
import Testing
@testable import TaptionFileSupportKit

// PKGPRP1130: seeded property tests for the pure and file-backed rules of
// TaptionFileSupportKit. Every property runs `PropertyRun.caseCount` seeded
// cases (default 1,000; `PKGPRP1130_CASES` overrides) and reports the first
// failures with their seed. File-backed properties use a fresh scratch folder.

/// SplitMix64. Deterministic for a given seed on every platform.
struct PropertySeededGenerator: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum PropertyRun {
    static var caseCount: Int {
        if let raw = ProcessInfo.processInfo.environment["PKGPRP1130_CASES"], let value = Int(raw), value > 0 {
            return value
        }
        return 1_000
    }

    static func forEachSeed(base: UInt64, count: Int = caseCount, _ body: (inout PropertySeededGenerator, UInt64) throws -> String?) rethrows -> [String] {
        var failures: [String] = []
        for index in 0..<count {
            let seed = base &+ UInt64(index)
            var rng = PropertySeededGenerator(seed: seed)
            if let failure = try body(&rng, seed) {
                failures.append("seed=\(seed): \(failure)")
                if failures.count >= 5 { break }
            }
        }
        return failures
    }
}

private struct Scratch {
    let root: URL
    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("pkgprp1130-fsk-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    func cleanup() { try? FileManager.default.removeItem(at: root) }
}

private func randomData(_ count: Int, using rng: inout PropertySeededGenerator) -> Data {
    var data = Data(count: count)
    for index in 0..<count { data[index] = UInt8.random(in: 0...255, using: &rng) }
    return data
}

private func hex(_ digest: SHA256.Digest) -> String { digest.map { String(format: "%02x", $0) }.joined() }

// MARK: - TaptionFileIntegrity

@Suite("PKGPRP1130 TaptionFileIntegrity")
struct TaptionFileIntegrityPropertyTests {
    /// Random search: for random bytes (0...70 KB) and random chunk sizes
    /// (1 byte to 4 MiB), the streaming proof equals the one-shot proof of the
    /// same bytes and an independent CryptoKit digest; the memo returns the
    /// same proof and hits on the second read of an unchanged file.
    @Test func streamingProofMatchesWholeDataProofForAnyChunkSize() throws {
        let scratch = try Scratch(); defer { scratch.cleanup() }
        let failures = try PropertyRun.forEachSeed(base: 0x5150_0200, count: max(1, PropertyRun.caseCount / 4)) { rng, seed in
            let data = randomData(Int.random(in: 0...70_000, using: &rng), using: &rng)
            let url = scratch.root.appendingPathComponent("f-\(seed)")
            try data.write(to: url)
            let chunk = [1, 2, 3, 7, 64, 1_024, 65_536, 4 * 1_024 * 1_024, Int.random(in: 1...200_000, using: &rng)].randomElement(using: &rng)!
            let streamed = try TaptionFileIntegrity.proof(at: url, chunkSize: chunk)
            let whole = TaptionFileIntegrity.proof(of: data)
            guard streamed == whole else { return "chunk=\(chunk) bytes=\(data.count) streamed=\(streamed) whole=\(whole)" }
            guard whole.sha256 == hex(SHA256.hash(data: data)), whole.byteCount == Int64(data.count) else { return "whole proof differs from CryptoKit" }
            var memo = TaptionFileProofMemo()
            let first = try memo.proof(at: url)
            let second = try memo.proof(at: url)
            guard first == whole, second == whole, memo.hitCount == 1 else { return "memo first=\(first) second=\(second) hits=\(memo.hitCount)" }
            try FileManager.default.removeItem(at: url)
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    /// Random search (BLB1125H02 / CAP1126S01 rule): after a sequence of
    /// random rewrites of one file (same size with different bytes, different
    /// size, identical bytes rewritten, untouched), the memo never returns a
    /// stale proof: every answer equals the proof of the bytes on disk.
    @Test func memoNeverReturnsAStaleProofAcrossRewrites() throws {
        let scratch = try Scratch(); defer { scratch.cleanup() }
        let failures = try PropertyRun.forEachSeed(base: 0x5150_0201, count: max(1, PropertyRun.caseCount / 4)) { rng, seed in
            let url = scratch.root.appendingPathComponent("m-\(seed)")
            var data = randomData(Int.random(in: 1...4_000, using: &rng), using: &rng)
            try data.write(to: url)
            var memo = TaptionFileProofMemo()
            for step in 0..<Int.random(in: 2...8, using: &rng) {
                switch Int.random(in: 0..<4, using: &rng) {
                case 0:
                    // Same size, different bytes, in place.
                    let index = Int.random(in: 0..<data.count, using: &rng)
                    data[index] ^= UInt8.random(in: 1...255, using: &rng)
                    let handle = try FileHandle(forWritingTo: url)
                    try handle.seek(toOffset: UInt64(index))
                    try handle.write(contentsOf: data[index..<(index + 1)])
                    try handle.close()
                case 1:
                    data = randomData(Int.random(in: 1...4_000, using: &rng), using: &rng)
                    try data.write(to: url)
                case 2:
                    try data.write(to: url)
                default:
                    break
                }
                let proof = try memo.proof(at: url)
                let expected = TaptionFileIntegrity.proof(of: data)
                if proof != expected { return "step \(step) memo=\(proof) disk=\(expected)" }
            }
            try FileManager.default.removeItem(at: url)
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - TaptionContainedPath

@Suite("PKGPRP1130 TaptionContainedPath")
struct TaptionContainedPathPropertyTests {
    private static let safeParts = ["a", "b-1", "Ünï", "한글", "x.y", "deep", "..a", "a.."]
    private static let unsafeParts = ["", ".", "..", "a/b", "\\", ":", "%", "c:d", "\0", "/"]

    /// Random search: for random relative paths of 1...5 components drawn
    /// from safe and unsafe pieces, with a symlink inside the root that points
    /// outside it, `resolve` either throws or returns a URL strictly inside the
    /// resolved root; a path through the escaping symlink always throws; a path
    /// that the documented rule accepts (non-empty components, no `.`/`..`/NUL,
    /// and for portable syntax no `\`, `:` or `%`) never throws.
    /// (MRMANI1126 rule: a missing leaf must not change the containment verdict.)
    @Test func resolvedPathsNeverEscapeTheRoot() throws {
        let scratch = try Scratch(); defer { scratch.cleanup() }
        let outside = scratch.root.appendingPathComponent("outside", isDirectory: true)
        let root = scratch.root.appendingPathComponent("root", isDirectory: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("deep"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("escape"), withDestinationURL: outside)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("inner"), withDestinationURL: root.appendingPathComponent("deep"))
        let resolvedRoot = root.resolvingSymlinksInPath().standardizedFileURL.path
        let failures = PropertyRun.forEachSeed(base: 0x5150_0210) { rng, _ in
            let count = Int.random(in: 1...5, using: &rng)
            var parts: [String] = []
            for _ in 0..<count {
                switch Int.random(in: 0..<6, using: &rng) {
                case 0: parts.append(Self.unsafeParts.randomElement(using: &rng)!)
                case 1: parts.append("escape")
                case 2: parts.append("inner")
                default: parts.append(Self.safeParts.randomElement(using: &rng)!)
                }
            }
            let relative = parts.joined(separator: "/")
            let syntax: TaptionContainedPath.Syntax = Bool.random(using: &rng) ? .portable : .fileSystem
            // The model sees the components the way `resolve` splits them: a piece
            // "a/b" is two safe components, "/" adds an empty one.
            let components = relative.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            let unsafeByRule = components.contains { $0.isEmpty || $0 == "." || $0 == ".." || $0.contains("\0") }
                || (syntax == .portable && (relative.contains("\\") || relative.contains(":") || relative.contains("%")))
            let result = Result { try TaptionContainedPath.resolve(relative, in: root, syntax: syntax) }
            switch result {
            case .success(let url):
                let path = url.standardizedFileURL.path
                guard path.hasPrefix(resolvedRoot + "/"), path != resolvedRoot else { return "\(relative) escaped to \(path)" }
                // Only a leading `escape` component is the symlink; deeper ones are
                // nonexistent leaves under real directories and stay inside the root.
                if components.first == "escape" { return "\(relative) through the escaping symlink resolved to \(path)" }
                if unsafeByRule { return "\(relative) with an unsafe component resolved" }
            case .failure:
                if !unsafeByRule, components.first != "escape" { return "\(relative) (\(syntax)) rule-safe path threw" }
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - TaptionPairedOutputNamePlanner

@Suite("PKGPRP1130 TaptionPairedOutputNamePlanner")
struct TaptionPairedOutputNamePlannerPropertyTests {
    private static let stems = ["Clip", "clip", "영상 01", " spaced ", "a/b\\c", "..", ".", "", "Ünïcode", "x\u{0301}y", "\t\n"]

    /// Random search: the reserved pair is never in the unavailable set
    /// (case- and normalization-insensitively), the two names differ whenever
    /// the extensions or the suffix make them distinguishable, the chosen
    /// ordinal is the smallest free one, reserving again after adding the pair
    /// yields a different pair, and the names carry no path separators.
    /// (Observation, not asserted: a stem such as "..7" is kept and yields a
    /// dot-leading, hidden file name.)
    @Test func reservedNamesAreFreeMinimalAndDistinct() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0220) { rng, _ in
            let stem = Self.stems.randomElement(using: &rng)! + (Bool.random(using: &rng) ? String(Int.random(in: 0...99, using: &rng)) : "")
            let firstExtension = ["srt", "SRT", "mov"].randomElement(using: &rng)!
            let secondExtension = ["mov", "srt", "fcpxml"].randomElement(using: &rng)!
            let suffix = ["", " (captions)", "-sub"].randomElement(using: &rng)!
            // Pre-occupy a random prefix of ordinals so minimality is exercised.
            var unavailable: Set<String> = []
            let probe = TaptionPairedOutputNamePlanner.reserve(
                stem: stem, firstExtension: firstExtension, secondStemSuffix: suffix, secondExtension: secondExtension, unavailable: []
            )
            let cleanStem = String(probe.first.dropLast(firstExtension.count + 1))
            // The planner trims the suffix like a stem (" (captions)" -> "(captions)").
            let cleanSuffix = suffix.trimmingCharacters(in: .whitespacesAndNewlines)
            let occupiedOrdinals = Int.random(in: 0...5, using: &rng)
            for ordinal in 1...max(1, occupiedOrdinals) where ordinal <= occupiedOrdinals {
                let tag = ordinal == 1 ? "" : " (\(ordinal))"
                let name = Bool.random(using: &rng)
                    ? "\(cleanStem)\(tag).\(firstExtension)"
                    : "\(cleanStem)\(cleanSuffix)\(tag).\(secondExtension)"
                unavailable.insert(Bool.random(using: &rng) ? name.uppercased() : name.decomposedStringWithCanonicalMapping)
            }
            let names = TaptionPairedOutputNamePlanner.reserve(
                stem: stem, firstExtension: firstExtension, secondStemSuffix: suffix, secondExtension: secondExtension, unavailable: unavailable
            )
            let normalizedUnavailable = Set(unavailable.map { $0.precomposedStringWithCanonicalMapping.lowercased() })
            for name in [names.first, names.second] {
                if normalizedUnavailable.contains(name.precomposedStringWithCanonicalMapping.lowercased()) { return "\(name) is occupied" }
                if name.contains("/") || name.contains("\\") || name.contains("\0") { return "\(name) contains a separator" }
            }
            if !(suffix.isEmpty && firstExtension.lowercased() == secondExtension.lowercased()), names.first == names.second {
                return "pair collapsed to one name \(names.first)"
            }
            // Minimality: an independent scan finds the first ordinal with both
            // names free; the planner must return exactly that pair.
            var ordinal = 1
            while true {
                let tag = ordinal == 1 ? "" : " (\(ordinal))"
                let a = "\(cleanStem)\(tag).\(firstExtension)"
                let b = "\(cleanStem)\(cleanSuffix)\(tag).\(secondExtension)"
                if !normalizedUnavailable.contains(a.precomposedStringWithCanonicalMapping.lowercased()),
                   !normalizedUnavailable.contains(b.precomposedStringWithCanonicalMapping.lowercased()) {
                    if names.first != a || names.second != b { return "expected (\(a), \(b)) got (\(names.first), \(names.second))" }
                    break
                }
                ordinal += 1
                if ordinal > occupiedOrdinals + 2 { return "model found no free ordinal" }
            }
            let again = TaptionPairedOutputNamePlanner.reserve(
                stem: stem, firstExtension: firstExtension, secondStemSuffix: suffix, secondExtension: secondExtension,
                unavailable: unavailable.union([names.first, names.second])
            )
            if again == names { return "re-reserving after occupying \(names) returned the same pair" }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}

// MARK: - TaptionCheckpointDigest

@Suite("PKGPRP1130 TaptionCheckpointDigest")
struct TaptionCheckpointDigestPropertyTests {
    /// Random search: the digest is independent of dictionary insertion
    /// order, is "pending" exactly when no proof exists, and changes when any
    /// single proof, path, subtitle or movie component changes (no collision
    /// among the mutated siblings of each case).
    @Test func digestIsOrderIndependentAndSensitiveToEveryComponent() {
        let failures = PropertyRun.forEachSeed(base: 0x5150_0230) { rng, _ in
            func proof() -> TaptionFileProof {
                TaptionFileProof(byteCount: Int64.random(in: 0...1_000_000, using: &rng), sha256: hex(SHA256.hash(data: randomData(8, using: &rng))))
            }
            var project: [String: TaptionFileProof] = [:]
            for index in 0..<Int.random(in: 0...6, using: &rng) { project["file\(index).json"] = proof() }
            let subtitle: TaptionFileProof? = Bool.random(using: &rng) ? proof() : nil
            let movie: TaptionFileProof? = Bool.random(using: &rng) ? proof() : nil
            let digest = TaptionCheckpointDigest.collection(project: project, subtitle: subtitle, movie: movie)
            let empty = project.isEmpty && subtitle == nil && movie == nil
            guard (digest == "pending") == empty else { return "pending mismatch: \(digest) empty=\(empty)" }
            // Reinsert in shuffled order.
            var shuffled: [String: TaptionFileProof] = [:]
            for key in project.keys.shuffled(using: &rng) { shuffled[key] = project[key] }
            guard TaptionCheckpointDigest.collection(project: shuffled, subtitle: subtitle, movie: movie) == digest else { return "order changed the digest" }
            guard empty else {
                var variants: Set<String> = [digest]
                for key in project.keys {
                    var mutated = project
                    mutated[key] = proof()
                    variants.insert(TaptionCheckpointDigest.collection(project: mutated, subtitle: subtitle, movie: movie))
                    var renamed = project
                    renamed[key + ".renamed"] = renamed.removeValue(forKey: key)
                    variants.insert(TaptionCheckpointDigest.collection(project: renamed, subtitle: subtitle, movie: movie))
                }
                variants.insert(TaptionCheckpointDigest.collection(project: project, subtitle: proof(), movie: movie))
                variants.insert(TaptionCheckpointDigest.collection(project: project, subtitle: subtitle, movie: proof()))
                let expected = 1 + project.count * 2 + 2
                if variants.count != expected { return "collision: \(variants.count) distinct of \(expected)" }
                return nil
            }
            return nil
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}
