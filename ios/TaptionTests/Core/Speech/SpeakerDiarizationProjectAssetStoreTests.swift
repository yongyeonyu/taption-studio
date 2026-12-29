import Foundation
import Testing
@testable import Taption

/// Owner instruction (2026-07-25): speaker recognition results and learned
/// voices persist inside the project bundle. These pin the sidecar's
/// fail-closed contract, the UUID/frame-range/text pairing, and the
/// project-first profile resolution with its one-time global copy-in.
@MainActor
struct SpeakerDiarizationProjectAssetStoreTests {
    // MARK: - Sidecar round trip

    @Test func sidecarRoundTripsAndBumpsGenerationMonotonically() throws {
        let projectURL = try Self.temporaryProjectURL()
        defer { Self.removeProject(projectURL) }

        let sidecar = Self.sidecar(
            projectURL: projectURL,
            generation: SpeakerDiarizationProjectAssetStore.nextSaveGeneration(
                projectURL: projectURL
            ),
            records: [
                SpeakerDiarizationProjectAssetStore.AssignmentRecord(
                    subtitleID: UUID().uuidString,
                    speakerID: "00",
                    startFrame: 0,
                    endFrame: 48,
                    textSHA256: SpeakerDiarizationProjectAssetStore.textDigest("One"),
                    speakerLineAssignments: nil
                ),
                SpeakerDiarizationProjectAssetStore.AssignmentRecord(
                    subtitleID: UUID().uuidString,
                    speakerID: "01",
                    startFrame: 48,
                    endFrame: 96,
                    textSHA256: SpeakerDiarizationProjectAssetStore.textDigest("- A\n- B"),
                    speakerLineAssignments: ["01", "00"]
                )
            ]
        )
        #expect(sidecar.saveGeneration == 1)
        #expect(SpeakerDiarizationProjectAssetStore.save(sidecar: sidecar, projectURL: projectURL))

        let outcome = SpeakerDiarizationProjectAssetStore.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent
        )
        #expect(outcome == .restored(sidecar))

