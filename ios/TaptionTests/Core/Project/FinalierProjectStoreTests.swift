import CoreGraphics
import Foundation
import TaptionCoreEngine
import FinalierPackageIO
import FinalierProjectFormatKit
import TaptionSubtitlePolicy
import Testing
@testable import Taption

/// Fault-injecting file system for app-level save tests: fails (or silently
/// skips) selected operations and otherwise forwards to the real file system.
private final class FaultingFileSystem: FinalierPackageFileSystem, @unchecked Sendable {
    private let base = FinalierLocalFileSystem()
    private let lock = NSLock()
    private var failMoveIntoGenerations = false
    private var skipRemovals = false

    func arm(failingCommitRename: Bool, skippingRemovals: Bool) {
        lock.lock()
        failMoveIntoGenerations = failingCommitRename
        skipRemovals = skippingRemovals
        lock.unlock()
    }

    func disarm() { arm(failingCommitRename: false, skippingRemovals: false) }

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
        lock.lock()
        let fail = failMoveIntoGenerations
        lock.unlock()
        if fail, destination.deletingLastPathComponent().lastPathComponent
            == TaptionFinalierPackageLayout.generationsDirectoryName {
            throw POSIXError(.EIO)
        }
        try base.moveItem(at: source, to: destination)
    }
    func removeItem(at url: URL) throws {
        lock.lock()
        let skip = skipRemovals
        lock.unlock()
        if skip { return }
        try base.removeItem(at: url)
    }
    func setModificationDate(_ date: Date, at url: URL) throws { try base.setModificationDate(date, at: url) }
    func markExcludedFromSync(at url: URL) throws { try base.markExcludedFromSync(at: url) }
    func isExcludedFromSync(at url: URL) -> Bool { base.isExcludedFromSync(at: url) }
}

/// App-level proof that one `.finalier` generation carries the whole editor
/// state: save -> reopen is identical, and the package keeps the previous
/// generation readable across a killed or damaged save.
struct FinalierProjectStoreTests {
    private static let rate = 30_000.0 / 1_001.0

    private struct Fixture {
        let root: URL
        let packageURL: URL
        let sourceURL: URL
        let sourceB: URL

        func cleanup() {
            FinalierProjectPaths.removeWorkingSet(
                forProjectID: FinalierProjectPaths.projectID(for: packageURL),
                packageURL: packageURL
            )
            try? FileManager.default.removeItem(at: root)
        }
    }

    private func makeFixture(named name: String = "Fidelity") throws -> Fixture {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FinalierStore-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let source = root.appendingPathComponent("source-a.mov")
        let sourceB = root.appendingPathComponent("source-b.mov")
        try Data((0..<4096).map { UInt8($0 % 251) }).write(to: source)
        try Data((0..<2048).map { UInt8(($0 * 7) % 241) }).write(to: sourceB)
        return Fixture(
            root: root,
            packageURL: root.appendingPathComponent("\(name).finalier", isDirectory: true),
            sourceURL: source,
            sourceB: sourceB
        )
    }

