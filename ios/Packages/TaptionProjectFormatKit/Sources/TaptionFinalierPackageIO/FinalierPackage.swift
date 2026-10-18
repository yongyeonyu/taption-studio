import Foundation
import TaptionProjectFormatKit

/// Handle on one `<name>.finalier` directory package. Cheap value; every method
/// is synchronous and throws, so the caller (one actor per project identity)
/// decides isolation and serialization. No method coordinates files.
///
/// Truth model: a generation exists only when its directory was renamed from
/// `.staging/` into `Generations/<seq>-<uuid>/` after full validation. Anything
/// else (staging, partial arrivals, invalid directories) is never read as truth.
public struct FinalierPackage: Sendable {
    public let url: URL
    public let environment: FinalierPackageEnvironment

    public init(url: URL, environment: FinalierPackageEnvironment = .init()) {
        self.url = url
        self.environment = environment
    }

    var fileSystem: any FinalierPackageFileSystem { environment.fileSystem }

    func directory(_ name: String) -> URL { url.appendingPathComponent(name, isDirectory: true) }

    var generationsURL: URL { directory(TaptionFinalierPackageLayout.generationsDirectoryName) }
    var stagingURL: URL { directory(TaptionFinalierPackageLayout.stagingDirectoryName) }
    var quarantineURL: URL { directory(TaptionFinalierPackageLayout.quarantineDirectoryName) }

    public func blobURL(sha256: String) -> URL {
        url.appendingPathComponent(TaptionFinalierPackageLayout.blobRelativePath(sha256: sha256))
    }

    // MARK: Create

    /// Creates a complete package with its first generation. The whole package is
    /// built beside the destination and appears with one rename, so a killed
    /// create never leaves a half-initialised `.finalier`.
    public static func create(
        at destination: URL,
        projectID: UUID = UUID(),
        input: FinalierGenerationInput,
        environment: FinalierPackageEnvironment = .init(),
        isCancelled: FinalierCancellationCheck = { Task.isCancelled }
    ) throws -> (package: FinalierPackage, result: FinalierPublishResult) {
        let fileSystem = environment.fileSystem
        guard !fileSystem.itemExists(at: destination) else {
            throw FinalierPackageError.destinationExists(destination)
        }
        let parent = destination.deletingLastPathComponent()
        try fileSystem.createDirectory(at: parent)
        let temporary = parent.appendingPathComponent(
            ".\(destination.lastPathComponent).creating-\(environment.makeUUID().uuidString.lowercased())",
            isDirectory: true
        )
        do {
            let building = FinalierPackage(url: temporary, environment: environment)
            try fileSystem.createDirectory(at: building.generationsURL)
            try fileSystem.createDirectory(at: building.stagingURL)
            try fileSystem.createDirectory(at: building.quarantineURL)
            try fileSystem.createDirectory(
                at: temporary
                    .appendingPathComponent(TaptionFinalierPackageLayout.blobsDirectoryName, isDirectory: true)
                    .appendingPathComponent(TaptionFinalierPackageLayout.blobAlgorithmDirectoryName, isDirectory: true)
            )
            let manifest = TaptionFinalierPackageManifest(
                projectID: projectID, createdAt: environment.now()
            )
            let manifestURL = temporary.appendingPathComponent(TaptionFinalierPackageLayout.manifestFileName)
            try fileSystem.writeFile(try manifest.encoded(), to: manifestURL)
            try fileSystem.synchronize(at: manifestURL)
            var result = try building.publish(input, isCancelled: isCancelled)
            guard !isCancelled() else { throw FinalierPackageError.cancelled }
            try fileSystem.moveItem(at: temporary, to: destination)
            let package = FinalierPackage(url: destination, environment: environment)
            result.directoryURL = package.generationsURL.appendingPathComponent(
                result.generation.directoryName, isDirectory: true
            )
            return (package, result)
        } catch {
            try? fileSystem.removeItem(at: temporary)
            throw error
        }
    }

    // MARK: Open / recover

