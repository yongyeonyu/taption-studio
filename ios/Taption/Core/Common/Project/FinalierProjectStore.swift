import Foundation
import TaptionFileSupportKit
import FinalierPackageIO
import FinalierDecorKit
import FinalierProjectFormatKit

// MARK: - Registry

/// Per-project-identity serialization and the few facts a session needs between
/// operations (last media catalog, browser memo). One lock per `projectID`
/// serializes open materialization and publication, so autosave and explicit
/// Save never interleave. Session facts are keyed by identity AND package
/// location: a checkpoint/Files copy shares the `projectID` but must never
/// feed its (older) catalog or memo into the original's next save.
nonisolated final class FinalierProjectRegistry: @unchecked Sendable {
    static let shared = FinalierProjectRegistry()

    struct State: Sendable {
        var catalog: TaptionFinalierMediaCatalog?
        var memo: String??
        var headGenerationID: UUID?
    }

    struct Key: Hashable, Sendable {
        let projectID: UUID
        let location: String

        init(projectID: UUID, packageURL: URL) {
            self.projectID = projectID
            self.location = FinalierProjectPaths.locationKey(packageURL)
        }
    }

    private let lock = NSLock()
    private var locks: [UUID: NSRecursiveLock] = [:]
    private var states: [Key: State] = [:]

    func serialize<T>(_ projectID: UUID, _ body: () throws -> T) rethrows -> T {
        lock.lock()
        let projectLock: NSRecursiveLock
        if let existing = locks[projectID] {
            projectLock = existing
        } else {
            projectLock = NSRecursiveLock()
            locks[projectID] = projectLock
        }
        lock.unlock()
        projectLock.lock()
        defer { projectLock.unlock() }
        return try body()
    }

    func state(for key: Key) -> State {
        lock.lock()
        defer { lock.unlock() }
        return states[key] ?? State()
    }

    func update(_ key: Key, _ mutate: (inout State) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        var state = states[key] ?? State()
        mutate(&state)
        states[key] = state
    }

    /// Drops every location's state for the identity (project deleted).
    func forget(_ projectID: UUID) {
        lock.lock()
        defer { lock.unlock() }
        for key in states.keys where key.projectID == projectID {
            states[key] = nil
        }
    }
}

// MARK: - Results

nonisolated struct FinalierSaveOutcome: Sendable {
    let projectURL: URL
    let projectID: UUID
    let generation: TaptionFinalierGeneration
    let subtitleCount: Int
    let clipCount: Int
    let conflictHeadCount: Int
    let quarantined: [FinalierQuarantineRecord]
}

nonisolated struct FinalierOpenedProject: Sendable {
    let packageURL: URL
    let projectID: UUID
    let generation: TaptionFinalierGeneration
    let conflictHeads: [TaptionFinalierGeneration]
    let quarantined: [FinalierQuarantineRecord]
    let decoded: FinalierDecodedDocument
    let speechTimelineAnalysis: SpeechTimelineAnalysis?
    let recognitionBaseline: WordCorrectionRecognitionBaseline?
    /// JAM1125A01. `.empty` when the generation has no typing-effect blob or
    /// it does not decode.
    var subtitleTypingEffect: SubtitleTypingEffectSettings = .empty
    /// EMPHDS1213. `.empty` when the generation has no emphasis blob or it
    /// does not decode.
    var subtitleEmphasis: SubtitleEmphasis = .empty
    /// TXTDCR1205. Empty when the generation has no decoration blob or the
    /// blob is from a schema this build cannot read.
    var decorDocument = DecorDocument()
    /// Lowercase media id -> resolved file URL (possibly missing on disk).
    let mediaURLByID: [String: URL]
    /// Media ids whose bookmark/path no longer resolves to a file.
    let unresolvedMediaIDs: Set<String>
    /// Newer generations that passed the package checks but did not decode as
    /// an editor document; `generation` is then their nearest decodable
    /// ancestor. They stay in the package untouched (never quarantined).
    var undecodableGenerationIDs: [UUID] = []
}

/// User-facing classification of a failed open.
nonisolated enum FinalierOpenFailure: Error, Equatable, Sendable {
    case notAPackage
    case newerFormat(found: Int, supported: Int)
    case unavailable
    case noValidGeneration(quarantinePath: String?)
    case invalid(String)
    case cancelled

    init(_ error: Error) {
        if let failure = error as? FinalierOpenFailure {
            self = failure
        } else if let package = error as? FinalierPackageError {
            switch package {
            case .notAPackage: self = .notAPackage
            case .newerFormat(let found, let supported): self = .newerFormat(found: found, supported: supported)
            case .unavailable: self = .unavailable
            case .noValidGeneration(let url): self = .noValidGeneration(quarantinePath: url?.path)
            case .cancelled: self = .cancelled
            default: self = .invalid(String(describing: package))
            }
        } else if error is CancellationError {
            self = .cancelled
        } else {
            self = .invalid(error.localizedDescription)
        }
    }
}

// MARK: - Store

/// The only app-side owner of `.finalier` persistence: maps the immutable save
/// snapshot to one generation, opens the highest valid generation, and keeps
/// copy/duplicate/memo operations on the package. Package I/O itself
/// (staging, validation, atomic commit, recovery, pruning) is
/// `FinalierPackageIO`.
nonisolated enum FinalierProjectStore {
    static var appBuild: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "0"
    }