    private func clip(
        _ id: String, order: Int, start: Int, end: Int, source: URL,
        instance: String, sourceStart: Int = 0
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
            sourceMediaFrameCount: 1_200, fps: rate,
            sourceSize: CGSize(width: 1920, height: 1080), sourceInstanceID: instance
        )
    }

    private func subtitles(text: String = "first") -> [SubtitleSegment] {
        let rate = Self.rate
        func time(_ frame: Int) -> TimeInterval { FrameClockSync.time(for: frame, fps: rate) }
        return [
            SubtitleSegment(
                id: UUID(uuidString: "AAAAAAAA-1111-2222-3333-BBBBBBBBBBBB")!,
                index: 1, start: time(10), end: time(40), text: text, speaker: "00",
                speakerLineAssignments: ["00"]
            ),
            SubtitleSegment(
                id: UUID(uuidString: "CCCCCCCC-1111-2222-3333-DDDDDDDDDDDD")!,
                index: 2, start: time(45), end: time(90), text: "second\nline",
                speaker: "01", speakerLineAssignments: ["00", "01"],
                speakerAvatarLinePerformances: [
                    nil,
                    SpeakerAvatarCuePerformance(
                        modeOverride: .manual,
                        manualSelection: SpeakerAvatarTileSelection(pack: .expression, tile: 8),
                        animationSeed: 991
                    )
                ]
            )
        ]
    }

    private func snapshot(
        _ fixture: Fixture,
        subtitles: [SubtitleSegment]? = nil,
        clips: [AISSProjectMappedClip]? = nil,
        markers: [TaptionProjectMarkerRecord] = [],
        translation: SubtitleTranslationProjectState = .initial,
        analysis: SpeechTimelineAnalysis? = nil,
        now: Date = Date(),
        packageExistedAtCapture: Bool = false
    ) -> TaptionFinalierSaveSnapshot {
        let resolvedClips = clips ?? [
            clip("clip-a", order: 0, start: 0, end: 100, source: fixture.sourceURL, instance: "instance-A"),
            clip("clip-b", order: 1, start: 100, end: 160, source: fixture.sourceB, instance: "instance-B")
        ]
        return TaptionFinalierSaveSnapshot(
            destinationURL: fixture.packageURL,
            subtitles: subtitles ?? self.subtitles(),
            clips: resolvedClips,
            fps: Self.rate,
            totalFrames: resolvedClips.map(\.timelineEndFrame).max() ?? 0,
            environment: TaptionEditEnvironment(
                editor: TaptionEditEnvironment.EditorState(
                    lastPlayheadFrame: 42,
                    selectedNLEClipID: "clip-b",
                    subtitleStorage: "finalier_generation",
                    subtitleSegmentCount: 2,
                    workspace: TaptionEditEnvironment.WorkspaceState(
                        selectedSubtitleID: "AAAAAAAA-1111-2222-3333-BBBBBBBBBBBB",
                        timelineZoomScale: 2.5,
                        lastEditingTarget: "subtitle"
                    )
                ),
                media: TaptionEditEnvironment.MediaIdentity(
                    mediaSource: "file", photoLibraryIdentifier: nil, securityScopedBookmarkBase64: nil
                )
            ),
            styleSettings: SubtitleStyleSettings(),
            markers: markers,
            speechRanges: [WaveformSpeechRange(start: 0.2, end: 1.4)],
            speechTimelineAnalysis: analysis,
            subtitleTranslationState: translation,
            now: now,
            packageExistedAtCapture: packageExistedAtCapture
        )
    }

    private func publishedSequence(_ outcome: FinalierSaveOutcome) -> Int { outcome.generation.sequence }

    // MARK: Disappeared package

    @Test func publishRefusesToRecreateAPackageThatDisappearedAfterCapture() throws {
        let fixture = try makeFixture(named: "Disappeared")
        defer { fixture.cleanup() }
        try FinalierProjectStore.publish(snapshot: snapshot(fixture))
        // Captured for the existing package, then the package is renamed away
        // (the same on-disk result as a delete) before the publish runs.
        let captured = snapshot(fixture, subtitles: subtitles(text: "late"), packageExistedAtCapture: true)
        let renamed = fixture.root.appendingPathComponent("Renamed.finalier", isDirectory: true)
        try FileManager.default.moveItem(at: fixture.packageURL, to: renamed)

        #expect(throws: (any Error).self) {
            try FinalierProjectStore.publish(snapshot: captured)
        }

        #expect(!FileManager.default.fileExists(atPath: fixture.packageURL.path))
        let surviving = try FinalierProjectStore.open(url: renamed)
        #expect(surviving.generation.sequence == 1)
        #expect(surviving.decoded.subtitles.records.first?.text == "first")
        FinalierProjectPaths.removeState(for: renamed)
    }

    @Test func aNewPackageIsStillCreatedWhenNoneExistedAtCapture() throws {
        let fixture = try makeFixture(named: "Fresh")
        defer { fixture.cleanup() }

        let outcome = try FinalierProjectStore.publish(snapshot: snapshot(fixture))

        #expect(outcome.generation.sequence == 1)
        #expect(FileManager.default.fileExists(atPath: fixture.packageURL.path))
    }

    @Test func autosaveBackupIdentityFollowsThePublishedHead() throws {
        let fixture = try makeFixture(named: "Identity")
        defer { fixture.cleanup() }
        #expect(FinalierProjectStore.autosaveBackupIdentity(of: fixture.packageURL) == nil)

        let first = try FinalierProjectStore.publish(snapshot: snapshot(fixture))
        let afterFirst = try #require(FinalierProjectStore.autosaveBackupIdentity(of: fixture.packageURL))
        let second = try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: subtitles(text: "second save"), packageExistedAtCapture: true)
        )
        let afterSecond = try #require(FinalierProjectStore.autosaveBackupIdentity(of: fixture.packageURL))

        #expect(afterFirst.projectID == first.projectID)
        #expect(afterFirst.headGenerationID == first.generation.generationID)
        #expect(afterSecond.projectID == first.projectID)
        #expect(afterSecond.headGenerationID == second.generation.generationID)
        #expect(afterSecond.headGenerationID != afterFirst.headGenerationID)
    }

    // MARK: Fidelity

    @Test func roundTripPreservesTheCompleteEditorSnapshot() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let saved = subtitles()
        let markers = [
            TaptionProjectMarkerRecord(
                id: "marker-review", frame: 75, time: FrameClockSync.time(for: 75, fps: Self.rate),
                fps: Self.rate, label: "Check this cut", color: TimelineMarker.defaultColorHex
            )
        ]
        let translation = try makeTranslationState(for: saved)
        let analysis = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(uuidString: "12345678-1234-1234-1234-1234567890AB")!,
            wordTimings: [
                SubtitleWordTiming(text: " first", tokenIDs: [7, 8], start: 0.3, end: 1.2, probability: 0.91)
            ],
            vadSpeechRanges: [RecognitionTimeRange(start: 0.3, end: 1.2)],
            vadStatus: "complete", subtitleCues: saved, canonicalFPS: Self.rate,
            totalCanonicalFrames: 160, sourceFrameMaps: [], provenances: [], boundaryDecisions: []
        ))
        // A blob-class sidecar written by its store into the working set.
        let workingDirectory = try FinalierProjectPaths.ensureWorkingDirectory(for: fixture.packageURL)
        let vadPayload = Data("tpwvad-payload".utf8)
        try vadPayload.write(to: workingDirectory.appendingPathComponent(AISSProjectVADAssetStore.assetFilename))
        let nested = workingDirectory.appendingPathComponent("Speakers/profile-1", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("voice".utf8).write(to: nested.appendingPathComponent("embedding.bin"))

        let outcome = try FinalierProjectStore.publish(
            snapshot: snapshot(
                fixture, markers: markers, translation: translation, analysis: analysis
            )
        )
        #expect(publishedSequence(outcome) == 1)

        // Fresh working set: only the package can restore the blobs.
        try FileManager.default.removeItem(at: workingDirectory)
        let resolution = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL)
        guard case .opened(let plan, let diagnostics) = resolution else {
            Issue.record("open failed: \(resolution)")
            return
        }
        #expect(diagnostics.generationSequence == 1)
        #expect(diagnostics.conflictHeads.isEmpty)
        #expect(diagnostics.quarantinedCount == 0)
        #expect(plan.persistsSourceProject && plan.isFastPath)
        #expect(plan.subtitleSource == "finalier_generation")

        // Subtitles: stable ids, exact frames, text, speaker, avatar performance.
        #expect(plan.importedSubtitles.map(\.id) == saved.map(\.id))
        #expect(plan.importedSubtitles.map(\.text) == saved.map(\.text))
        #expect(plan.importedSubtitles.map(\.speaker) == saved.map(\.speaker))
        #expect(plan.importedSubtitles.map(\.speakerLineAssignments) == saved.map(\.speakerLineAssignments))
        #expect(
            plan.importedSubtitles.map(\.speakerAvatarLinePerformances)
                == saved.map(\.speakerAvatarLinePerformances)
        )
        let savedFrames = saved.map { FrameClockSync.segmentFrameRange(for: $0, fps: Self.rate) }
        let openedFrames = plan.importedSubtitles.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: plan.fps)
        }
        #expect(openedFrames == savedFrames)

        // Clips: frame boundaries, lineage, media identity resolved through media.json.
        #expect(plan.clips.map(\.id) == ["clip-a", "clip-b"])
        #expect(plan.clips.map(\.timelineStartFrame) == [0, 100])
        #expect(plan.clips.map(\.timelineEndFrame) == [100, 160])
        #expect(plan.clips.map(\.sourceInstanceID) == ["instance-A", "instance-B"])
        #expect(plan.clips.map(\.sourceMediaFrameCount) == [1_200, 1_200])
        #expect(plan.clips.compactMap(\.sourceURL).map(\.standardizedFileURL.path)
            == [fixture.sourceURL.standardizedFileURL.path, fixture.sourceB.standardizedFileURL.path]
            .map { URL(fileURLWithPath: $0).standardizedFileURL.path })

        // Exact rational frame clock.
        let opened = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(opened.decoded.timeline.fps.numerator == 30_000)
        #expect(opened.decoded.timeline.fps.denominator == 1_001)
        #expect(opened.decoded.timeline.totalFrames == 160)
        #expect(opened.decoded.mediaCatalog.records.count == 2)
        #expect(opened.decoded.mediaCatalog.records.allSatisfy { $0.bookmark?.isEmpty == false })

        // Edit environment, markers, settings, analysis, translations.
        let state = try #require(plan.assetState)
        #expect(state.editEnvironment.editor?.lastPlayheadFrame == 42)
        #expect(state.editEnvironment.editor?.selectedNLEClipID == "clip-b")
        #expect(state.editEnvironment.editor?.workspace?.timelineZoomScale == 2.5)
        #expect(state.markers == markers)
        #expect(state.speechRanges == [WaveformSpeechRange(start: 0.2, end: 1.4)])
        #expect(plan.projectUserSettings?.schemaVersion == TaptionProjectUserSettingsAsset.schema)
        #expect(plan.speechTimelineAnalysis == analysis)
        #expect(SubtitleTranslationTrackStore.restore(projectURL: fixture.packageURL) == translation)

        // Blobs came back into the working set byte-for-byte.
        let restoredWorking = FinalierProjectPaths.workingDirectory(for: fixture.packageURL)
        #expect(try Data(contentsOf: restoredWorking.appendingPathComponent(
            AISSProjectVADAssetStore.assetFilename
        )) == vadPayload)
        #expect(try Data(contentsOf: restoredWorking.appendingPathComponent(
            "Speakers/profile-1/embedding.bin"
        )) == Data("voice".utf8))
    }

    @Test func derivedCachesAndTheWorkingSetNeverLiveInsideThePackage() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture))
        let packagePath = fixture.packageURL.resolvingSymlinksInPath().path
        let derived = FinalierProjectPaths.derivedDirectory(for: fixture.packageURL)
            .resolvingSymlinksInPath().path
        let working = FinalierProjectPaths.workingDirectory(for: fixture.packageURL)
            .resolvingSymlinksInPath().path
        #expect(!derived.hasPrefix(packagePath + "/"))
        #expect(!working.hasPrefix(packagePath + "/"))
        let entries = try FileManager.default.contentsOfDirectory(atPath: fixture.packageURL.path)
        #expect(Set(entries).isSubset(of: [
            TaptionFinalierPackageLayout.manifestFileName,
            TaptionFinalierPackageLayout.generationsDirectoryName,
            TaptionFinalierPackageLayout.blobsDirectoryName,
            TaptionFinalierPackageLayout.stagingDirectoryName,
            TaptionFinalierPackageLayout.quarantineDirectoryName,
            TaptionFinalierPackageLayout.mediaDirectoryName
        ]))
        #expect(!entries.contains("Derived"))
    }

    @Test func negativeSubtitleFramesRoundTripExactly() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let rate = Self.rate
        let signed = [
            SubtitleSegment(
                index: 1, start: SubtitleTimeEditing.signedTime(for: -30, fps: rate),
                end: SubtitleTimeEditing.signedTime(for: -3, fps: rate), text: "Before zero"
            ),
            SubtitleSegment(
                index: 2, start: SubtitleTimeEditing.signedTime(for: -15, fps: rate),
                end: SubtitleTimeEditing.signedTime(for: 8, fps: rate), text: "Crosses zero"
            )
        ].sorted { $0.start < $1.start }
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: signed))
        guard case .opened(let plan, _) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("open failed")
            return
        }
        let frames = plan.importedSubtitles.map {
            SubtitleTimeEditing.signedFrame(for: $0.start, fps: plan.fps)
        }
        #expect(frames == [-30, -15])
        #expect(plan.importedSubtitles.map(\.text) == ["Before zero", "Crosses zero"])
    }

    @Test func transitionsAndFillerSurviveTheGeneration() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let left = clip("stable-left", order: 0, start: 0, end: 60, source: fixture.sourceURL, instance: "i")
        let right = clip("stable-right", order: 1, start: 60, end: 120, source: fixture.sourceURL, instance: "i", sourceStart: 60)
        let transition = NLEClipTransition(
            leftClipID: "stable-left", rightClipID: "stable-right", audioMode: .equalPower, durationFrames: 15
        )
        let easing = try #require(NLETransitionEffectParameter(key: "easing", value: "linear"))
        let details = NLEClipTransitionDetails(
            pair: transition.pair, kind: transition.kind, framesBeforeEditPoint: 5,
            framesAfterEditPoint: 10, parameters: [easing]
        )
        let filler = TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .trailing, startFrame: 120, endFrame: 135, fps: 30,
                canvasWidth: 1920, canvasHeight: 1080
            )
        ])
        let snapshot = TaptionFinalierSaveSnapshot(
            destinationURL: fixture.packageURL,
            subtitles: ContentViewModel.projectSubtitlesForFCPXMLSave([], videoDuration: 4),
            clips: [left, right], fps: Self.rate, totalFrames: 135,
            clipTransitions: [transition], clipTransitionDetails: [details],
            environment: .empty, styleSettings: .desktopDefault, timelineFillerState: filler
        )
        _ = try FinalierProjectStore.publish(snapshot: snapshot)
        guard case .opened(let plan, _) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("open failed")
            return
        }
        let state = try #require(plan.assetState)
        #expect(state.clipTransitions == [transition])
        #expect(state.clipTransitionDetails == [details])
        #expect(state.timelineFillerState == filler)
        #expect(plan.clips.map(\.id) == ["stable-left", "stable-right"])
        // The clip records already carry the duration. No placeholder
        // caption may appear just because the video was saved.
        #expect(plan.importedSubtitles.isEmpty)
    }

    // MARK: Atomicity and recovery

    @Test func aKilledSaveLeavesThePreviousGenerationReadableAndDebrisIsNeverTruth() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let faulting = FaultingFileSystem()
        let environment = FinalierPackageEnvironment(fileSystem: faulting)
        let first = try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: subtitles(text: "before")), environment: environment
        )
        #expect(first.generation.sequence == 1)

        // Kill at the commit rename; cleanup after the "crash" never runs.
        faulting.arm(failingCommitRename: true, skippingRemovals: true)
        #expect(throws: (any Error).self) {
            try FinalierProjectStore.publish(
                snapshot: snapshot(fixture, subtitles: subtitles(text: "after")), environment: environment
            )
        }
        faulting.disarm()

        let generations = try FileManager.default.contentsOfDirectory(
            atPath: fixture.packageURL.appendingPathComponent("Generations").path
        )
        #expect(generations.count == 1)
        guard case .opened(let plan, let diagnostics) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("previous generation must open")
            return
        }
        #expect(diagnostics.generationSequence == 1)
        #expect(plan.importedSubtitles.first?.text == "before")
        // Abandoned staging is not a generation and the next save succeeds.
        let next = try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: subtitles(text: "recovered")), environment: environment
        )
        #expect(next.generation.sequence == 2)
        guard case .opened(let recovered, _) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("recovered generation must open")
            return
        }
        #expect(recovered.importedSubtitles.first?.text == "recovered")
    }

    @Test func aCorruptNewestGenerationFallsBackToTheLastValidOne() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "good")))
        let second = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "newer")))
        #expect(second.generation.sequence == 2)

        let newest = fixture.packageURL
            .appendingPathComponent("Generations")
            .appendingPathComponent(second.generation.directoryName)
            .appendingPathComponent("subtitles.json")
        var bytes = try Data(contentsOf: newest)
        bytes.append(0x20)
        try bytes.write(to: newest)

        guard case .opened(let plan, let diagnostics) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("must fall back to generation 1")
            return
        }
        #expect(diagnostics.generationSequence == 1)
        #expect(diagnostics.quarantinedCount == 1)
        #expect(plan.importedSubtitles.first?.text == "good")
        let quarantine = try FileManager.default.contentsOfDirectory(
            atPath: fixture.packageURL.appendingPathComponent("Quarantine").path
        )
        #expect(quarantine.count == 1)
        // The next save never reuses the damaged sequence number.
        let third = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "again")))
        #expect(third.generation.sequence == 3)
    }

    /// Publishes a head the package accepts (hashes match) but whose timeline
    /// the editor cannot decode, on top of the current head.
    private func publishRawHead(
        _ fixture: Fixture,
        editingTimeline edit: (inout [String: TaptionFinalierJSONValue]) -> Void
    ) throws -> TaptionFinalierGeneration {
        let package = FinalierPackage(url: fixture.packageURL)
        let head = try package.open().head
        guard case .object(var timeline) = head.document.timeline else {
            throw CocoaError(.fileReadCorruptFile)
        }
        edit(&timeline)
        let document = TaptionFinalierDocument(
            timeline: .object(timeline),
            subtitles: head.document.subtitles,
            settings: head.document.settings,
            translations: head.document.translations,
            media: head.document.media
        )
        let blobs = head.generation.blobs.map {
            FinalierBlobInput(role: $0.role, source: .file(package.blobURL(sha256: $0.sha256)))
        }
        return try package.publish(
            FinalierGenerationInput(document: document, blobs: blobs, appBuild: "test")
        ).generation
    }

    private func generationDirectoryNames(_ fixture: Fixture) throws -> [String] {
        try FileManager.default.contentsOfDirectory(
            atPath: fixture.packageURL.appendingPathComponent("Generations").path
        ).sorted()
    }

    @Test func anUndecodableHeadOpensItsNearestDecodableAncestorWithoutQuarantine() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let good = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "good")))
        let broken = try publishRawHead(fixture) { $0["total_frames"] = .string("not a frame count") }
        #expect(broken.sequence == 2)

        let opened = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(opened.generation.generationID == good.generation.generationID)
        #expect(opened.undecodableGenerationIDs == [broken.generationID])
        #expect(opened.quarantined.isEmpty)
        #expect(opened.decoded.subtitles.records.first?.text == "good")

        guard case .opened(let plan, let diagnostics) = ContentViewModel.resolveFinalierOpenPlan(
            url: fixture.packageURL
        ) else {
            Issue.record("must open the last decodable generation")
            return
        }
        #expect(diagnostics.generationSequence == 1)
        #expect(plan.importedSubtitles.first?.text == "good")
        // The undecodable head is kept as it is; nothing was quarantined.
        #expect(try generationDirectoryNames(fixture)
            == [good.generation.directoryName, broken.directoryName].sorted())
        #expect(!FileManager.default.fileExists(
            atPath: fixture.packageURL.appendingPathComponent("Quarantine")
                .appendingPathComponent(broken.directoryName).path
        ))

        // The next save becomes the head and opens directly.
        let third = try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: subtitles(text: "again"), packageExistedAtCapture: true)
        )
        #expect(third.generation.sequence == 3)
        let reopened = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(reopened.generation.generationID == third.generation.generationID)
        #expect(reopened.undecodableGenerationIDs.isEmpty)
    }

    @Test func aHeadWithAnUnreadableTimelineSchemaFailsInsteadOfOpeningAnAncestor() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let good = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "good")))
        let newer = try publishRawHead(fixture) { $0["schema"] = .string("finalier.timeline.v99") }

        // Opening the ancestor would let the next save supersede the newer edits.
        #expect(throws: FinalierProjectStoreError.invalidDocument("schema")) {
            try FinalierProjectStore.open(url: fixture.packageURL)
        }
        #expect(try generationDirectoryNames(fixture)
            == [good.generation.directoryName, newer.directoryName].sorted())
    }

    @Test func aNewerFormatIsRejectedWithoutModifyingThePackage() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let outcome = try FinalierProjectStore.publish(snapshot: snapshot(fixture))
        let ledger = fixture.packageURL
            .appendingPathComponent("Generations")
            .appendingPathComponent(outcome.generation.directoryName)
            .appendingPathComponent("generation.json")
        let original = try Data(contentsOf: ledger)
        var object = try #require(JSONSerialization.jsonObject(with: original) as? [String: Any])
        object["formatVersion"] = 99
        object["minReaderVersion"] = 99
        try JSONSerialization.data(withJSONObject: object).write(to: ledger)

        let resolution = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL)
        guard case .failed(.newerFormat(let found, _)) = resolution else {
            Issue.record("expected newerFormat, got \(resolution)")
            return
        }
        #expect(found == 99)
        #expect(!FileManager.default.fileExists(
            atPath: fixture.packageURL.appendingPathComponent("Quarantine")
                .appendingPathComponent(outcome.generation.directoryName).path
        ))
    }

    @Test func aFailedAvatarStageLeavesThePreviousGenerationUntouched() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "before")))
        let missingStage = fixture.root.appendingPathComponent("missing-avatar-stage", isDirectory: true)
        let staged = SpeakerAvatarProjectAssetStore.StagedSave(
            temporaryDirectoryURL: missingStage,
            destinationDirectoryURL: SpeakerAvatarProjectAssetStore.directoryURL(projectURL: fixture.packageURL),
            files: [
                SpeakerAvatarProjectAssetStore.StagedFile(
                    sourceURL: missingStage.appendingPathComponent("pack.bin"),
                    relativePath: "AvatarCharacters/pack.bin"
                )
            ]
        )
        var failing = snapshot(fixture, subtitles: subtitles(text: "after"))
        failing = TaptionFinalierSaveSnapshot(
            destinationURL: failing.destinationURL, subtitles: failing.subtitles, clips: failing.clips,
            fps: failing.fps, totalFrames: failing.totalFrames, environment: failing.environment,
            styleSettings: failing.styleSettings, stagedSpeakerAvatarAssets: staged
        )
        #expect(throws: (any Error).self) { try FinalierProjectStore.publish(snapshot: failing) }
        guard case .opened(let plan, let diagnostics) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("previous generation must open")
            return
        }
        #expect(diagnostics.generationSequence == 1)
        #expect(plan.importedSubtitles.first?.text == "before")
    }

    // MARK: Conflicts, identity, memo

    @Test func siblingHeadsAreSurfacedAndOpenAsAnIndependentCopy() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        func env(_ offset: TimeInterval) -> FinalierPackageEnvironment {
            FinalierPackageEnvironment(now: { t0.addingTimeInterval(offset) })
        }
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "base")), environment: env(0))
        // Device B starts from the same parent (a copy of the package).
        let deviceB = fixture.root.appendingPathComponent("DeviceB.finalier", isDirectory: true)
        try FileManager.default.copyItem(at: fixture.packageURL, to: deviceB)
        defer {
            FinalierProjectPaths.removeWorkingSet(
                forProjectID: FinalierProjectPaths.projectID(for: deviceB), packageURL: deviceB
            )
        }
        let aSnapshot = snapshot(fixture, subtitles: subtitles(text: "device A"))
        _ = try FinalierProjectStore.publish(snapshot: aSnapshot, environment: env(100))
        let bOutcome = try FinalierProjectStore.publish(
            snapshot: TaptionFinalierSaveSnapshot(
                destinationURL: deviceB, subtitles: subtitles(text: "device B"),
                clips: aSnapshot.clips, fps: aSnapshot.fps, totalFrames: aSnapshot.totalFrames,
                environment: aSnapshot.environment, styleSettings: aSnapshot.styleSettings
            ),
            environment: env(50)
        )
        // iCloud delivers B's generation into A's package: two leaves, same parent.
        try FileManager.default.copyItem(
            at: deviceB.appendingPathComponent("Generations").appendingPathComponent(bOutcome.generation.directoryName),
            to: fixture.packageURL.appendingPathComponent("Generations")
                .appendingPathComponent(bOutcome.generation.directoryName)
        )

        let opened = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(opened.generation.generationID != bOutcome.generation.generationID)
        #expect(opened.conflictHeads.map(\.generationID) == [bOutcome.generation.generationID])
        #expect(opened.decoded.subtitles.records.first?.text == "device A")

        let copyURL = fixture.root.appendingPathComponent("OtherVersion.finalier", isDirectory: true)
        defer {
            FinalierProjectPaths.removeWorkingSet(
                forProjectID: FinalierProjectPaths.projectID(for: copyURL), packageURL: copyURL
            )
        }
        _ = try FinalierProjectStore.copyPackage(
            from: fixture.packageURL, generation: opened.conflictHeads[0], to: copyURL
        )
        let copy = try FinalierProjectStore.open(url: copyURL)
        #expect(copy.projectID != opened.projectID)
        #expect(copy.conflictHeads.isEmpty)
        #expect(copy.generation.sequence == 1)
        #expect(copy.decoded.subtitles.records.first?.text == "device B")
        // The original is untouched and still reports its sibling.
        #expect(try FinalierProjectStore.open(url: fixture.packageURL).conflictHeads.count == 1)
    }

    @Test func mediaIdentityIsStableAcrossSavesAndTheMemoIsOneGeneration() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let first = try FinalierProjectStore.publish(snapshot: snapshot(fixture))
        let firstCatalog = try FinalierProjectStore.open(url: fixture.packageURL).decoded.mediaCatalog
        let second = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "edited")))
        let secondCatalog = try FinalierProjectStore.open(url: fixture.packageURL).decoded.mediaCatalog
        #expect(second.generation.sequence == first.generation.sequence + 1)
        #expect(firstCatalog.records.map(\.mediaID) == secondCatalog.records.map(\.mediaID))

        try FinalierProjectStore.updateBrowserMemo(of: fixture.packageURL, to: "Reviewed by editor")
        let afterMemo = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(afterMemo.generation.sequence == second.generation.sequence + 1)
        #expect(afterMemo.decoded.settings.browserMemo == "Reviewed by editor")
        #expect(FinalierProjectStore.lightHead(of: fixture.packageURL)?.memo == "Reviewed by editor")
        // A later editor save keeps the memo.
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "again")))
        #expect(try FinalierProjectStore.open(url: fixture.packageURL).decoded.settings.browserMemo
            == "Reviewed by editor")
        #expect(afterMemo.decoded.subtitles.records.first?.text == "edited")
    }

    // MARK: RV-A review fixes

    /// REVFIX1128 #3: the Media Manager and the review package read the head
    /// of the project the editor has open. A plain `open` rebuilds the working
    /// set from the head and deleted files that were not published yet.
    @Test func aReadOnlyOpenKeepsUnpublishedWorkingSetFiles() throws {
        let fixture = try makeFixture(named: "ReadOnlyOpen")
        defer { fixture.cleanup() }
        let clips = [clip("clip-a", order: 0, start: 0, end: 100, source: fixture.sourceURL, instance: "instance-A")]
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, clips: clips))
        _ = try FinalierProjectStore.open(url: fixture.packageURL)
        let working = FinalierProjectPaths.workingDirectory(for: fixture.packageURL)
        let unpublished = working
            .appendingPathComponent("AudioEnhancement", isDirectory: true)
            .appendingPathComponent("result.bin")
        try FileManager.default.createDirectory(
            at: unpublished.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data([1, 2, 3]).write(to: unpublished)

        let peeked = try FinalierProjectStore.open(url: fixture.packageURL, materializesWorkingSet: false)
        #expect(peeked.decoded.mediaCatalog.records.count == 1)
        #expect(FileManager.default.fileExists(atPath: unpublished.path))

        // The editor's own open still rebuilds the set from the head.
        _ = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(!FileManager.default.fileExists(atPath: unpublished.path))
    }

    /// A2: consolidate flips the record to managed while the editor still
    /// references the original path until it reopens. An autosave in between
    /// must keep the managed record, not re-mint an external one.
    @Test func anAutosaveAfterConsolidateKeepsTheManagedRecord() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let clips = [clip("clip-a", order: 0, start: 0, end: 100, source: fixture.sourceURL, instance: "instance-A")]
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, clips: clips))
        let consolidated = try FinalierProjectStore.consolidateMedia(packageURL: fixture.packageURL, isCancelled: { false })
        let managed = try #require(FinalierProjectStore.lightHead(of: fixture.packageURL)?.catalog?.records.first)
        #expect(managed.mode == .managed)

        let saved = try FinalierProjectStore.publish(
            snapshot: snapshot(fixture, subtitles: subtitles(text: "edited"), clips: clips)
        )
        #expect(saved.generation.sequence == consolidated.generation.sequence + 1)
        let reopened = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(reopened.decoded.mediaCatalog.records.count == 1)
        let record = try #require(reopened.decoded.mediaCatalog.records.first)
        #expect(record.mediaID == managed.mediaID)
        #expect(record.mode == .managed)
        #expect(record.relativePath == managed.relativePath)
        #expect(reopened.decoded.timeline.clips.first?.sourceRef?.lowercased()
            == managed.mediaID.uuidString.lowercased())
        let managedURL = try #require(reopened.mediaURLByID[managed.mediaID.uuidString.lowercased()])
        #expect(managedURL.path.hasPrefix(fixture.packageURL.standardizedFileURL.path))
        #expect(reopened.unresolvedMediaIDs.isEmpty)
    }

    /// A3: a checkpoint copy shares the `projectID`; opening it must not feed
    /// its (older) memo/catalog into the original's next save.
    @Test func aCheckpointCopyWithTheSameProjectIDDoesNotShareRegistryState() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let first = try FinalierProjectStore.publish(snapshot: snapshot(fixture))
        try FinalierProjectStore.updateBrowserMemo(of: fixture.packageURL, to: "alpha")
        let copyURL = fixture.root.appendingPathComponent("checkpoint/project.finalier", isDirectory: true)
        defer { FinalierProjectPaths.removeState(for: copyURL) }
        _ = try FinalierPackage(url: fixture.packageURL).writeGenerationSnapshot(
            to: copyURL, generationID: first.generation.generationID, isCancelled: { false }
        )
        let copy = try FinalierProjectStore.open(url: copyURL)
        #expect(copy.projectID == first.projectID)
        #expect(copy.decoded.settings.browserMemo == nil)

        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: subtitles(text: "again")))
        #expect(try FinalierProjectStore.open(url: fixture.packageURL).decoded.settings.browserMemo == "alpha")
        // The copy keeps its own state too.
        #expect(try FinalierProjectStore.open(url: copyURL).decoded.settings.browserMemo == nil)
    }

    private final class FailingSwapFileManager: FileManager, @unchecked Sendable {
        let failingDestination: String
        init(failingDestination: URL) {
            self.failingDestination = failingDestination.standardizedFileURL.path
            super.init()
        }
        /// Fails only the swap-in of the freshly built set; parking/restoring
        /// the previous set keeps working, as a real EIO on one rename would.
        override func moveItem(at source: URL, to destination: URL) throws {
            if destination.standardizedFileURL.path == failingDestination,
               source.lastPathComponent.contains(".new-") {
                throw POSIXError(.EIO)
            }
            try super.moveItem(at: source, to: destination)
        }
    }

    /// A7: a failed working-set swap keeps the previous working set in place.
    @Test func aFailedWorkingSetSwapKeepsThePreviousWorkingSet() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture))
        _ = try FinalierProjectStore.open(url: fixture.packageURL)
        let working = FinalierProjectPaths.workingDirectory(for: fixture.packageURL)
        let marker = working.appendingPathComponent("unpublished-marker.bin")
        try Data("keep".utf8).write(to: marker)

        let manager = FailingSwapFileManager(failingDestination: working)
        #expect(throws: (any Error).self) {
            try FinalierProjectStore.open(url: fixture.packageURL, fileManager: manager)
        }
        #expect(try Data(contentsOf: marker) == Data("keep".utf8))
        let siblings = try FileManager.default.contentsOfDirectory(atPath: working.deletingLastPathComponent().path)
            .filter { $0.hasPrefix(".\(working.lastPathComponent)") }
        #expect(siblings.isEmpty)
        // Control: a normal open rebuilds the set and drops the marker.
        _ = try FinalierProjectStore.open(url: fixture.packageURL)
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }

    // MARK: Helpers

    private func makeTranslationState(for subtitles: [SubtitleSegment]) throws -> SubtitleTranslationProjectState {
        let track = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: subtitles,
            sourceRevision: 4,
            sourceLanguage: .init(languageTag: "en", origin: .importMetadata),
            targetLanguageTag: "ko",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: subtitles.enumerated().map { offset, segment in
                .init(clientIdentifier: segment.id.uuidString, translatedText: "번역 \(offset)")
            }
        ))
        var state = SubtitleTranslationProjectState.initial
        state.isEnabled = true
        state.sourceLanguage = track.sourceLanguage
        state.targetLanguageTags = ["ko"]
        let didInstall = state.install(track)
        #expect(didInstall)
        return state
    }
}

