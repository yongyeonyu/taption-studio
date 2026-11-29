import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// Relink / Consolidate publish ONE generation that changes only `media.json`;
/// timeline, subtitles, settings and translations are byte-identical to the head.
struct FinalierMediaRelinkTests {
    private static let fps = FinalierTestSupport.fps

    private static func canonical(_ package: URL, _ generation: TaptionFinalierGeneration,
                                  _ file: TaptionFinalierCanonicalFile) throws -> Data {
        try Data(contentsOf: package.appendingPathComponent(
            "Generations/\(generation.directoryName)/\(file.fileName)"))
    }

    private static func publishWithMissingMedia(in directory: URL)
        throws -> (package: URL, head: FinalierSaveOutcome, mediaID: UUID, movedTo: URL) {
        let package = directory.appendingPathComponent("Relink.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        try Data((0..<8192).map { UInt8($0 % 251) }).write(to: original)
        let head = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)
        let catalog = try #require(FinalierProjectStore.lightHead(of: package)?.catalog)
        let record = try #require(catalog.records.first)
        // Simulate "moved elsewhere": same bytes under a new name, original gone.
        let moved = directory.appendingPathComponent("elsewhere/clip-moved.mov")
        try FileManager.default.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: original, to: moved)
        try FileManager.default.removeItem(at: original)
        return (package, head, record.mediaID, moved)
    }

    @Test func openReportsTheMissingRecordAndRelinkChangesOnlyMediaJSON() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let fixture = try Self.publishWithMissingMedia(in: directory)
        let opened = try FinalierProjectStore.open(url: fixture.package)
        #expect(opened.unresolvedMediaIDs == [fixture.mediaID.uuidString.lowercased()])

        let rate = FrameTimeQuantizer.rate(for: Self.fps)
        let probe = FinalierMediaProbe(durationFrames: 120, fpsNumerator: Int(rate.numerator),
            fpsDenominator: Int(rate.denominator), width: 1920, height: 1080)
        let relinked = try FinalierProjectStore.relinkMedia(
            packageURL: fixture.package, mediaID: fixture.mediaID, to: fixture.movedTo, probe: probe)
        #expect(relinked.outcome.generation.sequence == 2)
        #expect(relinked.warnings.isEmpty)
        for file in [TaptionFinalierCanonicalFile.timeline, .subtitles, .settings, .translations] {
            #expect(try Self.canonical(fixture.package, fixture.head.generation, file)
                == Self.canonical(fixture.package, relinked.outcome.generation, file), "\(file)")
        }
        #expect(try Self.canonical(fixture.package, fixture.head.generation, .media)
            != Self.canonical(fixture.package, relinked.outcome.generation, .media))
        let reopened = try FinalierProjectStore.open(url: fixture.package)
        #expect(reopened.generation == relinked.outcome.generation)
        #expect(reopened.unresolvedMediaIDs.isEmpty)
        let record = try #require(reopened.decoded.mediaCatalog.records.first)
        #expect(record.mediaID == fixture.mediaID && record.mode == .external)
        #expect(record.lastKnownPath == fixture.movedTo.standardizedFileURL.path)
        #expect(record.fileName == "clip-moved.mov")
        #expect(reopened.mediaURLByID[fixture.mediaID.uuidString.lowercased()]?.standardizedFileURL.path
            == fixture.movedTo.standardizedFileURL.path)
    }

    @Test func relinkRejectsDifferentFramesOrFrameRateWithoutPublishing() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let fixture = try Self.publishWithMissingMedia(in: directory)
        let rate = FrameTimeQuantizer.rate(for: Self.fps)
        let wrongLength = FinalierMediaProbe(durationFrames: 121, fpsNumerator: Int(rate.numerator),
            fpsDenominator: Int(rate.denominator), width: 1920, height: 1080)
        #expect(throws: FinalierMediaRelinkError.durationMismatch(expectedFrames: 120, foundFrames: 121)) {
            try FinalierProjectStore.relinkMedia(
                packageURL: fixture.package, mediaID: fixture.mediaID, to: fixture.movedTo, probe: wrongLength)
        }
        let wrongRate = FinalierMediaProbe(durationFrames: 120, fpsNumerator: 30, fpsDenominator: 1,
            width: 1920, height: 1080)
        #expect(throws: FinalierMediaRelinkError.self) {
            try FinalierProjectStore.relinkMedia(
                packageURL: fixture.package, mediaID: fixture.mediaID, to: fixture.movedTo, probe: wrongRate)
        }
        #expect(throws: FinalierMediaRelinkError.fileMissing("nope.mov")) {
            try FinalierProjectStore.relinkMedia(
                packageURL: fixture.package, mediaID: fixture.mediaID,
                to: directory.appendingPathComponent("nope.mov"), probe: nil)
        }
        let head = try #require(FinalierProjectStore.lightHead(of: fixture.package))
        #expect(head.generation == fixture.head.generation)
        // Same frames at the equivalent rational (60000/2002) is accepted; different size only warns.
        let equivalent = FinalierMediaProbe(durationFrames: 120, fpsNumerator: Int(rate.numerator) * 2,
            fpsDenominator: Int(rate.denominator) * 2, width: 1280, height: 720)
        let relinked = try FinalierProjectStore.relinkMedia(
            packageURL: fixture.package, mediaID: fixture.mediaID, to: fixture.movedTo, probe: equivalent)
        #expect(relinked.warnings == [.dimensionsDiffer])
    }

    @Test func consolidateCopiesOriginalsIntoThePackageAndKeepsTheOriginBookmark() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let package = directory.appendingPathComponent("Consolidate.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        let bytes = Data((0..<10_000).map { UInt8($0 % 193) })
        try bytes.write(to: original)
        let head = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)
        let before = try #require(FinalierProjectStore.lightHead(of: package)?.catalog?.records.first)
        #expect(before.mode == .external)

        var progress: [(Int, Int)] = []
        let lock = NSLock()
        let outcome = try FinalierProjectStore.consolidateMedia(packageURL: package, isCancelled: { false }) { done, total in
            lock.lock(); progress.append((done, total)); lock.unlock()
        }
        #expect(outcome.generation.sequence == 2)
        #expect(progress.map { $0.0 } == [1] && progress.map { $0.1 } == [1])
        for file in [TaptionFinalierCanonicalFile.timeline, .subtitles, .settings, .translations] {
            #expect(try Self.canonical(package, head.generation, file)
                == Self.canonical(package, outcome.generation, file), "\(file)")
        }
        let reopened = try FinalierProjectStore.open(url: package)
        let record = try #require(reopened.decoded.mediaCatalog.records.first)
        #expect(record.mediaID == before.mediaID && record.mode == .managed)
        #expect(record.originBookmark == before.bookmark)
        #expect(record.relativePath == "Media/\(before.mediaID.uuidString.lowercased())/clip.mov")
        let managed = try #require(reopened.mediaURLByID[before.mediaID.uuidString.lowercased()])
        #expect(try Data(contentsOf: managed) == bytes)
        #expect(try Data(contentsOf: original) == bytes)
        #expect(reopened.unresolvedMediaIDs.isEmpty)
        // A second consolidate has nothing left to do and publishes nothing.
        #expect(throws: FinalierMediaRelinkError.nothingToConsolidate) {
            try FinalierProjectStore.consolidateMedia(packageURL: package, isCancelled: { false })
        }
        #expect(FinalierProjectStore.lightHead(of: package)?.generation == outcome.generation)
    }

    /// REVFIX1128 #13: a Consolidate killed mid-copy left `Media/<id>/clip.mov`
    /// while the head still said external. Every later Consolidate threw
    /// `managedMediaDestinationExists` on that record.
    @Test func consolidateRecoversFromALeftoverCopyOfAKilledRun() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let package = directory.appendingPathComponent("Leftover.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        let bytes = Data((0..<6_000).map { UInt8($0 % 191) })
        try bytes.write(to: original)
        _ = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)
        let record = try #require(FinalierProjectStore.lightHead(of: package)?.catalog?.records.first)
        #expect(record.mode == .external)
        let leftover = package
            .appendingPathComponent("Media/\(record.mediaID.uuidString.lowercased())", isDirectory: true)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try Data([9, 9, 9]).write(to: leftover.appendingPathComponent(record.fileName))

        let outcome = try FinalierProjectStore.consolidateMedia(packageURL: package, isCancelled: { false })

        #expect(outcome.generation.sequence == 2)
        let reopened = try FinalierProjectStore.open(url: package)
        let managed = try #require(reopened.mediaURLByID[record.mediaID.uuidString.lowercased()])
        #expect(try Data(contentsOf: managed) == bytes)
    }

    /// REVFIX1128 #20: `copyPackage` used to create the package at the
    /// destination and move `Media` in afterwards, so a kill between the two
    /// steps left a copy whose managed media was unresolved. The copy must
    /// appear at the destination only with its media already inside.
    @Test func aCopiedPackageAppearsOnlyWithItsManagedMediaInside() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let package = directory.appendingPathComponent("Source.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        let bytes = Data((0..<7_000).map { UInt8($0 % 181) })
        try bytes.write(to: original)
        _ = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)
        _ = try FinalierProjectStore.consolidateMedia(packageURL: package, isCancelled: { false })
        let record = try #require(FinalierProjectStore.lightHead(of: package)?.catalog?.records.first)
        #expect(record.mode == .managed)

        let copyURL = directory.appendingPathComponent("Copy.finalier", isDirectory: true)
        defer {
            FinalierProjectPaths.removeWorkingSet(
                forProjectID: FinalierProjectPaths.projectID(for: copyURL), packageURL: copyURL
            )
        }
        let probe = ArrivalProbeFileSystem(watching: copyURL)
        var environment = FinalierPackageEnvironment()
        environment.fileSystem = probe
        _ = try FinalierProjectStore.copyPackage(from: package, to: copyURL, environment: environment)

        let arrivals = probe.arrivals
        #expect(!arrivals.isEmpty)
        #expect(arrivals.allSatisfy { $0 }, "the copy appeared before its Media folder was inside")
        let copied = try FinalierProjectStore.open(url: copyURL)
        let managed = try #require(copied.mediaURLByID[record.mediaID.uuidString.lowercased()])
        #expect(try Data(contentsOf: managed) == bytes)
        let hidden = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix(".Copy.finalier") }
        #expect(hidden.isEmpty)
    }
}

