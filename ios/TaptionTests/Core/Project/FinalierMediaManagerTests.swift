import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// Media Manager (`MEDMGR1104`): unused detection is pure, relink comparison
/// never accepts a wrong asset silently, a cancelled copy leaves the catalog
/// unchanged, and reference removal never touches a source file on disk.
struct FinalierMediaManagerTests {
    private static let fps = FinalierTestSupport.fps

    private static func clip(_ id: String, sourceRef: String?, isDeleted: Bool = false)
        -> TaptionFinalierTimelineClipRecord {
        TaptionFinalierTimelineClipRecord(
            id: id, trackID: "v1", trackType: "video", trackOrder: 0, order: 0, kind: "video",
            sourceInstanceID: "instance-\(id)", sourceRef: sourceRef, displayName: id,
            timelineStartFrame: 0, timelineEndFrame: 120, sourceStartFrame: 0, sourceEndFrame: 120,
            sourceMediaFrameCount: 120, sourceFPS: TaptionFinalierRationalRate(numerator: 30000, denominator: 1001),
            sourceWidth: 1920, sourceHeight: 1080, isDeleted: isDeleted
        )
    }

    private static func externalRecord(for url: URL, mediaID: UUID = UUID(), frames: Int = 120)
        -> TaptionFinalierMediaRecord {
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
        let fingerprint = FinalierMediaCatalogBuilder.fingerprint(at: url, size: size)
            ?? TaptionFinalierMediaFingerprint(byteSize: size, head: Data(), tail: Data())
        let rate = FrameTimeQuantizer.rate(for: fps)
        return TaptionFinalierMediaRecord(
            mediaID: mediaID, mode: .external, fileName: url.lastPathComponent, byteSize: size,
            bookmark: FinalierMediaBookmarks.makeBookmark(for: url) ?? FinalierMediaBookmarks.pathHint(for: url),
            lastKnownPath: url.path, fingerprint: fingerprint, durationFrames: frames,
            fpsNumerator: Int(rate.numerator), fpsDenominator: Int(rate.denominator), width: 1920, height: 1080
        )
    }

    /// Appends records to the head catalog through the public package API only
    /// (the app's save path would drop an unreferenced external record).
    private static func appendRecords(_ records: [TaptionFinalierMediaRecord], to packageURL: URL) throws {
        let package = FinalierPackage(url: packageURL)
        let opened = try package.open()
        var document = opened.head.document
        document.media.records.append(contentsOf: records)
        let blobs = opened.head.generation.blobs.map {
            FinalierBlobInput(role: $0.role, source: .file(package.blobURL(sha256: $0.sha256)))
        }
        _ = try package.publish(FinalierGenerationInput(document: document, blobs: blobs, appBuild: "test"))
    }

    private static func canonical(_ package: URL, _ generation: TaptionFinalierGeneration,
                                  _ file: TaptionFinalierCanonicalFile) throws -> Data {
        try Data(contentsOf: package.appendingPathComponent(
            "Generations/\(generation.directoryName)/\(file.fileName)"))
    }

    // MARK: Unused detection