/// RVW020M1: Save As seeding must never destroy the destination's working set
/// when the copy fails.
private final class CopyFailingFileManager: FileManager, @unchecked Sendable {
    override func copyItem(at srcURL: URL, to dstURL: URL) throws {
        throw CocoaError(.fileWriteOutOfSpace)
    }
}

struct FinalierWorkingSetAdoptionTests {
    private func makeDirectory(_ name: String, file: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("adopt-\(UUID().uuidString)", isDirectory: true)
        let dir = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(file.utf8).write(to: dir.appendingPathComponent("marker.txt"))
        return dir
    }

    @Test func replaceDirectorySwapsInTheCopyAndLeavesNoStaging() throws {
        let source = try makeDirectory("source", file: "new")
        let destination = try makeDirectory("destination", file: "old")
        defer { try? FileManager.default.removeItem(at: destination.deletingLastPathComponent()) }
        defer { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) }
        #expect(FinalierProjectStore.replaceDirectory(at: destination, withCopyOf: source, fileManager: .default))
        let text = try String(contentsOf: destination.appendingPathComponent("marker.txt"), encoding: .utf8)
        #expect(text == "new")
        let siblings = try FileManager.default.contentsOfDirectory(atPath: destination.deletingLastPathComponent().path)
        #expect(siblings == ["destination"])
    }

    @MainActor
    @Test func adoptionFromTheMainActorCopiesTheWorkingSetOffTheMainThread() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("adopt-main-\(UUID().uuidString)", isDirectory: true)
        let sourceURL = root.appendingPathComponent("Source.finalier", isDirectory: true)
        let destinationURL = root.appendingPathComponent("Destination.finalier", isDirectory: true)
        let sourceSet = FinalierProjectPaths.workingDirectory(for: sourceURL)
        let destinationSet = FinalierProjectPaths.workingDirectory(for: destinationURL)
        defer {
            try? FileManager.default.removeItem(at: sourceSet)
            try? FileManager.default.removeItem(at: destinationSet)
            try? FileManager.default.removeItem(at: root)
            FinalierProjectPaths.discardPendingProjectID(for: sourceURL)
            FinalierProjectPaths.discardPendingProjectID(for: destinationURL)
        }
        try FileManager.default.createDirectory(at: sourceSet, withIntermediateDirectories: true)
        try Data("adopted".utf8).write(to: sourceSet.appendingPathComponent("marker.txt"))
        let log = AdoptionThreadLog()
        let destinationPath = destinationURL.standardizedFileURL.path
        FinalierProjectStore.adoptWorkingSetThreadObserver = { destination, isMainThread in
            if destination.standardizedFileURL.path == destinationPath { log.record(isMainThread) }
        }
        defer { FinalierProjectStore.adoptWorkingSetThreadObserver = nil }

        #expect(await FinalierProjectStore.adoptWorkingSetOffMain(from: sourceURL, to: destinationURL))

        #expect(log.values == [false])
        let text = try String(contentsOf: destinationSet.appendingPathComponent("marker.txt"), encoding: .utf8)
        #expect(text == "adopted")
    }

    @Test func failedCopyKeepsTheExistingDestination() throws {
        let source = try makeDirectory("source", file: "new")
        let destination = try makeDirectory("destination", file: "old")
        defer { try? FileManager.default.removeItem(at: destination.deletingLastPathComponent()) }
        defer { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) }
        let ok = FinalierProjectStore.replaceDirectory(
            at: destination, withCopyOf: source, fileManager: CopyFailingFileManager()
        )
        #expect(!ok)
        let text = try String(contentsOf: destination.appendingPathComponent("marker.txt"), encoding: .utf8)
        #expect(text == "old")
    }
}