    /// Picks the highest VALID generation. A newer invalid generation is moved to
    /// `Quarantine/` and the previous one opens. Sibling heads are reported.
    /// Blob hashes are checked only when `verifyBlobHashes` is true (size and
    /// existence are always checked).
    public func open(verifyBlobHashes: Bool = false) throws -> FinalierOpenResult {
        let recovered = try recover(verifyBlobHashes: verifyBlobHashes)
        return FinalierOpenResult(
            manifest: recovered.manifest,
            head: recovered.head,
            conflictHeads: recovered.conflictHeads.map(\.generation),
            quarantined: recovered.quarantined,
            ignoredInvalidOlder: recovered.ignoredInvalidOlder,
            quarantineFailed: recovered.quarantineFailed
        )
    }

    public func readManifest() throws -> TaptionFinalierPackageManifest {
        let manifestURL = url.appendingPathComponent(TaptionFinalierPackageLayout.manifestFileName)
        switch fileSystem.availability(at: manifestURL) {
        case .missing: throw FinalierPackageError.notAPackage(url)
        case .notDownloaded:
            throw FinalierPackageError.unavailable([TaptionFinalierPackageLayout.manifestFileName])
        case .available: break
        }
        do {
            return try TaptionFinalierPackageManifest.decode(try fileSystem.readFile(at: manifestURL))
        } catch TaptionFinalierFormatError.newerFormat(let found, let supported) {
            throw FinalierPackageError.newerFormat(found: found, supported: supported)
        } catch let error as TaptionFinalierFormatError {
            throw FinalierPackageError.invalidManifest(error)
        }
    }

    /// Verifies every blob hash of the head (idle-time integrity pass).
    public func verifyBlobs(of generation: TaptionFinalierGeneration) throws -> [TaptionFinalierBlobRef] {
        try generation.blobs.filter { blob in
            let result = try fileSystem.hashFile(at: blobURL(sha256: blob.sha256), isCancelled: { false })
            return result.sha256 != blob.sha256 || Int(result.byteSize) != blob.byteSize
        }
    }

    public func readBlob(_ ref: TaptionFinalierBlobRef) throws -> Data {
        let data = try fileSystem.readFile(at: blobURL(sha256: ref.sha256))
        guard data.count == ref.byteSize,
              TaptionFinalierPackageLayout.sha256Hex(data) == ref.sha256
        else { throw TaptionFinalierFormatError.hashMismatch(name: ref.relativePath) }
        return data
    }

    // MARK: Conflict heads

    /// Explicit user resolution: moves a sibling head to `Quarantine/`. Never
    /// called implicitly.
    @discardableResult
    public func retireConflictHead(_ id: UUID) throws -> FinalierQuarantineRecord {
        let recovered = try recover(verifyBlobHashes: false)
        guard let target = recovered.conflictHeads.first(where: { $0.generation.generationID == id }) else {
            throw FinalierPackageError.conflictHeadNotFound(id)
        }
        return try quarantine(
            directoryName: target.generation.directoryName,
            at: target.directoryURL,
            reason: "retired conflict head"
        )
    }

    // MARK: Derived caches

    /// Regenerable caches live outside the synced package. This returns (and
    /// creates) `<cachesRoot>/Finalier/<projectID>` and refuses a location inside
    /// the package.
    public func derivedCacheDirectory(cachesRoot: URL) throws -> URL {
        let manifest = try readManifest()
        let root = cachesRoot.resolvingSymlinksInPath().standardizedFileURL.path
        let package = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard root != package, !root.hasPrefix(package + "/") else {
            throw FinalierPackageError.derivedLocationInsidePackage
        }
        let derived = cachesRoot
            .appendingPathComponent("Finalier", isDirectory: true)
            .appendingPathComponent(manifest.projectID.uuidString.lowercased(), isDirectory: true)
        try fileSystem.createDirectory(at: derived)
        return derived
    }

    // MARK: Internals shared with publish/maintain

    struct Recovered {
        var manifest: TaptionFinalierPackageManifest
        var valid: [FinalierLoadedGeneration]
        var head: FinalierLoadedGeneration
        var conflictHeads: [FinalierLoadedGeneration]
        var quarantined: [FinalierQuarantineRecord]
        var ignoredInvalidOlder: [String]
        var quarantineFailed: [String] = []
    }

