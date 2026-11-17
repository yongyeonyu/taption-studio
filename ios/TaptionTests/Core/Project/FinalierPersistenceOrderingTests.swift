import CoreGraphics
import Foundation
import TaptionCoreEngine
import FinalierPackageIO
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// REVPERF117: save ordering, working-set debris and large-project timings of
/// the `.finalier` store.
@Suite(.serialized)
struct FinalierPersistenceOrderingTests {
    private static let rate = 30_000.0 / 1_001.0

    private struct Fixture {
        let root: URL
        let packageURL: URL
        let sourceURL: URL

        func cleanup() {
            FinalierProjectPaths.removeWorkingSet(
                forProjectID: FinalierProjectPaths.projectID(for: packageURL),
                packageURL: packageURL
            )
            try? FileManager.default.removeItem(at: root)
        }
    }

    private func makeFixture(named name: String) throws -> Fixture {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FinalierOrdering-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source.mov")
        try Data((0..<4096).map { UInt8($0 % 251) }).write(to: source)
        return Fixture(
            root: root,
            packageURL: root.appendingPathComponent("\(name).finalier", isDirectory: true),
            sourceURL: source
        )
    }

    private func clip(
        _ id: String, order: Int, start: Int, end: Int, source: URL, sourceStart: Int = 0
    ) -> AISSProjectMappedClip {
        let rate = Self.rate
        let length = end - start
        return AISSProjectMappedClip(
            id: id, order: order, kind: .video, sourceURL: source, displayName: id,
            timelineStartFrame: start, timelineEndFrame: end,
            timelineStart: FrameClockSync.time(for: start, fps: rate),
            timelineEnd: FrameClockSync.time(for: end, fps: rate),
            sourceFrameCount: length,
            sourceDuration: FrameClockSync.time(for: length, fps: rate),
            sourceStartFrame: sourceStart, sourceEndFrame: sourceStart + length,
            sourceMediaFrameCount: 60_000, fps: rate,
            sourceSize: CGSize(width: 1920, height: 1080), sourceInstanceID: "instance-\(id)"
        )
    }

    private func snapshot(
        _ fixture: Fixture,
        subtitles: [SubtitleSegment],
        clips: [AISSProjectMappedClip],
        packageExistedAtCapture: Bool
    ) -> TaptionFinalierSaveSnapshot {
        TaptionFinalierSaveSnapshot(
            destinationURL: fixture.packageURL,
            subtitles: subtitles,
            clips: clips,
            fps: Self.rate,
            totalFrames: max(
                clips.map(\.timelineEndFrame).max() ?? 0,
                FrameClockSync.maxUpperFrame(for: subtitles, fps: Self.rate)
            ),
            environment: TaptionEditEnvironment(
                editor: TaptionEditEnvironment.EditorState(lastPlayheadFrame: 0),
                media: TaptionEditEnvironment.MediaIdentity(
                    mediaSource: "file", photoLibraryIdentifier: nil, securityScopedBookmarkBase64: nil
                )
            ),
            styleSettings: SubtitleStyleSettings(),
            packageExistedAtCapture: packageExistedAtCapture
        )
    }