private final class AdoptionThreadLog: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [Bool] = []

    func record(_ isMainThread: Bool) {
        lock.lock()
        recorded.append(isMainThread)
        lock.unlock()
    }

    var values: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }
}

extension FinalierProjectStoreTests {
    @Test func legacyBlankAndSplitGapsSurviveTwoGenerations() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        func t(_ f: Int) -> Double { FrameClockSync.time(for: f, fps: Self.rate) }
        let legacy = SubtitleSegment(index: 3, start: t(40), end: t(43), text: " ", speaker: "02", source: "manual_add_row")
        let split = SubtitleSegment(index: 4, start: t(43), end: t(45), text: "", isGap: true, source: "silence")
        let rows = [subtitles()[0], legacy, split, subtitles()[1]]
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture, subtitles: rows))
        guard case .opened(let opened, _) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("Failed to open original project")
            return
        }
        #expect(opened.importedSubtitles.map(\.id) == rows.map(\.id))
        #expect(opened.importedSubtitles[1].isGap)
        #expect(opened.importedSubtitles[1].speaker == legacy.speaker)
        #expect(opened.importedSubtitles[2] == split)
        _ = try FinalierProjectStore.publish(snapshot: snapshot(
            fixture, subtitles: opened.importedSubtitles, packageExistedAtCapture: true
        ))
        guard case .opened(let reopened, _) = ContentViewModel.resolveFinalierOpenPlan(url: fixture.packageURL) else {
            Issue.record("Failed to reopen second generation")
            return
        }
        #expect(reopened.importedSubtitles == opened.importedSubtitles)
    }
}