#if DEBUG
    /// Test seam: observes the thread `publish` runs on (the editor must keep
    /// blob hashing and fsync off the main actor).
    nonisolated(unsafe) static var publishThreadObserver: (@Sendable (_ isMainThread: Bool) -> Void)?
    /// Test seam: decides `adoptWorkingSet` for the pairs it answers (nil falls
    /// through), so a failed seed can be exercised.
    nonisolated(unsafe) static var adoptWorkingSetOverride: (@Sendable (_ source: URL, _ destination: URL) -> Bool?)?
    /// Test seam: observes the thread the working-set adoption copy runs on.
    nonisolated(unsafe) static var adoptWorkingSetThreadObserver: (@Sendable (_ destination: URL, _ isMainThread: Bool) -> Void)?
    /// Test seam: called with the canonical package URL just before `publish`
    /// takes the project lock (a held caller models a preempted save thread).
    nonisolated(unsafe) static var publishWillSerializeObserver: (@Sendable (_ packageURL: URL) -> Void)?
#endif

    // MARK: Coordination

    private static func coordinated<T>(
        reading url: URL,
        _ body: () throws -> T
    ) throws -> T {
        var coordinationError: NSError?
        var outcome: Result<T, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(
            readingItemAt: url, options: [], error: &coordinationError
        ) { _ in
            outcome = Result { try body() }
        }
        if let coordinationError { throw coordinationError }
        guard let outcome else { throw CocoaError(.fileReadUnknown) }
        return try outcome.get()
    }

    private static func coordinated<T>(
        writing url: URL,
        _ body: () throws -> T
    ) throws -> T {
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

    // MARK: Publish

    /// Publishes ONE complete generation for the snapshot. The previous head
    /// stays readable until the single directory-rename commit inside the
    /// package; any failure before it leaves the previous generation untouched.
    @discardableResult
    static func publish(
        snapshot: TaptionFinalierSaveSnapshot,
        environment suppliedEnvironment: FinalierPackageEnvironment? = nil,
        isCancelled: @escaping FinalierCancellationCheck = { false }
    ) throws -> FinalierSaveOutcome {
        // The generation's `savedAt` is the snapshot's capture time.
        let snapshotTime = snapshot.now
        // BUG-008: unchanged working-file blobs are not re-hashed on every save.
        let environment = suppliedEnvironment
            ?? FinalierPackageEnvironment(now: { snapshotTime }, fileHashMemo: .shared)
        let packageURL = FinalierProjectPaths.canonicalPackageURL(snapshot.destinationURL)
        guard FinalierProjectPaths.isPackageURL(packageURL) else {
            throw FinalierProjectStoreError.unsupportedProjectLocation(packageURL.path)
        }
        let didAccess = packageURL.startAccessingSecurityScopedResource()
        defer { if didAccess { packageURL.stopAccessingSecurityScopedResource() } }
        let projectID = FinalierProjectPaths.projectID(for: packageURL)
#if DEBUG
        publishThreadObserver?(Thread.isMainThread)
        publishWillSerializeObserver?(packageURL)
#endif
        return try FinalierProjectRegistry.shared.serialize(projectID) {
            try coordinated(writing: packageURL) {
                try publishLocked(
                    snapshot: snapshot,
                    packageURL: packageURL,
                    projectID: projectID,
                    environment: environment,
                    isCancelled: isCancelled
                )
            }
        }
    }

    // MARK: Ordered publish

    private static let publishQueuesLock = NSLock()
    nonisolated(unsafe) private static var publishQueues: [String: DispatchQueue] = [:]

    private static func publishQueue(for destinationURL: URL) -> DispatchQueue {
        let key = FinalierProjectPaths.canonicalPackageURL(destinationURL).path
        publishQueuesLock.lock()
        defer { publishQueuesLock.unlock() }
        if let existing = publishQueues[key] { return existing }
        let queue = DispatchQueue(label: "finalier.publish", qos: .userInitiated)
        publishQueues[key] = queue
        return queue
    }

    /// `publish` for a main-actor save: off the main actor AND in capture order.
    /// The save enters its package's serial queue synchronously, before the
    /// caller suspends, so overlapping saves of one package (an instant autosave
    /// still in flight when Save, Home or a project switch saves again) commit
    /// in the order their snapshots were captured and the newest snapshot is
    /// always the head. A detached task per save gave no order: the project lock
    /// is not FIFO, so a preempted older save could commit last, over the newer
    /// one, after both had cleared the recovery copy.
    static func publishInCaptureOrder(
        snapshot: TaptionFinalierSaveSnapshot
    ) async throws -> FinalierSaveOutcome {
        let queue = publishQueue(for: snapshot.destinationURL)
        return try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try publish(snapshot: snapshot) })
            }
        }
    }

    private static func publishLocked(
        snapshot: TaptionFinalierSaveSnapshot,
        packageURL: URL,
        projectID: UUID,
        environment: FinalierPackageEnvironment,
        isCancelled: @escaping FinalierCancellationCheck
    ) throws -> FinalierSaveOutcome {
        let fileManager = FileManager.default
        let package = FinalierPackage(url: packageURL, environment: environment)
        let packageExists = environment.fileSystem.itemExists(
            at: packageURL.appendingPathComponent(TaptionFinalierPackageLayout.manifestFileName)
        )
        var avatarHandled = false
        defer {
            if !avatarHandled, let staged = snapshot.stagedSpeakerAvatarAssets {
                SpeakerAvatarProjectAssetStore.discard(staged, fileManager: fileManager)
            }
        }
        // The snapshot belongs to a package that existed when it was captured.
        // If that package is gone now (renamed or deleted while the save was in
        // flight), creating one here would resurrect a deleted project or fork
        // a renamed one under a new identity.
        guard packageExists || !snapshot.packageExistedAtCapture else {
            FinalierProjectPaths.discardPendingProjectID(for: packageURL)
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: packageURL.path])
        }

        // Previous media catalog and memo, so media ids and the memo survive saves.
        let registryKey = FinalierProjectRegistry.Key(projectID: projectID, packageURL: packageURL)
        var registryState = FinalierProjectRegistry.shared.state(for: registryKey)
        if packageExists, registryState.catalog == nil || registryState.memo == nil,
           let head = lightHead(of: packageURL) {
            if registryState.catalog == nil { registryState.catalog = head.catalog }
            if registryState.memo == nil { registryState.memo = .some(head.memo) }
        }
        let mediaResult = FinalierMediaCatalogBuilder.build(
            clips: snapshot.clips,
            packageURL: packageURL,
            previous: registryState.catalog
        )

        let workingDirectory = try FinalierProjectPaths.ensureWorkingDirectory(for: packageURL)

        // Translations: the track store writes its envelope into the working
        // directory (and verifies the round trip); the same bytes become the
        // `translations.json` slot.
        guard SubtitleTranslationTrackStore.save(
            snapshot.subtitleTranslationState,
            projectURL: packageURL,
            fileManager: fileManager
        ), let translationsData = try? Data(
            contentsOf: workingDirectory.appendingPathComponent(
                FinalierProjectPaths.translationFilename
            )
        ) else {
            throw FinalierProjectStoreError.invalidSubtitleTranslationState
        }

        let memo: String?
        if let requested = snapshot.browserMemo {
            memo = requested.isEmpty ? nil : requested
        } else if let known = registryState.memo {
            memo = known
        } else {
            memo = nil
        }

        let document = try FinalierDocumentMapper.makeDocument(
            snapshot: snapshot,
            mediaCatalog: mediaResult.catalog,
            mediaIDByPath: mediaResult.mediaIDByPath,
            translationsData: translationsData,
            browserMemo: memo
        )

        var blobs: [FinalierBlobInput] = []
        if let analysis = snapshot.speechTimelineAnalysis {
            guard analysis.schema == SpeechTimelineAnalysis.currentSchema else {
                throw FinalierProjectStoreError.invalidSpeechTimelineAnalysis
            }
            blobs.append(
                FinalierBlobInput(
                    role: FinalierProjectPaths.speechTimelineAnalysisRole,
                    source: .data(try TaptionJSONFileStore.makeEncoder(.compactSorted).encode(analysis))
                )
            )
        }
        if let baseline = snapshot.wordCorrectionRecognitionBaseline {
            guard baseline.isValid else { throw FinalierProjectStoreError.invalidRecognitionBaseline }
            blobs.append(
                FinalierBlobInput(
                    role: FinalierProjectPaths.recognitionBaselineRole,
                    source: .data(try TaptionJSONFileStore.makeEncoder(.compactSorted).encode(baseline))
                )
            )
        }
        if !snapshot.subtitleTypingEffect.isEmpty {
            blobs.append(
                FinalierBlobInput(
                    role: FinalierProjectPaths.subtitleTypingEffectRole,
                    source: .data(
                        try TaptionJSONFileStore.makeEncoder(.compactSorted).encode(snapshot.subtitleTypingEffect)
                    )
                )
            )
        }
        if !snapshot.subtitleEmphasis.isEmpty {
            blobs.append(
                FinalierBlobInput(
                    role: FinalierProjectPaths.subtitleEmphasisRole,
                    source: .data(
                        try TaptionJSONFileStore.makeEncoder(.compactSorted).encode(snapshot.subtitleEmphasis)
                    )
                )
            )
        }
        if !snapshot.decorDocument.isEmpty {
            blobs.append(
                FinalierBlobInput(
                    role: FinalierProjectPaths.decorRole,
                    source: .data(try DecorDocumentCodec.encode(snapshot.decorDocument))
                )
            )
        } else if packageExists,
                  let preserved = undecodableDecorBlob(in: package, packageURL: packageURL) {
            // REV389: a decor blob this build cannot read (newer schema or
            // damaged) opened as an empty document. The user never saw or
            // edited those items, so the bytes travel forward unchanged
            // instead of being dropped by this save.
            blobs.append(FinalierBlobInput(role: FinalierProjectPaths.decorRole, source: .data(preserved)))
        }
        let stagedAvatar = snapshot.stagedSpeakerAvatarAssets
        let workingFiles = FinalierProjectPaths.blobWorkingFiles(
            in: workingDirectory,
            excludingTopLevelDirectory: stagedAvatar == nil ? nil : SpeakerAvatarProjectAssetStore.directoryName,
            fileManager: fileManager
        )
        for file in workingFiles {
            blobs.append(try blobInput(relativePath: file.relativePath, url: file.url))
        }
        for staged in stagedAvatar?.files ?? [] {
            blobs.append(try blobInput(relativePath: staged.relativePath, url: staged.sourceURL))
        }

        let input = FinalierGenerationInput(document: document, blobs: blobs, appBuild: appBuild)
        let result: FinalierPublishResult
        if packageExists {
            result = try package.publish(input, isCancelled: isCancelled)
        } else {
            result = try FinalierPackage.create(
                at: packageURL,
                projectID: projectID,
                input: input,
                environment: environment,
                isCancelled: isCancelled
            ).result
        }
        FinalierProjectPaths.discardPendingProjectID(for: packageURL)
        FinalierProjectRegistry.shared.update(registryKey) {
            $0.catalog = mediaResult.catalog
            $0.memo = .some(memo)
            $0.headGenerationID = result.generation.generationID
        }

        // The generation is committed: bring the working copy of the avatar
        // packs in line with what was published.
        if let stagedAvatar {
            avatarHandled = true
            do {
                try SpeakerAvatarProjectAssetStore.commit(stagedAvatar, fileManager: fileManager)
            } catch {
                AutomationLogger.shared.log(
                    "finalier_avatar_working_set_refresh_failed",
                    fields: ["reason": .string(error.localizedDescription)]
                )
            }
        }
        return FinalierSaveOutcome(
            projectURL: packageURL,
            projectID: projectID,
            generation: result.generation,
            subtitleCount: snapshot.subtitles.count,
            clipCount: snapshot.clips.count,
            conflictHeadCount: result.conflictHeads.count,
            quarantined: result.quarantined
        )
    }

    /// The current head's decor blob bytes when they exist but do not decode;
    /// nil when there is no such blob, it reads back, or it cannot be read.
    private static func undecodableDecorBlob(in package: FinalierPackage, packageURL: URL) -> Data? {
        guard let head = lightHead(of: packageURL),
              let ref = head.generation.blobs.first(where: { $0.role == FinalierProjectPaths.decorRole }),
              let data = try? package.readBlob(ref),
              (try? DecorDocumentCodec.decode(data)) == nil
        else { return nil }
        return data
    }

    private static func blobInput(relativePath: String, url: URL) throws -> FinalierBlobInput {
        let role = FinalierProjectPaths.blobRole(forWorkingRelativePath: relativePath)
        guard role.utf8.count <= 240 else {
            throw FinalierProjectStoreError.blobRoleTooLong(relativePath)
        }
        return FinalierBlobInput(role: role, source: .file(url))
    }

    // MARK: Open

    /// Opens the highest valid generation, rebuilds the working set from its
    /// blobs and decodes the canonical documents. A newer invalid generation is
    /// quarantined by the package; sibling heads and quarantine records are
    /// returned for the caller to surface once. A head that validates but does
    /// not decode opens its nearest decodable ancestor instead.
    ///
    /// REVFIX1128 #3: `materializesWorkingSet: false` reads the head without
    /// touching the working set. A caller that inspects the project the editor
    /// has open must pass it: the rebuild replaces the live session's working
    /// directory with the head's blobs and deletes files that are not
    /// published yet (an audio-enhancement result, for one).
    static func open(
        url: URL,
        environment: FinalierPackageEnvironment = FinalierPackageEnvironment(),
        fileManager: FileManager = .default,
        materializesWorkingSet: Bool = true
    ) throws -> FinalierOpenedProject {
        let packageURL = FinalierProjectPaths.canonicalPackageURL(url)
        let didAccess = packageURL.startAccessingSecurityScopedResource()
        defer { if didAccess { packageURL.stopAccessingSecurityScopedResource() } }
        requestDownloadIfNeeded(packageURL)
        let package = FinalierPackage(url: packageURL, environment: environment)
        let manifest = try package.readManifest()
        let projectID = manifest.projectID
        return try FinalierProjectRegistry.shared.serialize(projectID) {
            try coordinated(reading: packageURL) {
                let opened = try package.open()
                let readable = try newestDecodableGeneration(of: opened, in: package)
                let generation = readable.generation
                let decoded = readable.decoded
                if materializesWorkingSet {
                    try materializeWorkingSet(
                        package: package,
                        projectID: projectID,
                        generation: generation,
                        translationsData: decoded.translationsData,
                        fileManager: fileManager
                    )
                }
                let analysis = try? readBlob(
                    FinalierProjectPaths.speechTimelineAnalysisRole,
                    SpeechTimelineAnalysis.self,
                    package: package,
                    generation: generation
                )
                let baseline = try? readBlob(
                    FinalierProjectPaths.recognitionBaselineRole,
                    WordCorrectionRecognitionBaseline.self,
                    package: package,
                    generation: generation
                )
                let typingEffect = generation.blobs.contains {
                    $0.role == FinalierProjectPaths.subtitleTypingEffectRole
                } ? try? readBlob(
                    FinalierProjectPaths.subtitleTypingEffectRole,
                    SubtitleTypingEffectSettings.self,
                    package: package,
                    generation: generation
                ) : nil
                let emphasis = generation.blobs.contains {
                    $0.role == FinalierProjectPaths.subtitleEmphasisRole
                } ? try? readBlob(
                    FinalierProjectPaths.subtitleEmphasisRole,
                    SubtitleEmphasis.self,
                    package: package,
                    generation: generation
                ) : nil
                let decorDocument = generation.blobs.first {
                    $0.role == FinalierProjectPaths.decorRole
                }.flatMap { try? DecorDocumentCodec.decode(package.readBlob($0)) }
                var urls: [String: URL] = [:]
                var unresolved = Set<String>()
                for record in decoded.mediaCatalog.records {
                    let id = record.mediaID.uuidString.lowercased()
                    let resolution = FinalierMediaBookmarks.resolve(record: record, packageURL: packageURL)
                    if let resolvedURL = resolution.url { urls[id] = resolvedURL }
                    if resolution.needsRelink { unresolved.insert(id) }
                }
                FinalierProjectRegistry.shared.update(
                    FinalierProjectRegistry.Key(projectID: projectID, packageURL: packageURL)
                ) {
                    $0.catalog = decoded.mediaCatalog
                    $0.memo = .some(decoded.settings.browserMemo)
                    $0.headGenerationID = generation.generationID
                }
                return FinalierOpenedProject(
                    packageURL: packageURL,
                    projectID: projectID,
                    generation: generation,
                    conflictHeads: opened.conflictHeads,
                    quarantined: opened.quarantined,
                    decoded: decoded,
                    speechTimelineAnalysis: analysis.flatMap {
                        $0.schema == SpeechTimelineAnalysis.currentSchema
                            && $0.totalCanonicalFrames > 0
                            && $0.canonicalFrameRate.numerator > 0
                            && $0.canonicalFrameRate.denominator > 0 ? $0 : nil
                    },
                    recognitionBaseline: baseline.flatMap { $0.isValid ? $0 : nil },
                    subtitleTypingEffect: typingEffect ?? .empty,
                    subtitleEmphasis: emphasis ?? .empty,
                    decorDocument: decorDocument ?? DecorDocument(),
                    mediaURLByID: urls,
                    unresolvedMediaIDs: unresolved,
                    undecodableGenerationIDs: readable.skippedGenerationIDs
                )
            }
        }
    }

    /// The head's editor document, or, when the head passed the package checks
    /// but does not decode, the nearest ancestor that does. A head written with
    /// a schema this build cannot read still fails: opening an ancestor there
    /// would let the next save supersede the newer edits.
    static func newestDecodableGeneration(
        of opened: FinalierOpenResult,
        in package: FinalierPackage
    ) throws -> (
        generation: TaptionFinalierGeneration,
        decoded: FinalierDecodedDocument,
        skippedGenerationIDs: [UUID]
    ) {
        let headError: Error
        do {
            return (opened.head.generation, try FinalierDocumentMapper.decode(opened.head.document), [])
        } catch let error as FinalierProjectStoreError where error == .invalidDocument("schema") {
            throw error
        } catch {
            headError = error
        }
        let generationsURL = package.url.appendingPathComponent(
            TaptionFinalierPackageLayout.generationsDirectoryName, isDirectory: true
        )
        let names = (try? FileManager.default.contentsOfDirectory(atPath: generationsURL.path)) ?? []
        var directoryByID: [UUID: String] = [:]
        for name in names {
            if let parsed = TaptionFinalierPackageLayout.parseGenerationDirectoryName(name) {
                directoryByID[parsed.generationID] = name
            }
        }
        var skipped = [opened.head.generation.generationID]
        var visited = Set(skipped)
        var pending = opened.head.generation.parentGenerationIDs
        while !pending.isEmpty {
            let parentID = pending.removeFirst()
            guard visited.insert(parentID).inserted, let name = directoryByID[parentID] else { continue }
            let ledgerURL = generationsURL.appendingPathComponent(name, isDirectory: true)
                .appendingPathComponent(TaptionFinalierPackageLayout.generationFileName)
            guard let ledger = try? Data(contentsOf: ledgerURL),
                  let generation = try? TaptionFinalierGeneration.decode(ledger),
                  generation.generationID == parentID,
                  generation.projectID == opened.manifest.projectID
            else { continue }
            if let document = try? loadDocument(of: generation, in: package),
               let decoded = try? FinalierDocumentMapper.decode(document) {
                AutomationLogger.shared.log(
                    "finalier_open_undecodable_head_fallback",
                    fields: [
                        "opened_sequence": .int(generation.sequence),
                        "skipped_count": .int(skipped.count),
                        "reason": .string(String(describing: headError))
                    ]
                )
                return (generation, decoded, skipped)
            }
            skipped.append(parentID)
            pending.append(contentsOf: generation.parentGenerationIDs)
        }
        throw headError
    }

    private static func requestDownloadIfNeeded(_ packageURL: URL) {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: packageURL.path) {
            if let values = try? packageURL.resourceValues(forKeys: [
                .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey
            ]), values.isUbiquitousItem == true,
               let status = values.ubiquitousItemDownloadingStatus,
               status != .current, status != .downloaded {
                try? fileManager.startDownloadingUbiquitousItem(at: packageURL)
            }
            return
        }
        let placeholder = packageURL.deletingLastPathComponent()
            .appendingPathComponent(".\(packageURL.lastPathComponent).icloud")
        if fileManager.fileExists(atPath: placeholder.path) {
            try? fileManager.startDownloadingUbiquitousItem(at: packageURL)
        }
    }

    private static func readBlob<T: Decodable>(
        _ role: String,
        _ type: T.Type,
        package: FinalierPackage,
        generation: TaptionFinalierGeneration
    ) throws -> T? {
        guard let ref = generation.blobs.first(where: { $0.role == role }) else { return nil }
        return try JSONDecoder().decode(type, from: package.readBlob(ref))
    }

    /// Rebuilds the app-private working set from the generation's blobs. The new
    /// set is built beside the old one and swapped in, so a failure keeps the
    /// previous working set.
    private static func materializeWorkingSet(
        package: FinalierPackage,
        projectID: UUID,
        generation: TaptionFinalierGeneration,
        translationsData: Data,
        fileManager: FileManager
    ) throws {
        let target = FinalierProjectPaths.workingDirectory(forProjectID: projectID, packageURL: package.url)
        // A rebuild or swap killed earlier left its copies beside the target;
        // this open (under the project lock) is the next owner of those names.
        FinalierProjectPaths.removeWorkingSetDebris(beside: target, fileManager: fileManager)
        let staging = target.deletingLastPathComponent()
            .appendingPathComponent(".\(target.lastPathComponent).new-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            let reserved: Set<String> = [
                FinalierProjectPaths.speechTimelineAnalysisRole,
                FinalierProjectPaths.recognitionBaselineRole,
                FinalierProjectPaths.subtitleTypingEffectRole,
                FinalierProjectPaths.subtitleEmphasisRole,
                FinalierProjectPaths.decorRole
            ]
            for blob in generation.blobs where !reserved.contains(blob.role) {
                guard let relative = FinalierProjectPaths.workingRelativePath(forBlobRole: blob.role) else {
                    continue
                }
                let destination = staging.appendingPathComponent(relative)
                try fileManager.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try fileManager.copyItem(at: package.blobURL(sha256: blob.sha256), to: destination)
            }
            try translationsData.write(
                to: staging.appendingPathComponent(FinalierProjectPaths.translationFilename)
            )
            var excluded = URLResourceValues()
            excluded.isExcludedFromBackup = true
            var stagingURL = staging
            try? stagingURL.setResourceValues(excluded)
            // Swap: the old set is parked beside the new one and removed only
            // after the new one is in place, so a failed move keeps it.
            let previous = target.deletingLastPathComponent()
                .appendingPathComponent(".\(target.lastPathComponent).old-\(UUID().uuidString)", isDirectory: true)
            let hadPrevious = fileManager.fileExists(atPath: target.path)
            if hadPrevious { try fileManager.moveItem(at: target, to: previous) }
            do {
                try fileManager.moveItem(at: staging, to: target)
            } catch {
                if hadPrevious { try? fileManager.moveItem(at: previous, to: target) }
                throw error
            }
            if hadPrevious { try? fileManager.removeItem(at: previous) }
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }

    /// Seeds the working set of a project saved under a new location from the
    /// project it was edited as (Save As / first managed save of an imported
    /// session). No-op when the source has no working set.
    /// Returns false when seeding failed; the destination's existing working set
    /// is then left exactly as it was (copy is staged beside it, then swapped).
    @discardableResult
    static func adoptWorkingSet(from sourceURL: URL, to destinationURL: URL) -> Bool {
#if DEBUG
        if let overridden = adoptWorkingSetOverride?(sourceURL, destinationURL) { return overridden }
        adoptWorkingSetThreadObserver?(destinationURL, Thread.isMainThread)
#endif
        let fileManager = FileManager.default
        let source = FinalierProjectPaths.workingDirectory(for: sourceURL)
        let destination = FinalierProjectPaths.workingDirectory(for: destinationURL)
        guard source != destination, fileManager.fileExists(atPath: source.path) else { return true }
        return replaceDirectory(at: destination, withCopyOf: source, fileManager: fileManager)
    }

    /// `adoptWorkingSet` for a main-actor caller: the directory copy runs on a
    /// detached task, so a large working set (avatar packs, enhanced audio)
    /// never blocks the main actor. The caller publishes nothing until it
    /// resumes with the result.
    static func adoptWorkingSetOffMain(from sourceURL: URL, to destinationURL: URL) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            adoptWorkingSet(from: sourceURL, to: destinationURL)
        }.value
    }

    /// Copies `source` beside `destination`, then swaps; on any failure the
    /// existing destination is left exactly as it was.
    static func replaceDirectory(
        at destination: URL,
        withCopyOf source: URL,
        fileManager: FileManager
    ) -> Bool {
        let parent = destination.deletingLastPathComponent()
        let staging = parent.appendingPathComponent(
            ".\(destination.lastPathComponent).adopt-\(UUID().uuidString)", isDirectory: true
        )
        do {
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
            try fileManager.copyItem(at: source, to: staging)
            let previous = parent.appendingPathComponent(
                ".\(destination.lastPathComponent).old-\(UUID().uuidString)", isDirectory: true
            )
            let hadPrevious = fileManager.fileExists(atPath: destination.path)
            if hadPrevious { try fileManager.moveItem(at: destination, to: previous) }
            do {
                try fileManager.moveItem(at: staging, to: destination)
            } catch {
                if hadPrevious { try? fileManager.moveItem(at: previous, to: destination) }
                throw error
            }
            if hadPrevious { try? fileManager.removeItem(at: previous) }
            return true
        } catch {
            try? fileManager.removeItem(at: staging)
            return false
        }
    }

    /// The identity an autosave backup is bound to: the package's `projectID`
    /// and the head generation this session last opened or published. Nil when
    /// the package has no readable manifest or no readable generation.
    static func autosaveBackupIdentity(
        of packageURL: URL
    ) -> (projectID: UUID, headGenerationID: UUID)? {
        let canonicalURL = FinalierProjectPaths.canonicalPackageURL(packageURL)
        guard FinalierProjectPaths.isPackageURL(canonicalURL),
              let projectID = (try? FinalierPackage(url: canonicalURL).readManifest())?.projectID else {
            return nil
        }
        let known = FinalierProjectRegistry.shared.state(
            for: FinalierProjectRegistry.Key(projectID: projectID, packageURL: canonicalURL)
        ).headGenerationID
        guard let headGenerationID = known
            ?? lightHead(of: canonicalURL)?.generation.generationID else {
            return nil
        }
        return (projectID, headGenerationID)
    }

    // MARK: Light, read-only metadata

    struct LightHead: Sendable {
        let generation: TaptionFinalierGeneration
        let memo: String?
        let catalog: TaptionFinalierMediaCatalog?
        let modifiedAt: Date
        let posterFrame: Int?
        let photoLibraryIdentifier: String?
    }

    /// Highest decodable generation's memo/catalog/date without recovery side
    /// effects (never quarantines, never writes). Nil when unreadable.
    static func lightHead(of packageURL: URL) -> LightHead? {
        let fileManager = FileManager.default
        let generationsURL = packageURL.appendingPathComponent(
            TaptionFinalierPackageLayout.generationsDirectoryName, isDirectory: true
        )
        guard let names = try? fileManager.contentsOfDirectory(atPath: generationsURL.path) else {
            return nil
        }
        let candidates = names.compactMap { name -> (Int, String)? in
            TaptionFinalierPackageLayout.parseGenerationDirectoryName(name).map { ($0.sequence, name) }
        }.sorted { $0.0 > $1.0 }
        for (_, name) in candidates {
            let directory = generationsURL.appendingPathComponent(name, isDirectory: true)
            guard let ledger = try? Data(contentsOf: directory.appendingPathComponent(
                    TaptionFinalierPackageLayout.generationFileName)),
                  let generation = try? TaptionFinalierGeneration.decode(ledger),
                  let settingsData = try? Data(contentsOf: directory.appendingPathComponent(
                    TaptionFinalierCanonicalFile.settings.fileName)),
                  (try? generation.verify(.settings, data: settingsData)) != nil,
                  let settingsValue = try? FinalierJSON.value(from: settingsData),
                  let settings = try? FinalierJSON.decode(FinalierSettingsDocument.self, from: settingsValue)
            else { continue }
            let catalog = (try? Data(contentsOf: directory.appendingPathComponent(
                TaptionFinalierCanonicalFile.media.fileName)))
                .flatMap { try? JSONDecoder().decode(TaptionFinalierMediaCatalog.self, from: $0) }
            return LightHead(
                generation: generation,
                memo: settings.browserMemo,
                catalog: catalog,
                modifiedAt: generation.savedAt,
                posterFrame: settings.editEnvironment.editor?.lastPlayheadFrame,
                photoLibraryIdentifier: settings.editEnvironment.media?.photoLibraryIdentifier
            )
        }
        return nil
    }

    // MARK: Copy / duplicate / conflict copy

    /// Materializes one generation of `source` (the head when `generation` is nil)
    /// as an independent package with a NEW `projectID`, one generation, and
    /// copies of its managed media. Used by duplicate, "open other version as
    /// copy", share snapshots and queue checkpoints.
    @discardableResult
    static func copyPackage(
        from source: URL,
        generation requested: TaptionFinalierGeneration? = nil,
        to destination: URL,
        environment: FinalierPackageEnvironment = FinalierPackageEnvironment(),
        isCancelled: @escaping FinalierCancellationCheck = { false }
    ) throws -> URL {
        let sourceURL = source.standardizedFileURL
        let destinationURL = FinalierProjectPaths.canonicalPackageURL(destination)
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer { if didAccess { sourceURL.stopAccessingSecurityScopedResource() } }
        let package = FinalierPackage(url: sourceURL, environment: environment)
        let projectID = try package.readManifest().projectID
        return try FinalierProjectRegistry.shared.serialize(projectID) {
            try coordinated(reading: sourceURL) {
                let generation: TaptionFinalierGeneration
                let document: TaptionFinalierDocument
                if let requested {
                    generation = requested
                    document = try loadDocument(of: requested, in: package)
                } else {
                    let opened = try package.open()
                    generation = opened.head.generation
                    document = opened.head.document
                }
                let blobs = generation.blobs.map {
                    FinalierBlobInput(role: $0.role, source: .file(package.blobURL(sha256: $0.sha256)))
                }
                let managed = document.media.records.filter { $0.mode == .managed }
                let fileManager = FileManager.default
                // Stage managed media beside the destination first so the copied
                // package never appears complete while its media is still
                // copying; cancellation and a size check guard each file.
                let stagedMedia = destinationURL.deletingLastPathComponent().appendingPathComponent(
                    ".\(destinationURL.lastPathComponent).media-\(UUID().uuidString.lowercased())", isDirectory: true
                )
                defer { try? fileManager.removeItem(at: stagedMedia) }
                if !managed.isEmpty {
                    let mediaSource = sourceURL.appendingPathComponent(
                        TaptionFinalierPackageLayout.mediaDirectoryName, isDirectory: true
                    )
                    try fileManager.createDirectory(at: stagedMedia, withIntermediateDirectories: true)
                    for record in managed {
                        guard !isCancelled() else { throw FinalierPackageError.cancelled }
                        let directory = record.mediaID.uuidString.lowercased()
                        let from = mediaSource.appendingPathComponent(directory, isDirectory: true)
                        let to = stagedMedia.appendingPathComponent(directory, isDirectory: true)
                        try fileManager.copyItem(at: from, to: to)
                        if let relative = record.relativePath {
                            let copied = stagedMedia.appendingPathComponent(
                                String(relative.dropFirst(TaptionFinalierPackageLayout.mediaDirectoryName.count + 1))
                            )
                            let size = (try? fileManager.attributesOfItem(atPath: copied.path)[.size] as? NSNumber)?.int64Value
                            guard size == record.byteSize else {
                                throw FinalierPackageError.stagingValidationFailed("managed media size \(directory)")
                            }
                        }
                    }
                    try? FinalierLocalFileSystem().markExcludedFromSync(at: stagedMedia)
                }
                // REVFIX1128 #20: the package is built at a hidden sibling, its
                // media moved in, and only then renamed to the destination, so
                // a kill between the two steps never shows a copy whose managed
                // media is missing.
                let fileSystem = environment.fileSystem
                guard !fileSystem.itemExists(at: destinationURL) else {
                    throw FinalierPackageError.destinationExists(destinationURL)
                }
                let building = destinationURL.deletingLastPathComponent().appendingPathComponent(
                    ".\(destinationURL.lastPathComponent).copying-\(UUID().uuidString.lowercased())", isDirectory: true
                )
                defer { try? fileSystem.removeItem(at: building) }
                _ = try FinalierPackage.create(
                    at: building,
                    input: FinalierGenerationInput(document: document, blobs: blobs, appBuild: appBuild),
                    environment: environment,
                    isCancelled: isCancelled
                )
                if !managed.isEmpty {
                    try fileManager.moveItem(
                        at: stagedMedia,
                        to: building.appendingPathComponent(
                            TaptionFinalierPackageLayout.mediaDirectoryName, isDirectory: true
                        )
                    )
                }
                guard !isCancelled() else { throw FinalierPackageError.cancelled }
                try fileSystem.moveItem(at: building, to: destinationURL)
                return destinationURL
            }
        }
    }

    /// Loads the document of a specific (conflict) generation directly; mirrors
    /// the package's own hash checks.
    static func loadDocument(
        of generation: TaptionFinalierGeneration,
        in package: FinalierPackage
    ) throws -> TaptionFinalierDocument {
        let directory = package.url
            .appendingPathComponent(TaptionFinalierPackageLayout.generationsDirectoryName, isDirectory: true)
            .appendingPathComponent(generation.directoryName, isDirectory: true)
        var files: [TaptionFinalierCanonicalFile: Data] = [:]
        for canonical in TaptionFinalierCanonicalFile.allCases {
            let data = try Data(contentsOf: directory.appendingPathComponent(canonical.fileName))
            try generation.verify(canonical, data: data)
            files[canonical] = data
        }
        return try TaptionFinalierDocument.decode(files: files)
    }

    // MARK: Share snapshot

    struct ShareSnapshot: Equatable, Sendable {
        let temporaryDirectoryURL: URL
        let packageURL: URL
    }

    /// Copies the head generation into a temporary package for Files/Share. The
    /// copy is independent (new `projectID`), so opening it on a device that
    /// also holds the original can never be mistaken for the same project.
    static func makeShareSnapshot(
        of url: URL,
        fileManager: FileManager = .default
    ) throws -> ShareSnapshot {
        let source = url.standardizedFileURL
        let temporary = fileManager.temporaryDirectory.appendingPathComponent(
            "FinalierShare-\(UUID().uuidString)", isDirectory: true
        )
        try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
        do {
            let destination = temporary.appendingPathComponent(
                source.lastPathComponent, isDirectory: true
            )
            try copyPackage(
                from: source,
                to: destination,
                isCancelled: { Task.isCancelled }
            )
            return ShareSnapshot(temporaryDirectoryURL: temporary, packageURL: destination)
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    // MARK: Browser memo

    /// Publishes a new generation that changes only the browser memo.
    static func updateBrowserMemo(
        of url: URL,
        to memo: String,
        environment: FinalierPackageEnvironment = FinalierPackageEnvironment()
    ) throws {
        let packageURL = url.standardizedFileURL
        let package = FinalierPackage(url: packageURL, environment: environment)
        let projectID = try package.readManifest().projectID
        try FinalierProjectRegistry.shared.serialize(projectID) {
            try coordinated(writing: packageURL) {
                let opened = try package.open()
                let value = opened.head.document.settings
                guard case .object(var object) = value else {
                    throw FinalierProjectStoreError.invalidDocument("settings")
                }
                let current: String?
                if case .string(let text)? = object["browser_memo"] { current = text } else { current = nil }
                let normalized: String? = memo.isEmpty ? nil : memo
                guard current != normalized else { return }
                object["browser_memo"] = normalized.map { .string($0) }
                let document = TaptionFinalierDocument(
                    timeline: opened.head.document.timeline,
                    subtitles: opened.head.document.subtitles,
                    settings: .object(object),
                    translations: opened.head.document.translations,
                    media: opened.head.document.media
                )
                let blobs = opened.head.generation.blobs.map {
                    FinalierBlobInput(role: $0.role, source: .file(package.blobURL(sha256: $0.sha256)))
                }
                let result = try package.publish(
                    FinalierGenerationInput(document: document, blobs: blobs, appBuild: appBuild)
                )
                FinalierProjectRegistry.shared.update(
                    FinalierProjectRegistry.Key(projectID: projectID, packageURL: packageURL)
                ) {
                    $0.memo = .some(normalized)
                    $0.headGenerationID = result.generation.generationID
                }
            }
        }
    }
}
