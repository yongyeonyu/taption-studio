import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit

/// What a replacement file looks like to the probe (AVFoundation on the app side,
/// a fixed value in tests). Frames and rational FPS decide acceptance; the rest
/// only warns.
nonisolated struct FinalierMediaProbe: Equatable, Sendable {
    var durationFrames: Int?
    var fpsNumerator: Int?
    var fpsDenominator: Int?
    var width: Int?
    var height: Int?
    /// False when the file opened and has audio but no video track (an
    /// audio-only file). Such a file never replaces a video record (`MEDFIX1128`).
    var hasVideoTrack = true

    static let noVideoTrack = FinalierMediaProbe(
        durationFrames: nil, fpsNumerator: nil, fpsDenominator: nil, width: nil, height: nil, hasVideoTrack: false
    )
}

nonisolated enum FinalierMediaRelinkError: Error, Equatable, Sendable {
    case recordNotFound(UUID)
    case fileMissing(String)
    case durationMismatch(expectedFrames: Int, foundFrames: Int?)
    case frameRateMismatch(expected: String, found: String?)
    /// The record is a video (it has a picture size) but the replacement has no
    /// video track (`MEDFIX1128`).
    case noVideoTrack
    /// The record is `managed` and its copy inside the package is still there;
    /// relink never replaces bytes the user copied into the project (`MEDFIX1128`).
    case managedCopyPresent(UUID)
    case nothingToConsolidate
    /// Media Manager removal refused: a timeline clip still references the record.
    case recordReferenced(UUID)
    /// Media Manager removal refused: dropping a managed record would orphan its
    /// `Media/<mediaID>/` bytes and no package API removes them (`MEDMGR1104`).
    case managedRemovalUnsupported(UUID)
}

nonisolated enum FinalierMediaRelinkWarning: Equatable, Sendable {
    case dimensionsDiffer
    case contentDiffers
}

nonisolated struct FinalierMediaRelinkOutcome: Sendable {
    let outcome: FinalierSaveOutcome
    let warnings: [FinalierMediaRelinkWarning]
}

/// One media record the last open could not resolve to a file; the relink UI
/// shows these and asks for a replacement per record.
nonisolated struct FinalierUnresolvedMedia: Equatable, Sendable, Identifiable {
    let mediaID: UUID
    let fileName: String
    let lastKnownPath: String?
    let durationFrames: Int?
    let fpsNumerator: Int?
    let fpsDenominator: Int?

    var id: UUID { mediaID }

    init(record: TaptionFinalierMediaRecord) {
        mediaID = record.mediaID
        fileName = record.fileName
        lastKnownPath = record.lastKnownPath
        durationFrames = record.durationFrames
        fpsNumerator = record.fpsNumerator
        fpsDenominator = record.fpsDenominator
    }
}