    enum CandidateState {
        case valid(FinalierLoadedGeneration)
        case invalid(String)
        case unavailable([String])
    }

    struct Candidate {
        var directoryName: String
        var url: URL
        var sequence: Int
        var state: CandidateState
    }

    func scan(verifyBlobHashes: Bool) throws -> (TaptionFinalierPackageManifest, [Candidate]) {
        let manifest = try readManifest()
        var candidates: [Candidate] = []
        if fileSystem.itemExists(at: generationsURL) {
            for name in try fileSystem.contentsOfDirectory(at: generationsURL) {
                guard let parsed = TaptionFinalierPackageLayout.parseGenerationDirectoryName(name) else {
                    continue
                }
                let directory = generationsURL.appendingPathComponent(name, isDirectory: true)
                let state = try loadGeneration(
                    at: directory, expected: parsed, projectID: manifest.projectID,
                    verifyBlobHashes: verifyBlobHashes
                )
                candidates.append(
                    Candidate(directoryName: name, url: directory, sequence: parsed.sequence, state: state)
                )
            }
        }
        candidates.sort { ($0.sequence, $0.directoryName) > ($1.sequence, $1.directoryName) }
        return (manifest, candidates)
    }

    /// Content problems classify as `invalid`; file-system read errors propagate
    /// (a transient EIO must never quarantine a good generation); newer schema
    /// escapes as `newerFormat` before anything is modified.
    func loadGeneration(
        at directory: URL,
        expected: (sequence: Int, generationID: UUID),
        projectID: UUID,
        verifyBlobHashes: Bool
    ) throws -> CandidateState {
        let ledgerURL = directory.appendingPathComponent(TaptionFinalierPackageLayout.generationFileName)
        switch fileSystem.availability(at: ledgerURL) {
        case .missing: return .invalid("generation.json missing")
        case .notDownloaded: return .unavailable([TaptionFinalierPackageLayout.generationFileName])
        case .available: break
        }
        let ledgerData = try fileSystem.readFile(at: ledgerURL)
        let generation: TaptionFinalierGeneration
        do {
            generation = try TaptionFinalierGeneration.decode(ledgerData)
        } catch TaptionFinalierFormatError.newerFormat(let found, let supported) {
            throw FinalierPackageError.newerFormat(found: found, supported: supported)
        } catch {
            return .invalid("generation.json: \(error)")
        }
        guard generation.sequence == expected.sequence,
              generation.generationID == expected.generationID
        else { return .invalid("generation identity does not match directory") }
        guard generation.projectID == projectID else { return .invalid("projectID mismatch") }

        var unavailable: [String] = []
        var contents: [TaptionFinalierCanonicalFile: Data] = [:]
        for canonical in TaptionFinalierCanonicalFile.allCases {
            let fileURL = directory.appendingPathComponent(canonical.fileName)
            switch fileSystem.availability(at: fileURL) {
            case .missing: return .invalid("\(canonical.fileName) missing")
            case .notDownloaded: unavailable.append(canonical.fileName); continue
            case .available: break
            }
            let data = try fileSystem.readFile(at: fileURL)
            do { try generation.verify(canonical, data: data) } catch {
                return .invalid("\(canonical.fileName) hash mismatch")
            }
            contents[canonical] = data
        }
        for blob in generation.blobs {
            let blobFile = blobURL(sha256: blob.sha256)
            switch fileSystem.availability(at: blobFile) {
            case .missing: return .invalid("blob \(blob.sha256) missing")
            case .notDownloaded: unavailable.append(blob.relativePath); continue
            case .available: break
            }
            if verifyBlobHashes {
                let result = try fileSystem.hashFile(at: blobFile, isCancelled: { false })
                guard result.sha256 == blob.sha256, Int(result.byteSize) == blob.byteSize else {
                    return .invalid("blob \(blob.sha256) hash mismatch")
                }
            } else if try fileSystem.attributes(at: blobFile).byteSize != Int64(blob.byteSize) {
                return .invalid("blob \(blob.sha256) size mismatch")
            }
        }
        guard unavailable.isEmpty else { return .unavailable(unavailable) }
        guard let document = try? TaptionFinalierDocument.decode(files: contents) else {
            return .invalid("document decode failed")
        }
        return .valid(FinalierLoadedGeneration(generation: generation, document: document, directoryURL: directory))
    }

