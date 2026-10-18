import Foundation
import TaptionFinalierPackageIO
import TaptionProjectFormatKit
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
}