        // The next save commits at generation 2, monotonic across the manifest.
        let second = Self.sidecar(
            projectURL: projectURL,
            generation: SpeakerDiarizationProjectAssetStore.nextSaveGeneration(
                projectURL: projectURL
            ),
            records: Array(sidecar.records.prefix(1))
        )
        #expect(second.saveGeneration == 2)
        #expect(SpeakerDiarizationProjectAssetStore.save(sidecar: second, projectURL: projectURL))
        let secondOutcome = SpeakerDiarizationProjectAssetStore.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent
        )
        #expect(secondOutcome == .restored(second))
    }

    @Test func restoreFailsClosedOnTamperAndIdentityMismatch() throws {
        let projectURL = try Self.temporaryProjectURL()
        defer { Self.removeProject(projectURL) }
        let sidecar = Self.sidecar(
            projectURL: projectURL,
            generation: 1,
            records: [
                SpeakerDiarizationProjectAssetStore.AssignmentRecord(
                    subtitleID: UUID().uuidString,
                    speakerID: "00",
                    startFrame: 0,
                    endFrame: 24,
                    textSHA256: SpeakerDiarizationProjectAssetStore.textDigest("Row"),
                    speakerLineAssignments: nil
                )
            ]
        )
        #expect(SpeakerDiarizationProjectAssetStore.save(sidecar: sidecar, projectURL: projectURL))

        // Wrong identity: another project's bundle must not hydrate this one.
        let wrongIdentity = SpeakerDiarizationProjectAssetStore.restore(
            projectURL: projectURL,
            expectedProjectIdentity: "other.taptionproj"
        )
        #expect(wrongIdentity == .miss(reason: "project_identity_mismatch"))

        // Tampered payload: the manifest hash gate must reject the bytes.
        let payloadURL = SpeakerDiarizationProjectAssetStore.sidecarURL(projectURL: projectURL)
        var payload = try Data(contentsOf: payloadURL)
        payload.append(Data(" ".utf8))
        try payload.write(to: payloadURL)
        let tampered = SpeakerDiarizationProjectAssetStore.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent
        )
        #expect(tampered == .miss(reason: "payload_hash_mismatch"))
    }

    // MARK: - Record building

    @Test func assignmentRecordsPairOnlyAttributedRealRows() {
        let attributed = SubtitleSegment(
            index: 1, start: 0, end: 1, text: "One", speaker: "01"
        )
        let twoLine = SubtitleSegment(
            index: 2, start: 1, end: 2, text: "- A\n- B"
        ).updatingSpeakerLineAssignments(["00", "01"])
        let unattributed = SubtitleSegment(index: 3, start: 2, end: 3, text: "Plain")
        let gap = SubtitleSegment(index: 4, start: 3, end: 4, text: "", isGap: true)

        let records = SpeakerDiarizationProjectAssetStore.assignmentRecords(
            subtitles: [attributed, twoLine, unattributed, gap],
            fps: 24
        )

        #expect(records.count == 2)
        #expect(records[0].subtitleID == attributed.id.uuidString)
        #expect(records[0].speakerID == "01")
        #expect(records[0].startFrame == 0)
        #expect(records[0].endFrame == 24)
        #expect(records[1].subtitleID == twoLine.id.uuidString)
        #expect(records[1].speakerLineAssignments == ["00", "01"])
        #expect(SpeakerDiarizationProjectAssetStore.validate(records: records))
    }

    // MARK: - Restore application (pairing rules)

    @Test func restoredSidecarReattachesOnlySpeakerlessRowsWithoutTouchingTiming() throws {
        let projectURL = try Self.temporaryProjectURL()
        defer { Self.removeProject(projectURL) }
        let model = ContentViewModel(previewMode: false)
        model.loadedAISSProjectURL = projectURL

        let lost = SubtitleSegment(index: 1, start: 0, end: 1, text: "Lost speaker")
        let manual = SubtitleSegment(
            index: 2, start: 1, end: 2, text: "Manual", speaker: "02"
        )
        // Same shape as `lost` had at save time, but a fresh UUID — the plain
        // SRT re-parse case. Pairs through frame range + text digest.
        let reparsed = SubtitleSegment(index: 3, start: 2, end: 3.5, text: "Reparsed row")
        model.subtitles = [lost, manual, reparsed]

        let fps = model.sourceSubtitleTimelineFPS
        let lostRange = FrameClockSync.segmentFrameRange(for: lost, fps: fps)
        let reparsedRange = FrameClockSync.segmentFrameRange(for: reparsed, fps: fps)
        let sidecar = Self.sidecar(
            projectURL: projectURL,
            generation: 1,
            records: [
                SpeakerDiarizationProjectAssetStore.AssignmentRecord(
                    subtitleID: lost.id.uuidString,
                    speakerID: "00",
                    startFrame: lostRange.lowerBound,
                    endFrame: lostRange.upperBound,
                    textSHA256: SpeakerDiarizationProjectAssetStore.textDigest(lost.text),
                    speakerLineAssignments: nil
                ),
                SpeakerDiarizationProjectAssetStore.AssignmentRecord(
                    subtitleID: manual.id.uuidString,
                    speakerID: "00",
                    startFrame: 24,
                    endFrame: 48,
                    textSHA256: SpeakerDiarizationProjectAssetStore.textDigest(manual.text),
                    speakerLineAssignments: nil
                ),
                SpeakerDiarizationProjectAssetStore.AssignmentRecord(
                    subtitleID: UUID().uuidString,
                    speakerID: "01",
                    startFrame: reparsedRange.lowerBound,
                    endFrame: reparsedRange.upperBound,
                    textSHA256: SpeakerDiarizationProjectAssetStore.textDigest(reparsed.text),
                    speakerLineAssignments: nil
                )
            ]
        )

        model.applyRestoredSpeakerRecognition(sidecar, projectURL: projectURL)

        #expect(model.subtitles.count == 3)
        #expect(model.subtitles.map(\.id) == [lost.id, manual.id, reparsed.id])
        #expect(model.subtitles.map(\.start) == [0, 1, 2])
        #expect(model.subtitles.map(\.end) == [1, 2, 3.5])
        #expect(model.subtitles.map(\.text) == ["Lost speaker", "Manual", "Reparsed row"])
        // UUID pairing restores; a manual assignment always outranks the
        // sidecar; shape pairing covers the fresh-UUID re-parse.
        #expect(model.subtitles[0].speaker == "00")
        #expect(model.subtitles[1].speaker == "02")
        #expect(model.subtitles[2].speaker == "01")
    }

    // MARK: - Project-first voice profiles

    @Test func projectProfileStoreOutranksGlobalAndCopiesInOnce() throws {
        let projectURL = try Self.temporaryProjectURL()
        defer { Self.removeProject(projectURL) }
        let globalDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-global-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: globalDirectory) }
        let globalStore = SpeakerVoiceProfileStore(baseDirectoryURL: globalDirectory)
        try globalStore.saveLibrary(
            SpeakerVoiceProfileLibrary.empty.merging(
                ["00": SpeakerVoiceObservation(centroid: [0.5, -0.25], windowCount: 6)]
            )
        )

        let model = ContentViewModel(previewMode: false)

        // No project loaded → the global store is the fallback.
        #expect(
            model.resolvedSpeakerVoiceProfileStore(globalStore: globalStore).fileURL
                == globalStore.fileURL
        )

        // Loaded project → project store, seeded once from the global library.
        model.loadedAISSProjectURL = projectURL
        let projectStore = model.resolvedSpeakerVoiceProfileStore(globalStore: globalStore)
        #expect(projectStore.fileURL != globalStore.fileURL)
        // Project-scoped voices live in the project's working set (rebuilt from
        // and published into the `.finalier` generation), never beside the package.
        let working = FinalierProjectPaths.workingDirectory(for: projectURL)
        #expect(working.deletingLastPathComponent().lastPathComponent == "Working")
        #expect(projectStore.fileURL.deletingLastPathComponent().deletingLastPathComponent() == working)
        #expect(projectStore.fileURL.path.hasSuffix("/Speakers/voice-profiles.json"))
        #expect(projectStore.loadLibrary().profile(for: "00")?.centroid == [0.5, -0.25])

        // Learning updates land in the project, and the project copy wins even
        // after the global library changes.
        try projectStore.saveLibrary(
            projectStore.loadLibrary().merging(
                ["01": SpeakerVoiceObservation(centroid: [-0.5, 0.25], windowCount: 4)]
            )
        )
        try globalStore.saveLibrary(
            SpeakerVoiceProfileLibrary.empty.merging(
                ["02": SpeakerVoiceObservation(centroid: [9, 9], windowCount: 1)]
            )
        )
        let resolved = model.resolvedSpeakerVoiceProfileStore(globalStore: globalStore)
        #expect(resolved.loadLibrary().profiles.count == 2)
        #expect(resolved.loadLibrary().profile(for: "02") == nil)
    }

    // MARK: - Fixture

    private static func temporaryProjectURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("speaker-project-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("Sample.taptionproj")
    }

    private static func removeProject(_ projectURL: URL) {
        try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent())
    }

    private static func sidecar(
        projectURL: URL,
        generation: Int,
        records: [SpeakerDiarizationProjectAssetStore.AssignmentRecord]
    ) -> SpeakerDiarizationProjectAssetStore.Sidecar {
        SpeakerDiarizationProjectAssetStore.Sidecar(
            schema: SpeakerDiarizationProjectAssetStore.schema,
            projectIdentity: projectURL.lastPathComponent,
            saveGeneration: generation,
            engine: "on_device_acoustic_window_cluster_v2",
            featureLayoutVersion: SpeakerVoiceProfileLibrary.currentFeatureLayoutVersion,
            fpsNumerator: 24,
            fpsDenominator: 1,
            speakerCount: 2,
            clusterScore: 0.31,
            clusterScoreByCount: ["2": 0.31, "3": 0.2],
            analyzedSegmentCount: records.count,
            analyzedWindowCount: 60,
            speechWindowCount: 40,
            reidentifiedSpeakerCount: 0,
            separationConfidence: "provisional",
            selectedClusterCount: 2,
            minorityWindowShare: 0.31,
            createdAtEpochSeconds: 1_784_990_000,
            records: records
        )
    }
}