    @Test func unusedDetectionFlagsOnlyRecordsNoClipReferences() throws {
        let used = UUID(), deletedButKept = UUID(), unused = UUID()
        let make = { (id: UUID, mode: TaptionFinalierMediaRecord.Mode) in
            TaptionFinalierMediaRecord(
                mediaID: id, mode: mode, fileName: "a.mov", byteSize: 0,
                bookmark: mode == .external ? Data([1]) : nil,
                relativePath: mode == .managed
                    ? TaptionFinalierPackageLayout.managedMediaRelativePath(mediaID: id, fileName: "a.mov") : nil,
                fingerprint: TaptionFinalierMediaFingerprint(byteSize: 0, head: Data(), tail: Data())
            )
        }
        let catalog = TaptionFinalierMediaCatalog(records: [
            make(used, .external), make(deletedButKept, .managed), make(unused, .external)
        ])
        let clips = [
            Self.clip("c1", sourceRef: used.uuidString.uppercased()),
            Self.clip("c2", sourceRef: deletedButKept.uuidString.lowercased(), isDeleted: true),
            Self.clip("c3", sourceRef: nil)
        ]
        #expect(FinalierMediaInventory.referencedMediaIDs(clips: clips)
            == [used.uuidString.lowercased(), deletedButKept.uuidString.lowercased()])
        #expect(FinalierMediaInventory.unusedRecords(catalog: catalog, clips: clips).map(\.mediaID) == [unused])
        #expect(FinalierMediaInventory.unusedRecords(catalog: catalog, clips: []).count == 3)
    }

    // MARK: Comparison verdicts

    @Test func comparisonRejectsAWrongLengthWithoutWarnings() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let file = directory.appendingPathComponent("clip.mov")
        try Data(repeating: 7, count: 4096).write(to: file)
        let record = Self.externalRecord(for: file)
        let rate = FrameTimeQuantizer.rate(for: Self.fps)
        let compared = FinalierMediaRelinkComparison.compare(
            record: record, candidateFileName: "clip.mov", candidateByteSize: 4096,
            candidateFingerprint: record.fingerprint,
            probe: FinalierMediaProbe(durationFrames: 121, fpsNumerator: Int(rate.numerator),
                                      fpsDenominator: Int(rate.denominator), width: 1920, height: 1080)
        )
        #expect(compared.verdict == .rejected(.durationMismatch(expectedFrames: 120, foundFrames: 121)))
        #expect(compared.fields.first { $0.name == .duration }?.matches == false)
        #expect(compared.fields.first { $0.name == .fileName }?.matches == true)
        let wrongRate = FinalierMediaRelinkComparison.compare(
            record: record, candidateFileName: "clip.mov", candidateByteSize: 4096,
            candidateFingerprint: record.fingerprint,
            probe: FinalierMediaProbe(durationFrames: 120, fpsNumerator: 30, fpsDenominator: 1, width: 1920, height: 1080)
        )
        guard case .rejected(.frameRateMismatch) = wrongRate.verdict else {
            Issue.record("expected frame-rate rejection, got \(wrongRate.verdict)")
            return
        }
    }

    @Test func comparisonNeedsConfirmationForEveryNonFatalDifference() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let file = directory.appendingPathComponent("clip.mov")
        try Data(repeating: 7, count: 4096).write(to: file)
        let record = Self.externalRecord(for: file)
        let rate = FrameTimeQuantizer.rate(for: Self.fps)
        let identicalProbe = FinalierMediaProbe(durationFrames: 120, fpsNumerator: Int(rate.numerator),
                                                fpsDenominator: Int(rate.denominator), width: 1920, height: 1080)
        let clean = FinalierMediaRelinkComparison.compare(
            record: record, candidateFileName: "clip.mov", candidateByteSize: 4096,
            candidateFingerprint: record.fingerprint, probe: identicalProbe)
        #expect(clean.verdict == .clean)
        #expect(clean.fields.allSatisfy { $0.matches == true })

        let otherBytes = TaptionFinalierMediaFingerprint(byteSize: 5000, head: Data([1]), tail: Data([2]))
        let differing = FinalierMediaRelinkComparison.compare(
            record: record, candidateFileName: "renamed.mov", candidateByteSize: 5000,
            candidateFingerprint: otherBytes,
            probe: FinalierMediaProbe(durationFrames: 120, fpsNumerator: Int(rate.numerator) * 2,
                                      fpsDenominator: Int(rate.denominator) * 2, width: 1280, height: 720))
        #expect(differing.verdict == .needsConfirmation([.fileNameDiffers, .dimensionsDiffer, .contentDiffers]))
        #expect(differing.fields.first { $0.name == .frameRate }?.matches == true)
        #expect(differing.fields.first { $0.name == .geometry }?.candidate == "1280 x 720")

        // Audio-only / unreadable probe: the store would accept it unvalidated,
        // so the Media Manager asks first instead of relinking silently.
        let noProbe = FinalierMediaRelinkComparison.compare(
            record: record, candidateFileName: "clip.mov", candidateByteSize: 4096,
            candidateFingerprint: record.fingerprint, probe: nil)
        #expect(noProbe.verdict == .needsConfirmation([.probeUnavailable]))
        #expect(noProbe.fields.first { $0.name == .duration }?.matches == nil)
    }

    // MARK: Cancelled copy

    @MainActor
    @Test func aFailedSaveRefusesTheCopyWithNothingWritten() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let package = directory.appendingPathComponent("Refuse.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        try Data((0..<10_000).map { UInt8($0 % 193) }).write(to: original)
        _ = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)
        let before = try #require(FinalierProjectStore.lightHead(of: package))

        var saveCalls = 0
        var reopened = 0
        let coordinator = FinalierMediaManagerCoordinator()
        coordinator.dependencies = FinalierMediaManagerCoordinator.Dependencies(
            probe: { _ in nil },
            projectChanged: { _ in reopened += 1 },
            saveBeforeChange: { _ in
                saveCalls += 1
                return nil
            }
        )
        coordinator.present(packageURL: package)
        for _ in 0..<200 where coordinator.state?.isBusy != false {
            try await Task.sleep(for: .milliseconds(10))
        }
        coordinator.copyIntoProject()
        for _ in 0..<200 where coordinator.state?.message != AppUIStrings.finalierMediaManagerSaveFailedMessage {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(saveCalls == 1)
        #expect(reopened == 0)
        #expect(coordinator.state?.message == AppUIStrings.finalierMediaManagerSaveFailedMessage)
        let after = try #require(FinalierProjectStore.lightHead(of: package))
        #expect(after.generation == before.generation)
        #expect(after.catalog?.records.first?.mode == .external)
    }

    @MainActor
    @Test func aSavedProjectCopiesAfterTheSave() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let package = directory.appendingPathComponent("Copy.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        try Data((0..<10_000).map { UInt8($0 % 193) }).write(to: original)
        _ = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)

        var modeSeenBySave: TaptionFinalierMediaRecord.Mode?
        var reopened = 0
        let coordinator = FinalierMediaManagerCoordinator()
        coordinator.dependencies = FinalierMediaManagerCoordinator.Dependencies(
            probe: { _ in nil },
            projectChanged: { _ in reopened += 1 },
            saveBeforeChange: { url in
                modeSeenBySave = FinalierProjectStore.lightHead(of: package)?.catalog?.records.first?.mode
                return url
            }
        )
        coordinator.present(packageURL: package)
        for _ in 0..<200 where coordinator.state?.isBusy != false {
            try await Task.sleep(for: .milliseconds(10))
        }
        coordinator.copyIntoProject()
        for _ in 0..<500 where reopened == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(modeSeenBySave == .external)
        #expect(reopened == 1)
        #expect(FinalierProjectStore.lightHead(of: package)?.catalog?.records.first?.mode == .managed)
    }

    /// Saving a project opened from outside the library creates its copy, so the
    /// change must land in the package the editor now has open.
    @MainActor
    @Test func aCopyFollowsTheProjectToTheSavedPackage() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let opened = directory.appendingPathComponent("Opened.finalier", isDirectory: true)
        let saved = directory.appendingPathComponent("Saved.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        try Data((0..<10_000).map { UInt8($0 % 193) }).write(to: original)
        _ = try FinalierTestSupport.publishProject(at: opened, text: "one", mediaURL: original)
        _ = try FinalierTestSupport.publishProject(at: saved, text: "one", mediaURL: original)

        var reopenedURLs: [URL] = []
        let coordinator = FinalierMediaManagerCoordinator()
        coordinator.dependencies = FinalierMediaManagerCoordinator.Dependencies(
            probe: { _ in nil },
            projectChanged: { reopenedURLs.append($0) },
            saveBeforeChange: { _ in saved }
        )
        coordinator.present(packageURL: opened)
        for _ in 0..<200 where coordinator.state?.isBusy != false {
            try await Task.sleep(for: .milliseconds(10))
        }
        coordinator.copyIntoProject()
        for _ in 0..<500 where reopenedURLs.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(reopenedURLs == [saved])
        #expect(FinalierProjectStore.lightHead(of: saved)?.catalog?.records.first?.mode == .managed)
        #expect(FinalierProjectStore.lightHead(of: opened)?.catalog?.records.first?.mode == .external)
    }

    @Test func cancelledCopyLeavesCatalogAndOriginalUnchanged() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let package = directory.appendingPathComponent("Cancel.finalier", isDirectory: true)
        let original = directory.appendingPathComponent("clip.mov")
        let bytes = Data((0..<10_000).map { UInt8($0 % 193) })
        try bytes.write(to: original)
        let head = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: original)
        let before = try #require(FinalierProjectStore.lightHead(of: package))
        let mediaBefore = try Self.canonical(package, head.generation, .media)

        var progressCalls = 0
        let lock = NSLock()
        #expect(throws: FinalierPackageError.cancelled) {
            try FinalierProjectStore.consolidateMedia(packageURL: package, isCancelled: { true }) { _, _ in
                lock.lock(); progressCalls += 1; lock.unlock()
            }
        }
        #expect(progressCalls == 0)
        let after = try #require(FinalierProjectStore.lightHead(of: package))
        #expect(after.generation == before.generation)
        #expect(try Self.canonical(package, after.generation, .media) == mediaBefore)
        #expect(after.catalog?.records.first?.mode == .external)
        #expect(!FileManager.default.fileExists(
            atPath: package.appendingPathComponent(TaptionFinalierPackageLayout.mediaDirectoryName).path))
        #expect(try Data(contentsOf: original) == bytes)
    }

    // MARK: Reference removal

    @Test func removalDropsOnlyTheReferenceAndNeverTheSourceFile() throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let package = directory.appendingPathComponent("Remove.finalier", isDirectory: true)
        let used = directory.appendingPathComponent("used.mov")
        try Data(repeating: 1, count: 2048).write(to: used)
        let head = try FinalierTestSupport.publishProject(at: package, text: "one", mediaURL: used)
        let usedRecord = try #require(FinalierProjectStore.lightHead(of: package)?.catalog?.records.first)

        let stray = directory.appendingPathComponent("stray.mov")
        let strayBytes = Data(repeating: 2, count: 3072)
        try strayBytes.write(to: stray)
        let strayRecord = Self.externalRecord(for: stray)
        let orphanManagedID = UUID()
        let orphanManaged = TaptionFinalierMediaRecord(
            mediaID: orphanManagedID, mode: .managed, fileName: "orphan.mov", byteSize: 0,
            relativePath: TaptionFinalierPackageLayout.managedMediaRelativePath(mediaID: orphanManagedID, fileName: "orphan.mov"),
            fingerprint: TaptionFinalierMediaFingerprint(byteSize: 0, head: Data(), tail: Data())
        )
        try Self.appendRecords([strayRecord, orphanManaged], to: package)
        let seeded = try #require(FinalierProjectStore.lightHead(of: package))
        #expect(seeded.catalog?.records.count == 3)

        let opened = try FinalierProjectStore.open(url: package)
        let unused = FinalierMediaInventory.unusedRecords(catalog: opened.decoded.mediaCatalog, clips: opened.decoded.timeline.clips)
        #expect(Set(unused.map(\.mediaID)) == [strayRecord.mediaID, orphanManagedID])
        let items = FinalierMediaManagerCoordinator.items(from: opened)
        #expect(items.first { $0.mediaID == usedRecord.mediaID }?.isReferenced == true)
        #expect(items.first { $0.mediaID == strayRecord.mediaID }.map { $0.isReferenced == false && $0.isResolved && $0.canRemoveReference } == true)
        #expect(items.first { $0.mediaID == orphanManagedID }.map { !$0.isReferenced && !$0.isResolved && !$0.canRemoveReference } == true)

        // Referenced and managed records are refused before anything is published.
        #expect(throws: FinalierMediaRelinkError.recordReferenced(usedRecord.mediaID)) {
            try FinalierProjectStore.removeUnreferencedMediaRecords(packageURL: package, mediaIDs: [usedRecord.mediaID])
        }
        #expect(throws: FinalierMediaRelinkError.managedRemovalUnsupported(orphanManagedID)) {
            try FinalierProjectStore.removeUnreferencedMediaRecords(packageURL: package, mediaIDs: [orphanManagedID])
        }
        #expect(throws: FinalierMediaRelinkError.recordReferenced(usedRecord.mediaID)) {
            try FinalierProjectStore.removeUnreferencedMediaRecords(
                packageURL: package, mediaIDs: [strayRecord.mediaID, usedRecord.mediaID])
        }
        #expect(try #require(FinalierProjectStore.lightHead(of: package)).generation == seeded.generation)

        let outcome = try FinalierProjectStore.removeUnreferencedMediaRecords(packageURL: package, mediaIDs: [strayRecord.mediaID])
        #expect(outcome.generation.sequence == seeded.generation.sequence + 1)
        for file in [TaptionFinalierCanonicalFile.timeline, .subtitles, .settings, .translations] {
            #expect(try Self.canonical(package, head.generation, file)
                == Self.canonical(package, outcome.generation, file), "\(file)")
        }
        let reopened = try FinalierProjectStore.open(url: package)
        #expect(Set(reopened.decoded.mediaCatalog.records.map(\.mediaID)) == [usedRecord.mediaID, orphanManagedID])
        #expect(FileManager.default.fileExists(atPath: stray.path))
        #expect(try Data(contentsOf: stray) == strayBytes)
        #expect(FileManager.default.fileExists(atPath: used.path))
    }
}