/// Records, for every move whose destination is the watched URL, whether the
/// item arriving there already holds a `Media` folder.
private final class ArrivalProbeFileSystem: FinalierPackageFileSystem, @unchecked Sendable {
    private let base = FinalierLocalFileSystem()
    private let watched: String
    private let lock = NSLock()
    private var recorded: [Bool] = []

    init(watching url: URL) { watched = url.lastPathComponent }

    var arrivals: [Bool] { lock.lock(); defer { lock.unlock() }; return recorded }

    func itemExists(at url: URL) -> Bool { base.itemExists(at: url) }
    func attributes(at url: URL) throws -> FinalierFileAttributes { try base.attributes(at: url) }
    func availability(at url: URL) -> FinalierFileAvailability { base.availability(at: url) }
    func availableCapacity(at url: URL) -> Int64? { base.availableCapacity(at: url) }
    func createDirectory(at url: URL) throws { try base.createDirectory(at: url) }
    func contentsOfDirectory(at url: URL) throws -> [String] { try base.contentsOfDirectory(at: url) }
    func readFile(at url: URL) throws -> Data { try base.readFile(at: url) }
    func readBytes(at url: URL, offset: Int64, length: Int) throws -> Data {
        try base.readBytes(at: url, offset: offset, length: length)
    }
    func hashFile(at url: URL, isCancelled: @Sendable () -> Bool) throws -> (sha256: String, byteSize: Int64) {
        try base.hashFile(at: url, isCancelled: isCancelled)
    }
    func writeFile(_ data: Data, to url: URL) throws { try base.writeFile(data, to: url) }
    func copyFile(from source: URL, to destination: URL, isCancelled: @Sendable () -> Bool) throws {
        try base.copyFile(from: source, to: destination, isCancelled: isCancelled)
    }
    func synchronize(at url: URL) throws { try base.synchronize(at: url) }
    func moveItem(at source: URL, to destination: URL) throws {
        if destination.lastPathComponent == watched {
            let hasMedia = FileManager.default.fileExists(
                atPath: source.appendingPathComponent(TaptionFinalierPackageLayout.mediaDirectoryName).path
            )
            lock.lock(); recorded.append(hasMedia); lock.unlock()
        }
        try base.moveItem(at: source, to: destination)
    }
    func removeItem(at url: URL) throws { try base.removeItem(at: url) }
    func setModificationDate(_ date: Date, at url: URL) throws { try base.setModificationDate(date, at: url) }
    func markExcludedFromSync(at url: URL) throws { try base.markExcludedFromSync(at: url) }
    func isExcludedFromSync(at url: URL) -> Bool { base.isExcludedFromSync(at: url) }
}