/// Relink and Consolidate Media. Both publish ONE new generation whose only
/// changed canonical file is `media.json`; timeline frames, subtitles, settings,
/// translations and every blob are carried over byte for byte from the head.
/// Originals are never moved, rewritten or deleted.
extension FinalierProjectStore {
    /// Accepts `replacement` for `mediaID` only when its duration frames and
    /// rational FPS equal the record's (when the record knows them). Dimension and
    /// fingerprint differences are returned as warnings. The record keeps its
    /// `mediaID`, so clips keep resolving through the same `sourceRef`.
    /// A `managed` record stays managed (`MEDFIX1128`, owner 2026-11-29): its
    /// copy must be missing, and the replacement is copied into
    /// `Media/<mediaID>/` (verified by the package I/O) with the replacement's
    /// bookmark as `origin`. An intact managed copy refuses the relink.
    static func relinkMedia(
        packageURL url: URL,
        mediaID: UUID,
        to replacement: URL,
        probe: FinalierMediaProbe?,
        environment: FinalierPackageEnvironment = FinalierPackageEnvironment()
    ) throws -> FinalierMediaRelinkOutcome {
        let replacementURL = replacement.standardizedFileURL
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: replacementURL.path) else {
            throw FinalierMediaRelinkError.fileMissing(replacementURL.lastPathComponent)
        }
        let attributes = try fileManager.attributesOfItem(atPath: replacementURL.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        var warnings: [FinalierMediaRelinkWarning] = []
        // A managed copy made by this call; removed again if the publish that
        // follows fails, so a retry does not hit an existing destination.
        var createdManagedCopy: URL?
        let outcome: FinalierSaveOutcome
        do {
            outcome = try publishCatalogChange(packageURL: url, environment: environment) { catalog, package, _ in
                guard let index = catalog.records.firstIndex(where: { $0.mediaID == mediaID }) else {
                    throw FinalierMediaRelinkError.recordNotFound(mediaID)
                }
                let record = catalog.records[index]
                if record.mode == .managed,
                   let managedURL = FinalierProjectPaths.managedMediaURL(packageURL: package.url, record: record),
                   fileManager.fileExists(atPath: managedURL.path) {
                    throw FinalierMediaRelinkError.managedCopyPresent(mediaID)
                }
                try validateReplacement(record: record, probe: probe)
                let fingerprint = FinalierMediaCatalogBuilder.fingerprint(at: replacementURL, size: size)
                    ?? TaptionFinalierMediaFingerprint(byteSize: size, head: Data(), tail: Data())
                if let probe, let width = probe.width, let height = probe.height,
                   let recordWidth = record.width, let recordHeight = record.height,
                   recordWidth > 0, recordHeight > 0, (width, height) != (recordWidth, recordHeight) {
                    warnings.append(.dimensionsDiffer)
                }
                if record.fingerprint.byteSize > 0, record.fingerprint != fingerprint {
                    warnings.append(.contentDiffers)
                }
                let fileName = replacementURL.lastPathComponent
                guard TaptionFinalierPackageLayout.isSafeFileName(fileName) else {
                    throw TaptionFinalierFormatError.unsafePath(fileName)
                }
                let bookmark = FinalierMediaBookmarks.makeBookmark(for: replacementURL)
                    ?? FinalierMediaBookmarks.pathHint(for: replacementURL)
                if record.mode == .managed {
                    let managed = try package.addManagedMedia(
                        FinalierManagedMediaRequest(
                            sourceURL: replacementURL,
                            mediaID: record.mediaID,
                            fileName: fileName,
                            originBookmark: bookmark,
                            lastKnownPath: replacementURL.path,
                            durationFrames: probe?.durationFrames ?? record.durationFrames,
                            fpsNumerator: probe?.fpsNumerator ?? record.fpsNumerator,
                            fpsDenominator: probe?.fpsDenominator ?? record.fpsDenominator,
                            width: probe?.width ?? record.width,
                            height: probe?.height ?? record.height
                        )
                    )
                    createdManagedCopy = try package.managedMediaURL(for: managed)
                    catalog.records[index] = managed
                    return
                }
                catalog.records[index] = TaptionFinalierMediaRecord(
                    mediaID: record.mediaID,
                    mode: .external,
                    fileName: fileName,
                    byteSize: size,
                    bookmark: bookmark,
                    originBookmark: record.originBookmark,
                    lastKnownPath: replacementURL.path,
                    relativePath: nil,
                    fingerprint: fingerprint,
                    durationFrames: probe?.durationFrames ?? record.durationFrames,
                    fpsNumerator: probe?.fpsNumerator ?? record.fpsNumerator,
                    fpsDenominator: probe?.fpsDenominator ?? record.fpsDenominator,
                    width: probe?.width ?? record.width,
                    height: probe?.height ?? record.height
                )
            }
        } catch {
            if let createdManagedCopy { try? fileManager.removeItem(at: createdManagedCopy) }
            throw error
        }
        return FinalierMediaRelinkOutcome(outcome: outcome, warnings: warnings)
    }

    static func validateReplacement(record: TaptionFinalierMediaRecord, probe: FinalierMediaProbe?) throws {
        guard let probe else { return }
        if !probe.hasVideoTrack {
            // An audio record keeps accepting an audio-only file unvalidated,
            // as before; a video record never does.
            if let width = record.width, let height = record.height, width > 0, height > 0 {
                throw FinalierMediaRelinkError.noVideoTrack
            }
            return
        }
        if let expected = record.durationFrames, expected > 0 {
            guard probe.durationFrames == expected else {
                throw FinalierMediaRelinkError.durationMismatch(
                    expectedFrames: expected, foundFrames: probe.durationFrames
                )
            }
        }
        if let numerator = record.fpsNumerator, let denominator = record.fpsDenominator {
            let expected = "\(numerator)/\(denominator)"
            guard let foundNumerator = probe.fpsNumerator, let foundDenominator = probe.fpsDenominator,
                  foundNumerator * denominator == numerator * foundDenominator
            else {
                let found = probe.fpsNumerator.flatMap { n in probe.fpsDenominator.map { "\(n)/\($0)" } }
                throw FinalierMediaRelinkError.frameRateMismatch(expected: expected, found: found)
            }
        }
    }

