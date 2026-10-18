import Foundation
import TaptionProjectFormatKit

public struct FinalierGenerationSnapshotResult: Sendable, Equatable {
    /// The generation that was copied (byte-identical files).
    public var generation: TaptionFinalierGeneration
    /// The snapshot package (`<destination>`), a complete one-generation package.
    public var packageURL: URL
}

extension FinalierPackage {
    /// Writes a snapshot of ONE generation of this package as a complete,
    /// independent package at `destination`: `package.json` (same `projectID`),
    /// exactly one `Generations/<seq>-<uuid>/` directory whose files are copied
    /// byte for byte, only the blobs that generation references, and the managed
    /// media files its `media.json` names. Other generations, `Quarantine/`,
    /// `.staging/` and unreferenced blobs are never copied.
    ///
    /// `generationID == nil` snapshots the head. The source is only read, never
    /// repaired: an invalid newer generation is skipped here and left for the
    /// owner's next open/publish to quarantine. Generation files and blobs are
    /// write-once, so a publish that lands in the source while this runs cannot
    /// change the bytes being copied; the snapshot is built beside `destination`
    /// and appears with one rename.
    public func writeGenerationSnapshot(
        to destination: URL,
        generationID: UUID? = nil,
        isCancelled: FinalierCancellationCheck = { Task.isCancelled }
    ) throws -> FinalierGenerationSnapshotResult {
        guard !fileSystem.itemExists(at: destination) else {
            throw FinalierPackageError.destinationExists(destination)
        }
        guard !isCancelled() else { throw FinalierPackageError.cancelled }
        let (manifest, candidates) = try scan(verifyBlobHashes: false)
        let selected = try selectSnapshotSource(candidates, generationID: generationID)

        let parent = destination.deletingLastPathComponent()
        try fileSystem.createDirectory(at: parent)
        let temporary = parent.appendingPathComponent(
            ".\(destination.lastPathComponent).snapshot-\(environment.makeUUID().uuidString.lowercased())",
            isDirectory: true
        )
        do {
            let building = FinalierPackage(url: temporary, environment: environment)
            try fileSystem.createDirectory(at: building.generationsURL)
            try fileSystem.createDirectory(at: building.stagingURL)
            try fileSystem.createDirectory(at: building.quarantineURL)
            let manifestURL = temporary.appendingPathComponent(TaptionFinalierPackageLayout.manifestFileName)
            try fileSystem.writeFile(try manifest.encoded(), to: manifestURL)
            try fileSystem.synchronize(at: manifestURL)

            // Blobs first so the staged generation validates against them.
            for blob in selected.generation.blobs {
                guard !isCancelled() else { throw FinalierPackageError.cancelled }
                let target = building.blobURL(sha256: blob.sha256)
                if fileSystem.itemExists(at: target) { continue }
                try fileSystem.createDirectory(at: target.deletingLastPathComponent())
                try fileSystem.copyFile(from: blobURL(sha256: blob.sha256), to: target, isCancelled: isCancelled)
                try fileSystem.synchronize(at: target)
            }

            let generationDirectory = building.generationsURL.appendingPathComponent(
                selected.generation.directoryName, isDirectory: true
            )
            try fileSystem.createDirectory(at: generationDirectory)
            let names = TaptionFinalierCanonicalFile.allCases.map(\.fileName)
                + [TaptionFinalierPackageLayout.generationFileName]
            for name in names {
                guard !isCancelled() else { throw FinalierPackageError.cancelled }
                let target = generationDirectory.appendingPathComponent(name)
                try fileSystem.copyFile(
                    from: selected.directoryURL.appendingPathComponent(name), to: target, isCancelled: isCancelled
                )
                try fileSystem.synchronize(at: target)
            }
            try fileSystem.synchronize(at: generationDirectory)

            // The copy must validate exactly like an open of the snapshot.
            let state = try building.loadGeneration(
                at: generationDirectory,
                expected: (selected.generation.sequence, selected.generation.generationID),
                projectID: manifest.projectID,
                verifyBlobHashes: true
            )
            guard case .valid(let copied) = state, copied.generation == selected.generation else {
                throw FinalierPackageError.stagingValidationFailed(String(describing: state))
            }

            for record in copied.document.media.records where record.mode == .managed {
                guard !isCancelled() else { throw FinalierPackageError.cancelled }
                guard let relative = record.relativePath,
                      TaptionFinalierPackageLayout.isSafeRelativePath(relative)
                else { throw TaptionFinalierFormatError.unsafePath(record.relativePath ?? "") }
                let source = url.appendingPathComponent(relative)
                let target = temporary.appendingPathComponent(relative)
                guard fileSystem.itemExists(at: source) else { continue }
                try fileSystem.createDirectory(at: target.deletingLastPathComponent())
                try fileSystem.copyFile(from: source, to: target, isCancelled: isCancelled)
                try fileSystem.markExcludedFromSync(at: target.deletingLastPathComponent())
            }

            guard !isCancelled() else { throw FinalierPackageError.cancelled }
            try fileSystem.moveItem(at: temporary, to: destination)
            return FinalierGenerationSnapshotResult(generation: selected.generation, packageURL: destination)
        } catch is CancellationError {
            try? fileSystem.removeItem(at: temporary)
            throw FinalierPackageError.cancelled
        } catch {
            try? fileSystem.removeItem(at: temporary)
            throw error
        }
    }

    /// Read-only head selection (same leaf rule as `recover`, no quarantine).
    private func selectSnapshotSource(
        _ candidates: [Candidate], generationID: UUID?
    ) throws -> FinalierLoadedGeneration {
        var valid: [FinalierLoadedGeneration] = []
        var unavailable: [String] = []
        for candidate in candidates {
            switch candidate.state {
            case .valid(let loaded): valid.append(loaded)
            case .unavailable: unavailable.append(candidate.directoryName)
            case .invalid: continue
            }
        }
        if let generationID {
            if let match = valid.first(where: { $0.generation.generationID == generationID }) { return match }
            if !unavailable.isEmpty { throw FinalierPackageError.unavailable(unavailable) }
            throw FinalierPackageError.conflictHeadNotFound(generationID)
        }
        guard !valid.isEmpty else {
            if !unavailable.isEmpty { throw FinalierPackageError.unavailable(unavailable) }
            throw FinalierPackageError.noValidGeneration(quarantineURL: nil)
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
        if unavailable.isEmpty == false,
           candidates.contains(where: { candidate in
               if case .unavailable = candidate.state { return candidate.sequence > head.generation.sequence }
               return false
           }) {
            throw FinalierPackageError.unavailable(unavailable)
        }
        return head
    }
}
