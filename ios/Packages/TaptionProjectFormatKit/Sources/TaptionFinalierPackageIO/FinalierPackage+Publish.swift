import Foundation
import TaptionProjectFormatKit

extension FinalierPackage {
    private struct PreparedBlob {
        var ref: TaptionFinalierBlobRef
        var source: FinalierBlobInput.Source
    }

    private func mapCancellation<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch is CancellationError { throw FinalierPackageError.cancelled }
    }

    /// Publishes one immutable generation. Steps: recover, preflight space,
    /// write missing blobs (temp + rename), build `.staging/<uuid>/` with
    /// `generation.json` last, re-validate, honour cancellation, then ONE
    /// directory rename (the commit), then best-effort prune. A failure before
    /// the rename leaves the previous head untouched.
    public func publish(
        _ input: FinalierGenerationInput,
        isCancelled: FinalierCancellationCheck = { Task.isCancelled }
    ) throws -> FinalierPublishResult {
        guard !isCancelled() else { throw FinalierPackageError.cancelled }
        // An empty package (no generation directory at all) is the only state with
        // no head; `create` publishes into it. Any other failure propagates.
        let recovered: Recovered?
        do {
            recovered = try recover(verifyBlobHashes: false)
        } catch FinalierPackageError.noValidGeneration(let quarantine) where quarantine == nil {
            recovered = nil
        }
        let manifest = try recovered?.manifest ?? readManifest()
        let sequence = try highestKnownSequence(valid: recovered?.valid ?? []) + 1
        // Every generation quarantined: a parentless generation at sequence > 1
        // would fail staging validation on every save, so surface the actionable
        // error (open the quarantine / Save As) instead of a silent dead end.
        if recovered == nil, sequence != 1 {
            throw FinalierPackageError.noValidGeneration(quarantineURL: quarantineURL)
        }
        let generationID = environment.makeUUID()

        let canonicalFiles = try input.document.encodedFiles()
        let blobs = try prepareBlobs(input.blobs, isCancelled: isCancelled)

        try preflightStorage(
            fileBytes: canonicalFiles.values.reduce(Int64(0)) { $0 + Int64($1.count) },
            blobs: blobs
        )

        try fileSystem.createDirectory(at: stagingURL)
        let stagingDirectory = stagingURL.appendingPathComponent(
            generationID.uuidString.lowercased(), isDirectory: true
        )
        do {
            try writeMissingBlobs(blobs, isCancelled: isCancelled)

            try fileSystem.createDirectory(at: stagingDirectory)
            for canonical in TaptionFinalierCanonicalFile.allCases {
                guard let data = canonicalFiles[canonical] else { continue }
                let fileURL = stagingDirectory.appendingPathComponent(canonical.fileName)
                try fileSystem.writeFile(data, to: fileURL)
                try fileSystem.synchronize(at: fileURL)
            }
            let generation = TaptionFinalierGeneration.seal(
                projectID: manifest.projectID,
                sequence: sequence,
                generationID: generationID,
                parentGenerationIDs: recovered.map { [$0.head.generation.generationID] } ?? [],
                savedAt: environment.now(),
                appBuild: input.appBuild,
                canonicalFiles: canonicalFiles,
                blobs: blobs.map(\.ref)
            )
            let ledgerURL = stagingDirectory.appendingPathComponent(TaptionFinalierPackageLayout.generationFileName)
            try fileSystem.writeFile(try generation.encoded(), to: ledgerURL)
            try fileSystem.synchronize(at: ledgerURL)
            try fileSystem.synchronize(at: stagingDirectory)

            // Re-read from storage; the staged copy must validate exactly like an open.
            let state = try loadGeneration(
                at: stagingDirectory,
                expected: (sequence, generationID),
                projectID: manifest.projectID,
                verifyBlobHashes: false
            )
            guard case .valid(let staged) = state, staged.generation == generation else {
                throw FinalierPackageError.stagingValidationFailed(String(describing: state))
            }

            // Last point where cancellation is honoured.
            guard !isCancelled() else { throw FinalierPackageError.cancelled }

            try fileSystem.createDirectory(at: generationsURL)
            let finalURL = generationsURL.appendingPathComponent(generation.directoryName, isDirectory: true)
            try fileSystem.moveItem(at: stagingDirectory, to: finalURL)
            try? fileSystem.synchronize(at: generationsURL)

            var result = FinalierPublishResult(
                generation: generation,
                directoryURL: finalURL,
                quarantined: recovered?.quarantined ?? [],
                conflictHeads: recovered?.conflictHeads.map(\.generation) ?? []
            )
            do { result.maintenance = try maintain() } catch {
                result.maintenanceFailure = String(describing: error)
            }
            return result
        } catch {
            // Best effort; after a real crash this never runs and the staging
            // debris is swept by the grace-period GC.
            try? fileSystem.removeItem(at: stagingDirectory)
            throw error
        }
    }

    private func prepareBlobs(
        _ inputs: [FinalierBlobInput], isCancelled: FinalierCancellationCheck
    ) throws -> [PreparedBlob] {
        var seen = Set<TaptionFinalierBlobRef>()
        var prepared: [PreparedBlob] = []
        for input in inputs {
            guard TaptionFinalierPackageLayout.isSafeFileName(input.role) else {
                throw TaptionFinalierFormatError.invalid("blob role")
            }
            let sha: String
            let size: Int64
            switch input.source {
            case .data(let data):
                sha = TaptionFinalierPackageLayout.sha256Hex(data)
                size = Int64(data.count)
            case .file(let fileURL):
                (sha, size) = try mapCancellation {
                    try fileSystem.hashFile(at: fileURL, isCancelled: isCancelled)
                }
            }
            let ref = TaptionFinalierBlobRef(role: input.role, sha256: sha, byteSize: Int(size))
            if seen.insert(ref).inserted { prepared.append(PreparedBlob(ref: ref, source: input.source)) }
        }
        return prepared
    }

    private func preflightStorage(fileBytes: Int64, blobs: [PreparedBlob]) throws {
        var newBytes = fileBytes
        var counted = Set<String>()
        for blob in blobs where counted.insert(blob.ref.sha256).inserted {
            let destination = blobURL(sha256: blob.ref.sha256)
            if !fileSystem.itemExists(at: destination) { newBytes += Int64(blob.ref.byteSize) }
        }
        let required = Int64((Double(newBytes) * environment.storageFactor).rounded(.up))
            + environment.storageMarginBytes
        if let available = fileSystem.availableCapacity(at: url), available < required {
            throw FinalierPackageError.insufficientStorage(requiredBytes: required, availableBytes: available)
        }
    }

    private func writeMissingBlobs(
        _ blobs: [PreparedBlob], isCancelled: FinalierCancellationCheck
    ) throws {
        for blob in blobs {
            let destination = blobURL(sha256: blob.ref.sha256)
            if fileSystem.itemExists(at: destination) {
                if try fileSystem.attributes(at: destination).byteSize == Int64(blob.ref.byteSize) {
                    // Idempotent; refresh the age so a concurrent GC grace restarts.
                    try fileSystem.setModificationDate(environment.now(), at: destination)
                    continue
                }
                try fileSystem.removeItem(at: destination)
            }
            try fileSystem.createDirectory(at: destination.deletingLastPathComponent())
            let temporary = stagingURL.appendingPathComponent(
                "blob-\(environment.makeUUID().uuidString.lowercased()).tmp"
            )
            do {
                switch blob.source {
                case .data(let data):
                    try fileSystem.writeFile(data, to: temporary)
                case .file(let fileURL):
                    try mapCancellation {
                        try fileSystem.copyFile(from: fileURL, to: temporary, isCancelled: isCancelled)
                    }
                    let copied = try mapCancellation {
                        try fileSystem.hashFile(at: temporary, isCancelled: isCancelled)
                    }
                    guard copied.sha256 == blob.ref.sha256, Int(copied.byteSize) == blob.ref.byteSize else {
                        throw FinalierPackageError.stagingValidationFailed("blob source changed while copying")
                    }
                }
                try fileSystem.synchronize(at: temporary)
                try fileSystem.moveItem(at: temporary, to: destination)
            } catch {
                try? fileSystem.removeItem(at: temporary)
                throw error
            }
        }
    }

    // MARK: Retention and GC

    /// Recovers, then prunes: keeps every head, `retainedAncestors` ancestors behind
    /// each head, and all conflict heads; removes unreferenced blobs and stale
    /// `.staging` entries older than the grace period. Invalid older generations
    /// are quarantined, never deleted.
    @discardableResult
    public func maintain() throws -> FinalierMaintenanceReport {
        let recovered = try recover(verifyBlobHashes: false)
        var report = FinalierMaintenanceReport()
        report.retainedConflictHeadIDs = recovered.conflictHeads.map(\.generation.generationID)

        let (_, candidates) = try scan(verifyBlobHashes: false)
        for candidate in candidates {
            if case .invalid = candidate.state { _ = try quarantine(candidate) }
        }

        let byID = Dictionary(
            uniqueKeysWithValues: recovered.valid.map { ($0.generation.generationID, $0) }
        )
        let heads = [recovered.head] + recovered.conflictHeads
        var keep = Set(heads.map(\.generation.generationID))
        for head in heads {
            var frontier = [head]
            for _ in 0..<max(0, environment.retainedAncestors) {
                var next: [FinalierLoadedGeneration] = []
                for generation in frontier {
                    for parentID in generation.generation.parentGenerationIDs {
                        if let parent = byID[parentID] {
                            keep.insert(parentID)
                            next.append(parent)
                        }
                    }
                }
                frontier = next
            }
        }

        try fileSystem.createDirectory(at: stagingURL)
        for loaded in recovered.valid where !keep.contains(loaded.generation.generationID) {
            // Rename first (atomic) so a kill never leaves a half-deleted generation in place.
            let trash = stagingURL.appendingPathComponent(
                "pruned-\(environment.makeUUID().uuidString.lowercased())", isDirectory: true
            )
            try fileSystem.moveItem(at: loaded.directoryURL, to: trash)
            try? fileSystem.removeItem(at: trash)
            report.removedGenerationIDs.append(loaded.generation.generationID)
        }

        let referenced = Set(
            recovered.valid.filter { keep.contains($0.generation.generationID) }
                .flatMap { $0.generation.blobs.map(\.sha256) }
        )
        let now = environment.now()
        let blobRoot = url
            .appendingPathComponent(TaptionFinalierPackageLayout.blobsDirectoryName, isDirectory: true)
            .appendingPathComponent(TaptionFinalierPackageLayout.blobAlgorithmDirectoryName, isDirectory: true)
        if fileSystem.itemExists(at: blobRoot) {
            for prefix in try fileSystem.contentsOfDirectory(at: blobRoot) {
                let prefixURL = blobRoot.appendingPathComponent(prefix, isDirectory: true)
                guard try fileSystem.attributes(at: prefixURL).isDirectory else { continue }
                for name in try fileSystem.contentsOfDirectory(at: prefixURL) where !referenced.contains(name) {
                    let blobFile = prefixURL.appendingPathComponent(name)
                    let age = now.timeIntervalSince(try fileSystem.attributes(at: blobFile).modificationDate)
                    if age > environment.gracePeriod {
                        try fileSystem.removeItem(at: blobFile)
                        report.removedBlobSHA256.append(name)
                    }
                }
            }
        }
        for entry in try fileSystem.contentsOfDirectory(at: stagingURL) {
            let entryURL = stagingURL.appendingPathComponent(entry)
            let age = now.timeIntervalSince(try fileSystem.attributes(at: entryURL).modificationDate)
            if age > environment.gracePeriod {
                try fileSystem.removeItem(at: entryURL)
                report.removedStagingEntries.append(entry)
            }
        }
        return report
    }
}