    /// Copies every resolvable `external` original into `Media/<mediaID>/`
    /// (streamed, space-preflighted, size+hash verified by the package I/O) and
    /// then publishes one generation flipping those records to `managed`, keeping
    /// the previous bookmark as `origin`. A failure before publication removes
    /// only the copies made by this call; records and originals are unchanged.
    static func consolidateMedia(
        packageURL url: URL,
        environment: FinalierPackageEnvironment = FinalierPackageEnvironment(),
        isCancelled: @escaping FinalierCancellationCheck = { Task.isCancelled },
        progress: @escaping @Sendable (_ completed: Int, _ total: Int) -> Void = { _, _ in }
    ) throws -> FinalierSaveOutcome {
        let fileManager = FileManager.default
        // Copies survive the mutate closure; if the generation publish that
        // follows fails or is cancelled, remove them so a later Consolidate does
        // not refuse every already-copied record as an existing destination.
        var createdDirectories: [URL] = []
        do {
            return try publishCatalogChange(packageURL: url, environment: environment, isCancelled: isCancelled) { catalog, package, _ in
            let packageURL = package.url
            var sources: [(index: Int, url: URL, size: Int64)] = []
            for (index, record) in catalog.records.enumerated() where record.mode == .external {
                let resolution = FinalierMediaBookmarks.resolve(record: record, packageURL: packageURL)
                guard let source = resolution.url, !resolution.needsRelink,
                      let attributes = try? fileManager.attributesOfItem(atPath: source.path)
                else { continue }
                sources.append((index, source, (attributes[.size] as? NSNumber)?.int64Value ?? 0))
            }
            guard !sources.isEmpty else { throw FinalierMediaRelinkError.nothingToConsolidate }
            let total = sources.reduce(Int64(0)) { $0 + $1.size }
            let required = Int64((Double(total) * environment.storageFactor).rounded(.up))
                + environment.storageMarginBytes
            if let available = environment.fileSystem.availableCapacity(at: packageURL), available < required {
                throw FinalierPackageError.insufficientStorage(requiredBytes: required, availableBytes: available)
            }
            var created: [URL] = []
            do {
                for (position, source) in sources.enumerated() {
                    guard !isCancelled() else { throw FinalierPackageError.cancelled }
                    let record = catalog.records[source.index]
                    // REVFIX1128 #13: the head still marks this record
                    // external, so a `Media/<id>/` folder can only be the
                    // leftover of a run killed mid-copy. Left in place, it made
                    // every later Consolidate fail on this record.
                    let leftover = packageURL
                        .appendingPathComponent(TaptionFinalierPackageLayout.mediaDirectoryName, isDirectory: true)
                        .appendingPathComponent(record.mediaID.uuidString.lowercased(), isDirectory: true)
                    if fileManager.fileExists(atPath: leftover.path) {
                        try fileManager.removeItem(at: leftover)
                    }
                    let didAccess = source.url.startAccessingSecurityScopedResource()
                    defer { if didAccess { source.url.stopAccessingSecurityScopedResource() } }
                    let managed = try package.addManagedMedia(
                        FinalierManagedMediaRequest(
                            sourceURL: source.url,
                            mediaID: record.mediaID,
                            fileName: record.fileName,
                            originBookmark: record.bookmark,
                            lastKnownPath: record.lastKnownPath ?? source.url.path,
                            durationFrames: record.durationFrames,
                            fpsNumerator: record.fpsNumerator,
                            fpsDenominator: record.fpsDenominator,
                            width: record.width,
                            height: record.height
                        ),
                        isCancelled: isCancelled
                    )
                    created.append(try package.managedMediaURL(for: managed).deletingLastPathComponent())
                    catalog.records[source.index] = managed
                    progress(position + 1, sources.count)
                }
            } catch {
                for directory in created { try? fileManager.removeItem(at: directory) }
                throw error
            }
            createdDirectories = created
            }
        } catch {
            for directory in createdDirectories { try? fileManager.removeItem(at: directory) }
            throw error
        }
    }