    private func oneSubtitle(_ text: String) -> [SubtitleSegment] {
        [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 10, fps: Self.rate),
                end: FrameClockSync.time(for: 40, fps: Self.rate),
                text: text
            )
        ]
    }

    /// Holds the first publish of one package at its entry, the way a
    /// preempted save thread would be held, until released (or 5 s).
    private final class EntryGate: @unchecked Sendable {
        private let lock = NSLock()
        private var path: String?
        private var didHold = false
        let holding = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)

        func arm(_ packageURL: URL) {
            lock.lock()
            path = FinalierProjectPaths.canonicalPackageURL(packageURL).path
            didHold = false
            lock.unlock()
        }

        func enter(_ packageURL: URL) {
            lock.lock()
            let hold = !didHold && packageURL.path == path
            if hold { didHold = true }
            lock.unlock()
            guard hold else { return }
            holding.signal()
            _ = release.wait(timeout: .now() + 5)
        }
    }

    private func headText(_ url: URL) throws -> String? {
        try FinalierProjectStore.open(url: url).decoded.subtitles.records.first?.text
    }

    private func waitForSignal(_ semaphore: DispatchSemaphore) async -> Bool {
        await Task.detached { semaphore.wait(timeout: .now() + 5) == .success }.value
    }

    // MARK: Save ordering

    /// The older-captured save is held before the project lock. With one
    /// detached task per save (the previous save path) the newer save commits
    /// first and the older one then becomes the head; the capture-ordered path
    /// commits the newer snapshot last.
    @MainActor
    @Test func overlappingSavesCommitInCaptureOrderWhereDetachedSavesDidNot() async throws {
        let gate = EntryGate()
        FinalierProjectStore.publishWillSerializeObserver = { gate.enter($0) }
        defer { FinalierProjectStore.publishWillSerializeObserver = nil }

        // Control: the previous detached pattern reproduces the inversion.
        let control = try makeFixture(named: "DetachedOrder")
        defer { control.cleanup() }
        let controlClips = [clip("clip-a", order: 0, start: 0, end: 120, source: control.sourceURL)]
        try FinalierProjectStore.publish(
            snapshot: snapshot(control, subtitles: oneSubtitle("initial"), clips: controlClips, packageExistedAtCapture: false)
        )
        let controlOlder = snapshot(control, subtitles: oneSubtitle("older"), clips: controlClips, packageExistedAtCapture: true)
        let controlNewer = snapshot(control, subtitles: oneSubtitle("newer"), clips: controlClips, packageExistedAtCapture: true)
        gate.arm(control.packageURL)
        let detachedOlder = Task.detached { try FinalierProjectStore.publish(snapshot: controlOlder) }
        #expect(await waitForSignal(gate.holding))
        let detachedNewer = Task.detached { try FinalierProjectStore.publish(snapshot: controlNewer) }
        let newerFirst = try await detachedNewer.value
        gate.release.signal()
        let olderLast = try await detachedOlder.value
        #expect(olderLast.generation.sequence > newerFirst.generation.sequence)
        #expect(try headText(control.packageURL) == "older")

        // Fix: the same hold cannot let the newer save overtake.
        let fixture = try makeFixture(named: "CaptureOrder")
        defer { fixture.cleanup() }
        let clips = [clip("clip-a", order: 0, start: 0, end: 120, source: fixture.sourceURL)]
        try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: oneSubtitle("initial"), clips: clips, packageExistedAtCapture: false)
        )
        let older = snapshot(fixture, subtitles: oneSubtitle("older"), clips: clips, packageExistedAtCapture: true)
        let newer = snapshot(fixture, subtitles: oneSubtitle("newer"), clips: clips, packageExistedAtCapture: true)
        gate.arm(fixture.packageURL)
        let orderedOlder = Task { @MainActor in try await FinalierProjectStore.publishInCaptureOrder(snapshot: older) }
        #expect(await waitForSignal(gate.holding))
        var newerSubmitted = false
        let orderedNewer = Task { @MainActor in
            newerSubmitted = true
            // Enters the package queue synchronously, in this same main-actor job.
            return try await FinalierProjectStore.publishInCaptureOrder(snapshot: newer)
        }
        for _ in 0..<250 where !newerSubmitted {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(newerSubmitted)
        gate.release.signal()
        let olderOutcome = try await orderedOlder.value
        let newerOutcome = try await orderedNewer.value
        #expect(newerOutcome.generation.sequence > olderOutcome.generation.sequence)
        #expect(newerOutcome.generation.parentGenerationIDs == [olderOutcome.generation.generationID])
        #expect(try headText(fixture.packageURL) == "newer")
    }

    // MARK: Working-set debris

    /// A rebuild or swap killed between its renames leaves `.new-`/`.old-`/
    /// `.adopt-` copies beside the working set. The next open (and a delete)
    /// removes them; another project's copies and unknown names stay.
    @Test func openAndDeleteRemoveWorkingSetDebrisOfThatProjectOnly() throws {
        let fixture = try makeFixture(named: "Debris")
        defer { fixture.cleanup() }
        let clips = [clip("clip-a", order: 0, start: 0, end: 120, source: fixture.sourceURL)]
        try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: oneSubtitle("debris"), clips: clips, packageExistedAtCapture: false)
        )
        let working = FinalierProjectPaths.workingDirectory(for: fixture.packageURL)
        let parent = working.deletingLastPathComponent()
        let name = working.lastPathComponent
        let fileManager = FileManager.default

        func makeDirectory(_ directoryName: String) throws -> URL {
            let url = parent.appendingPathComponent(directoryName, isDirectory: true)
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(repeating: 7, count: 1_024).write(to: url.appendingPathComponent("blob.bin"))
            return url
        }
        func makeDebris() throws -> [URL] {
            try ["new", "old", "adopt"].map { try makeDirectory(".\(name).\($0)-\(UUID().uuidString)") }
        }

        var debris = try makeDebris()
        let otherProject = try makeDirectory(".00000000-0000-0000-0000-000000000000-deadbeef.new-\(UUID().uuidString)")
        let unknownMarker = try makeDirectory(".\(name).keep-\(UUID().uuidString)")
        defer {
            try? fileManager.removeItem(at: otherProject)
            try? fileManager.removeItem(at: unknownMarker)
        }

        let opened = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(opened.decoded.subtitles.records.first?.text == "debris")
        #expect(fileManager.fileExists(atPath: working.path))
        #expect(debris.allSatisfy { !fileManager.fileExists(atPath: $0.path) })
        #expect(fileManager.fileExists(atPath: otherProject.path))
        #expect(fileManager.fileExists(atPath: unknownMarker.path))

        debris = try makeDebris()
        FinalierProjectPaths.removeWorkingSet(
            forProjectID: opened.projectID,
            packageURL: fixture.packageURL
        )
        #expect(!fileManager.fileExists(atPath: working.path))
        #expect(debris.allSatisfy { !fileManager.fileExists(atPath: $0.path) })
        #expect(fileManager.fileExists(atPath: otherProject.path))
    }

    // MARK: Large-project timings

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }

    private static func milliseconds(_ body: () throws -> Void) rethrows -> Double {
        let start = ProcessInfo.processInfo.systemUptime
        try body()
        return (ProcessInfo.processInfo.systemUptime - start) * 1_000
    }

    /// 31-minute 29.97 fps timeline, 3,000 subtitles, 40 clips and a 64 MiB
    /// working-set blob. Prints the medians the REVPERF117 report quotes and
    /// proves the frame records survive save -> open exactly.
    @Test func largeProjectOpenSaveTimingsAndLosslessFrames() throws {
        let fixture = try makeFixture(named: "Large")
        defer { fixture.cleanup() }
        let framesPerSubtitle = 18
        let gapFrames = 1
        let subtitles: [SubtitleSegment] = (0..<3_000).map { index in
            let start = index * (framesPerSubtitle + gapFrames) + 7
            return SubtitleSegment(
                index: index + 1,
                start: FrameClockSync.time(for: start, fps: Self.rate),
                end: FrameClockSync.time(for: start + framesPerSubtitle, fps: Self.rate),
                text: "Line \(index) — 자막 \(index)",
                speaker: index.isMultiple(of: 2) ? "00" : "01"
            )
        }
        let clipLength = 1_400
        let clips = (0..<40).map {
            clip("clip-\($0)", order: $0, start: $0 * clipLength, end: ($0 + 1) * clipLength,
                 source: fixture.sourceURL, sourceStart: $0 * 37)
        }
        try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: subtitles, clips: clips, packageExistedAtCapture: false)
        )

        // Saved frame records, then the same records after open: identical.
        let savedRecords = ContentViewModel.timelineSubtitleFrameRecords(from: subtitles, fps: Self.rate)
        guard case .opened(let firstPlan, _) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("large project did not open")
            return
        }
        let reopenedRecords = ContentViewModel.timelineSubtitleFrameRecords(
            from: firstPlan.importedSubtitles, fps: firstPlan.fps
        )
        #expect(firstPlan.fps == FrameClockSync.normalizeFPS(Self.rate))
        #expect(reopenedRecords.map(\.startFrame) == savedRecords.map(\.startFrame))
        #expect(reopenedRecords.map(\.endFrame) == savedRecords.map(\.endFrame))
        #expect(firstPlan.importedSubtitles.map(\.id) == subtitles.map(\.id))
        #expect(firstPlan.clips.map(\.timelineStartFrame) == clips.map(\.timelineStartFrame))
        #expect(firstPlan.clips.map(\.sourceStartFrame) == clips.map(\.sourceStartFrame))
        #expect(firstPlan.clips.map(\.sourceEndFrame) == clips.map(\.sourceEndFrame))

        // A large blob-class asset in the working set (enhanced audio class).
        let working = try FinalierProjectPaths.ensureWorkingDirectory(for: fixture.packageURL)
        let blobDirectory = working.appendingPathComponent("AudioEnhancement", isDirectory: true)
        try FileManager.default.createDirectory(at: blobDirectory, withIntermediateDirectories: true)
        let blob = Data((0..<(64 * 1_048_576)).lazy.map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try blob.write(to: blobDirectory.appendingPathComponent("enhanced.caf"))

        let resave = snapshot(fixture, subtitles: subtitles, clips: clips, packageExistedAtCapture: true)
        try FinalierProjectStore.publish(snapshot: resave) // first save copies the blob in

        var openMS: [Double] = []
        var saveMS: [Double] = []
        var identityMS: [Double] = []
        for _ in 0..<5 {
            openMS.append(try Self.milliseconds {
                guard case .opened = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
                    throw CocoaError(.fileReadUnknown)
                }
            })
            saveMS.append(try Self.milliseconds { try FinalierProjectStore.publish(snapshot: resave) })
            identityMS.append(Self.milliseconds {
                _ = FinalierProjectStore.autosaveBackupIdentity(of: fixture.packageURL)
            })
        }
        print(
            "REVPERF117_TIMING large_project_open_resolve_ms=\(Self.median(openMS))"
                + " unchanged_resave_with_64mib_blob_ms=\(Self.median(saveMS))"
                + " autosave_backup_identity_ms=\(Self.median(identityMS))"
                + " open_samples=\(openMS) save_samples=\(saveMS)"
        )
        #expect(openMS.count == 5)
    }
}