struct FinalierApplicationSupportTests {
    @Test(arguments: ["FINALiER", "Finalier"])
    func existingSpellingKeepsBothStoresReadable(spelling: String) throws {
        let files = FileManager.default
        let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? files.removeItem(at: base) }
        let original = base.appendingPathComponent(spelling, isDirectory: true)
        let settings = original.appendingPathComponent("Settings", isDirectory: true)
        let working = original.appendingPathComponent("Working", isDirectory: true)
        let existing = spelling == "FINALiER" ? settings : working
        try files.createDirectory(at: existing, withIntermediateDirectories: true)
        let sentinel = existing.appendingPathComponent("original")
        try Data([1, 2, 3]).write(to: sentinel)

        let roots = FinalierApplicationSupport(in: base)
        #expect(roots.projectRoot.lastPathComponent == spelling)
        #expect(roots.userRoot.lastPathComponent == spelling)
        let store = EditorInterfaceUserSettingsStore(
            baseDirectoryURL: roots.userRoot.appendingPathComponent("Settings", isDirectory: true)
        )
        try store.save(.factoryDefault)
        let newAsset = roots.projectRoot.appendingPathComponent("Working", isDirectory: true)
        try files.createDirectory(at: newAsset, withIntermediateDirectories: true)
        try Data([4, 5]).write(to: newAsset.appendingPathComponent("sidecar"))

        let reopened = FinalierApplicationSupport(in: base)
        #expect(try files.contentsOfDirectory(atPath: base.path) == [spelling])
        #expect(try Data(contentsOf: sentinel) == Data([1, 2, 3]))
        #expect(try Data(contentsOf: reopened.projectRoot.appendingPathComponent("Working/sidecar")) == Data([4, 5]))
        let reader = EditorInterfaceUserSettingsStore(
            baseDirectoryURL: reopened.userRoot.appendingPathComponent("Settings", isDirectory: true)
        )
        #expect(reader.loadSavedSettings() != nil)
    }

    @Test func twoDistinctExistingDirectoriesKeepTheirOwnData() {
        let base = FileManager.default.temporaryDirectory
        let roots = FinalierApplicationSupport(in: base, names: ["FINALiER", "Finalier"])
        #expect(roots.projectRoot.lastPathComponent == "Finalier")
        #expect(roots.userRoot.lastPathComponent == "FINALiER")
    }

    @Test func freshInstallChoosesOneRootWithoutCreatingFiles() throws {
        let files = FileManager.default
        let base = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let roots = FinalierApplicationSupport(in: base)
        #expect(roots.projectRoot == roots.userRoot)
        #expect(!files.fileExists(atPath: base.path))
    }
}