// MARK: MEDFIX1128

/// FEAT-009 open items: an audio-only file never replaces a video record, and a
/// managed record stays inside the project when it is relinked.
extension FinalierMediaRelinkTests {
    /// A real 1 s, 8 kHz mono 16-bit PCM WAV: readable, audio track, no video.
    private static func writeAudioOnlyWAV(to url: URL) throws {
        let sampleRate: UInt32 = 8_000
        let samples = Data(count: Int(sampleRate) * 2)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + samples.count))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(sampleRate); append(sampleRate * 2); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(samples.count))
        data.append(samples)
        try data.write(to: url)
    }

    private static var matchingProbe: FinalierMediaProbe {
        let rate = FrameTimeQuantizer.rate(for: fps)
        return FinalierMediaProbe(durationFrames: 120, fpsNumerator: Int(rate.numerator),
            fpsDenominator: Int(rate.denominator), width: 1920, height: 1080)
    }

    /// Publishes a project, copies its media into the package, then moves the
    /// original away. Returns the managed record's copy inside the package.
    private static func publishConsolidated(in directory: URL)
        throws -> (package: URL, head: FinalierSaveOutcome, mediaID: UUID, managedCopy: URL, movedTo: URL, bytes: Data) {
        let package = directory.appendingPathComponent("Managed.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        let bytes = Data((0..<9_000).map { UInt8($0 % 199) })
        try bytes.write(to: original)
        _ = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)
        let head = try FinalierProjectStore.consolidateMedia(packageURL: package, isCancelled: { false })
        let record = try #require(FinalierProjectStore.lightHead(of: package)?.catalog?.records.first)
        #expect(record.mode == .managed)
        let managedCopy = try #require(FinalierProjectPaths.managedMediaURL(packageURL: package, record: record))
        let moved = directory.appendingPathComponent("elsewhere/clip-moved.mov")
        try FileManager.default.createDirectory(at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: original, to: moved)
        return (package, head, record.mediaID, managedCopy, moved, bytes)
    }

    /// Negative checks: make `probeFinalierMedia` return nil again when there is
    /// no video track, or drop the `!probe.hasVideoTrack` branch of
    /// `validateReplacement`; either way this test fails.
    @Test func relinkRefusesAnAudioOnlyFileForAVideoRecordWithoutPublishing() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let fixture = try Self.publishWithMissingMedia(in: directory)
        let audioOnly = directory.appendingPathComponent("voice.wav")
        try Self.writeAudioOnlyWAV(to: audioOnly)

        let probe = await ContentViewModel.probeFinalierMedia(at: audioOnly)
        #expect(probe == .noVideoTrack)
        #expect(throws: FinalierMediaRelinkError.noVideoTrack) {
            try FinalierProjectStore.relinkMedia(
                packageURL: fixture.package, mediaID: fixture.mediaID, to: audioOnly, probe: probe)
        }
        #expect(FinalierProjectStore.lightHead(of: fixture.package)?.generation == fixture.head.generation)
        let reopened = try FinalierProjectStore.open(url: fixture.package)
        #expect(reopened.unresolvedMediaIDs == [fixture.mediaID.uuidString.lowercased()])

        let record = try #require(reopened.decoded.mediaCatalog.records.first)
        let comparison = FinalierMediaRelinkComparison.compare(
            record: record, candidateFileName: "voice.wav", candidateByteSize: 16_044,
            candidateFingerprint: nil, probe: probe)
        #expect(comparison.verdict == .rejected(.noVideoTrack))
        #expect(AppUIStrings.finalierMediaRelinkFailure(FinalierMediaRelinkError.noVideoTrack).message
            == AppUIStrings.finalierMediaRelinkRejectedNoVideoMessage)
    }

    /// Negative check: delete the `if record.mode == .managed { … return }`
    /// branch in `relinkMedia`; the record comes back `external` and this fails.
    @Test func relinkOfAManagedRecordWithAMissingCopyCopiesTheReplacementIntoThePackage() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let fixture = try Self.publishConsolidated(in: directory)
        try FileManager.default.removeItem(at: fixture.managedCopy)
        #expect(try FinalierProjectStore.open(url: fixture.package).unresolvedMediaIDs
            == [fixture.mediaID.uuidString.lowercased()])

        let relinked = try FinalierProjectStore.relinkMedia(
            packageURL: fixture.package, mediaID: fixture.mediaID, to: fixture.movedTo, probe: Self.matchingProbe)
        #expect(relinked.outcome.generation.sequence == fixture.head.generation.sequence + 1)
        for file in [TaptionFinalierCanonicalFile.timeline, .subtitles, .settings, .translations] {
            #expect(try Self.canonical(fixture.package, fixture.head.generation, file)
                == Self.canonical(fixture.package, relinked.outcome.generation, file), "\(file)")
        }
        let reopened = try FinalierProjectStore.open(url: fixture.package)
        #expect(reopened.unresolvedMediaIDs.isEmpty)
        let record = try #require(reopened.decoded.mediaCatalog.records.first)
        let id = fixture.mediaID.uuidString.lowercased()
        #expect(record.mediaID == fixture.mediaID && record.mode == .managed)
        #expect(record.relativePath == "Media/\(id)/clip-moved.mov")
        #expect(record.originBookmark != nil)
        #expect(record.lastKnownPath == fixture.movedTo.standardizedFileURL.path)
        let resolved = try #require(reopened.mediaURLByID[id])
        #expect(resolved.standardizedFileURL.path.hasPrefix(fixture.package.standardizedFileURL.path))
        #expect(try Data(contentsOf: resolved) == fixture.bytes)
        // The replacement itself is never moved or rewritten.
        #expect(try Data(contentsOf: fixture.movedTo) == fixture.bytes)
    }

    /// Negative check: delete the `managedCopyPresent` guard in `relinkMedia`;
    /// the relink then publishes a new generation and this fails.
    @Test func relinkRefusesAManagedRecordWhoseCopyIsStillInsideThePackage() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let fixture = try Self.publishConsolidated(in: directory)
        #expect(throws: FinalierMediaRelinkError.managedCopyPresent(fixture.mediaID)) {
            try FinalierProjectStore.relinkMedia(
                packageURL: fixture.package, mediaID: fixture.mediaID, to: fixture.movedTo, probe: Self.matchingProbe)
        }
        #expect(FinalierProjectStore.lightHead(of: fixture.package)?.generation == fixture.head.generation)
        let record = try #require(FinalierProjectStore.lightHead(of: fixture.package)?.catalog?.records.first)
        #expect(record.mode == .managed)
        #expect(try Data(contentsOf: fixture.managedCopy) == fixture.bytes)
        let mediaDirectory = fixture.managedCopy.deletingLastPathComponent()
        #expect(try FileManager.default.contentsOfDirectory(atPath: mediaDirectory.path) == ["clip.mov"])
    }

    /// Media Manager rows: Locate is hidden for a managed copy that is still
    /// inside the project, and shown again once that copy is missing.
    /// Negative check: make `FinalierMediaManagerItem.canRelink` return true.
    @Test func mediaManagerHidesLocateOnlyWhileTheManagedCopyExists() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let fixture = try Self.publishConsolidated(in: directory)
        let id = fixture.mediaID.uuidString.lowercased()
        func item() throws -> FinalierMediaManagerItem {
            let opened = try FinalierProjectStore.open(url: fixture.package)
            let record = try #require(opened.decoded.mediaCatalog.records.first)
            return FinalierMediaManagerItem(record: record, isResolved: !opened.unresolvedMediaIDs.contains(id),
                isReferenced: true, resolvedPath: opened.mediaURLByID[id]?.path)
        }
        let intact = try item()
        #expect(intact.mode == .managed && intact.isResolved)
        #expect(!intact.canRelink)

        try FileManager.default.removeItem(at: fixture.managedCopy)
        let missing = try item()
        #expect(missing.mode == .managed && !missing.isResolved)
        #expect(missing.canRelink)

        let externalDirectory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(externalDirectory) }
        let external = try Self.publishWithMissingMedia(in: externalDirectory)
        let externalRecord = try #require(FinalierProjectStore.lightHead(of: external.package)?.catalog?.records.first)
        #expect(FinalierMediaManagerItem(record: externalRecord, isResolved: true, isReferenced: true,
            resolvedPath: nil).canRelink)
    }
}
