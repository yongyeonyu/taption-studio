import Foundation
import TaptionProjectFormatKit

public typealias FinalierCancellationCheck = @Sendable () -> Bool

/// Injectable environment: file system, clock, id source and policy numbers.
public struct FinalierPackageEnvironment: Sendable {
    public var fileSystem: any FinalierPackageFileSystem
    public var now: @Sendable () -> Date
    public var makeUUID: @Sendable () -> UUID
    /// Unreferenced blobs and `.staging` entries are removed only after this age.
    public var gracePeriod: TimeInterval
    /// Ancestors kept behind each head.
    public var retainedAncestors: Int
    /// Required free space = new bytes x factor + margin.
    public var storageFactor: Double
    public var storageMarginBytes: Int64

    public init(
        fileSystem: any FinalierPackageFileSystem = FinalierLocalFileSystem(),
        now: @escaping @Sendable () -> Date = { Date() },
        makeUUID: @escaping @Sendable () -> UUID = { UUID() },
        gracePeriod: TimeInterval = 24 * 3600,
        retainedAncestors: Int = 2,
        storageFactor: Double = 1.25,
        storageMarginBytes: Int64 = 32 * 1_048_576
    ) {
        self.fileSystem = fileSystem
        self.now = now
        self.makeUUID = makeUUID
        self.gracePeriod = gracePeriod
        self.retainedAncestors = retainedAncestors
        self.storageFactor = storageFactor
        self.storageMarginBytes = storageMarginBytes
    }
}

public struct FinalierBlobInput: Sendable {
    public enum Source: Sendable {
        case data(Data)
        /// Streamed; the file is not loaded into memory.
        case file(URL)
    }

    public var role: String
    public var source: Source

    public init(role: String, source: Source) {
        self.role = role
        self.source = source
    }
}

public struct FinalierGenerationInput: Sendable {
    public var document: TaptionFinalierDocument
    public var blobs: [FinalierBlobInput]
    public var appBuild: String

    public init(document: TaptionFinalierDocument, blobs: [FinalierBlobInput] = [], appBuild: String) {
        self.document = document
        self.blobs = blobs
        self.appBuild = appBuild
    }
}

public struct FinalierLoadedGeneration: Sendable, Equatable {
    public var generation: TaptionFinalierGeneration
    public var document: TaptionFinalierDocument
    public var directoryURL: URL
}

public struct FinalierQuarantineRecord: Sendable, Equatable {
    public var directoryName: String
    public var reason: String
    public var quarantineURL: URL
}

public struct FinalierOpenResult: Sendable, Equatable {
    public var manifest: TaptionFinalierPackageManifest
    public var head: FinalierLoadedGeneration
    /// Other valid leaf generations (sibling heads). Never merged or pruned
    /// silently; the app surfaces them and the user decides.
    public var conflictHeads: [TaptionFinalierGeneration]
    /// Rejected during this call (reported once; they are no longer in `Generations/`).
    public var quarantined: [FinalierQuarantineRecord]
    /// Invalid generations older than the head; left untouched, removed by `maintain()`.
    public var ignoredInvalidOlder: [String]
    /// Newer invalid generations whose move to `Quarantine/` failed (read-only
    /// location); still in `Generations/`, never read as truth, retried next open.
    public var quarantineFailed: [String] = []
}

public struct FinalierMaintenanceReport: Sendable, Equatable {
    public var removedGenerationIDs: [UUID] = []
    public var removedBlobSHA256: [String] = []
    public var removedStagingEntries: [String] = []
    public var retainedConflictHeadIDs: [UUID] = []
}

public struct FinalierPublishResult: Sendable, Equatable {
    public var generation: TaptionFinalierGeneration
    public var directoryURL: URL
    public var quarantined: [FinalierQuarantineRecord]
    public var conflictHeads: [TaptionFinalierGeneration]
    /// Pruning/GC run after the commit; its failure never un-publishes.
    public var maintenance: FinalierMaintenanceReport?
    public var maintenanceFailure: String?
}

public struct FinalierManagedMediaRequest: Sendable {
    public var sourceURL: URL
    public var mediaID: UUID
    public var fileName: String
    public var originBookmark: Data?
    public var lastKnownPath: String?
    public var durationFrames: Int?
    public var fpsNumerator: Int?
    public var fpsDenominator: Int?
    public var width: Int?
    public var height: Int?

    public init(
        sourceURL: URL, mediaID: UUID = UUID(), fileName: String? = nil,
        originBookmark: Data? = nil, lastKnownPath: String? = nil,
        durationFrames: Int? = nil, fpsNumerator: Int? = nil, fpsDenominator: Int? = nil,
        width: Int? = nil, height: Int? = nil
    ) {
        self.sourceURL = sourceURL
        self.mediaID = mediaID
        self.fileName = fileName ?? sourceURL.lastPathComponent
        self.originBookmark = originBookmark
        self.lastKnownPath = lastKnownPath
        self.durationFrames = durationFrames
        self.fpsNumerator = fpsNumerator
        self.fpsDenominator = fpsDenominator
        self.width = width
        self.height = height
    }
}