    func recover(verifyBlobHashes: Bool) throws -> Recovered {
        let (manifest, candidates) = try scan(verifyBlobHashes: verifyBlobHashes)
        // Nothing has been modified up to here: newer-format and read errors abort cleanly.
        let valid = candidates.compactMap { candidate -> FinalierLoadedGeneration? in
            if case .valid(let loaded) = candidate.state { return loaded }
            return nil
        }
        let unavailable = candidates.filter {
            if case .unavailable = $0.state { return true }
            return false
        }
        let invalid = candidates.filter {
            if case .invalid = $0.state { return true }
            return false
        }
        guard !valid.isEmpty else {
            if !unavailable.isEmpty {
                throw FinalierPackageError.unavailable(unavailable.map(\.directoryName))
            }
            for candidate in invalid { _ = try quarantine(candidate) }
            throw FinalierPackageError.noValidGeneration(
                quarantineURL: invalid.isEmpty ? nil : quarantineURL
            )
        }
        let referencedParents = Set(valid.flatMap(\.generation.parentGenerationIDs))
        let leaves = valid.filter { !referencedParents.contains($0.generation.generationID) }
            .sorted { lhs, rhs in
                let l = lhs.generation, r = rhs.generation
                if l.sequence != r.sequence { return l.sequence > r.sequence }
                if l.savedAtMilliseconds != r.savedAtMilliseconds {
                    return l.savedAtMilliseconds > r.savedAtMilliseconds
                }
                return l.generationID.uuidString > r.generationID.uuidString
            }
        let head = leaves[0]
        // A newer generation that is merely still arriving must not be skipped.
        if unavailable.contains(where: { $0.sequence > head.generation.sequence }) {
            throw FinalierPackageError.unavailable(unavailable.map(\.directoryName))
        }
        var quarantined: [FinalierQuarantineRecord] = []
        var ignored: [String] = []
        var quarantineFailed: [String] = []
        for candidate in invalid {
            if candidate.sequence >= head.generation.sequence {
                // A read-only location (external package) cannot move the
                // rejected directory; the valid head still opens and the
                // directory stays unread until a writable open retries.
                do {
                    quarantined.append(try quarantine(candidate))
                } catch {
                    quarantineFailed.append(candidate.directoryName)
                }
            } else {
                ignored.append(candidate.directoryName)
            }
        }
        return Recovered(
            manifest: manifest, valid: valid, head: head,
            conflictHeads: Array(leaves.dropFirst()),
            quarantined: quarantined, ignoredInvalidOlder: ignored,
            quarantineFailed: quarantineFailed
        )
    }

    func quarantine(_ candidate: Candidate) throws -> FinalierQuarantineRecord {
        var reason = "invalid"
        if case .invalid(let text) = candidate.state { reason = text }
        return try quarantine(directoryName: candidate.directoryName, at: candidate.url, reason: reason)
    }

    func quarantine(directoryName: String, at source: URL, reason: String) throws -> FinalierQuarantineRecord {
        try fileSystem.createDirectory(at: quarantineURL)
        var target = quarantineURL.appendingPathComponent(directoryName, isDirectory: true)
        if fileSystem.itemExists(at: target) {
            target = quarantineURL.appendingPathComponent(
                "\(directoryName)-\(environment.makeUUID().uuidString.lowercased())", isDirectory: true
            )
        }
        try fileSystem.moveItem(at: source, to: target)
        return FinalierQuarantineRecord(directoryName: directoryName, reason: reason, quarantineURL: target)
    }

    func highestKnownSequence(valid: [FinalierLoadedGeneration]) throws -> Int {
        var highest = valid.map(\.generation.sequence).max() ?? 0
        for root in [generationsURL, quarantineURL] where fileSystem.itemExists(at: root) {
            for name in try fileSystem.contentsOfDirectory(at: root) {
                if let sequence = TaptionFinalierPackageLayout.leadingSequence(ofDirectoryName: name) {
                    highest = max(highest, sequence)
                }
            }
        }
        return highest
    }
}