    /// Media Manager (`MEDMGR1104`): drops `external` records no timeline clip
    /// references from `media.json` in one generation. Only the project's
    /// reference goes; the source file on disk is never touched. A referenced
    /// record or a `managed` record is refused before anything is published, so
    /// a refused call leaves the catalog unchanged.
    static func removeUnreferencedMediaRecords(
        packageURL url: URL,
        mediaIDs: Set<UUID>,
        environment: FinalierPackageEnvironment = FinalierPackageEnvironment()
    ) throws -> FinalierSaveOutcome {
        try publishCatalogChange(packageURL: url, environment: environment) { catalog, _, document in
            let decoded = try FinalierDocumentMapper.decode(document)
            let referenced = FinalierMediaInventory.referencedMediaIDs(clips: decoded.timeline.clips)
            for mediaID in mediaIDs.sorted(by: { $0.uuidString < $1.uuidString }) {
                guard let record = catalog.records.first(where: { $0.mediaID == mediaID }) else {
                    throw FinalierMediaRelinkError.recordNotFound(mediaID)
                }
                guard !referenced.contains(mediaID.uuidString.lowercased()) else {
                    throw FinalierMediaRelinkError.recordReferenced(mediaID)
                }
                guard record.mode == .external else {
                    throw FinalierMediaRelinkError.managedRemovalUnsupported(mediaID)
                }
            }
            catalog.records.removeAll { mediaIDs.contains($0.mediaID) }
        }
    }

    /// Publishes the head document again with a transformed `media.json`. Every
    /// other canonical slot and every blob is reused from the head generation.
    /// `mutate` also receives the head document (read-only) so a caller can
    /// check the timeline before changing the catalog.
    private static func publishCatalogChange(
        packageURL url: URL,
        environment: FinalierPackageEnvironment,
        isCancelled: @escaping FinalierCancellationCheck = { false },
        _ mutate: (inout TaptionFinalierMediaCatalog, FinalierPackage, TaptionFinalierDocument) throws -> Void
    ) throws -> FinalierSaveOutcome {
        let packageURL = FinalierProjectPaths.canonicalPackageURL(url)
        let didAccess = packageURL.startAccessingSecurityScopedResource()
        defer { if didAccess { packageURL.stopAccessingSecurityScopedResource() } }
        let package = FinalierPackage(url: packageURL, environment: environment)
        let projectID = try package.readManifest().projectID
        return try FinalierProjectRegistry.shared.serialize(projectID) {
            try coordinatedWriting(packageURL) {
                let opened = try package.open()
                var document = opened.head.document
                var catalog = document.media
                try mutate(&catalog, package, document)
                try catalog.validate()
                document.media = catalog
                let blobs = opened.head.generation.blobs.map {
                    FinalierBlobInput(role: $0.role, source: .file(package.blobURL(sha256: $0.sha256)))
                }
                let result = try package.publish(
                    FinalierGenerationInput(document: document, blobs: blobs, appBuild: appBuild),
                    isCancelled: isCancelled
                )
                FinalierProjectRegistry.shared.update(
                    FinalierProjectRegistry.Key(projectID: projectID, packageURL: packageURL)
                ) {
                    $0.catalog = catalog
                    $0.headGenerationID = result.generation.generationID
                }
                let decoded = try? FinalierDocumentMapper.decode(document)
                return FinalierSaveOutcome(
                    projectURL: packageURL,
                    projectID: projectID,
                    generation: result.generation,
                    subtitleCount: decoded?.subtitles.records.count ?? 0,
                    clipCount: decoded?.timeline.clips.count ?? 0,
                    conflictHeadCount: result.conflictHeads.count,
                    quarantined: result.quarantined
                )
            }
        }
    }

    private static func coordinatedWriting<T>(_ url: URL, _ body: () throws -> T) throws -> T {
        var coordinationError: NSError?
        var outcome: Result<T, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(
            writingItemAt: url, options: .forMerging, error: &coordinationError
        ) { _ in
            outcome = Result { try body() }
        }
        if let coordinationError { throw coordinationError }
        guard let outcome else { throw CocoaError(.fileWriteUnknown) }
        return try outcome.get()
    }
}
