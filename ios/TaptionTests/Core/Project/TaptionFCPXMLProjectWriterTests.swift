import Foundation
import TaptionCoreEngine
import TaptionProjectFormatKit
import TaptionSubtitlePolicy
import Testing
@testable import Taption

private final class SubtitleBackupWriteFailingFileManager: FileManager, @unchecked Sendable {
    let blockedBackupURL: URL

    init(blockedBackupURL: URL) {
        self.blockedBackupURL = blockedBackupURL
        super.init()
    }

    override func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        // The rollback snapshot has already been captured. A directory at the
        // backup destination makes the subsequent atomic file write fail.
        try createDirectory(at: blockedBackupURL, withIntermediateDirectories: true)
        return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
    }
}

/// Native FCPXML + `<name>.assets` round trip.
struct TaptionFCPXMLProjectWriterTests {
    private func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
    private func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

    @Test func explicitBackupFailurePreservesCanonicalGeneration() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BackupFailure-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let projectURL = directory.appendingPathComponent("Project.fcpxml")
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/backup-source.mov"),
            displayName: "Source", duration: 2, fps: 30, width: 1920, height: 1080
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL, video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Before")],
            clips: [], environment: .empty, styleSettings: .desktopDefault
        )
        let srtURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL)
        let urls = [projectURL, srtURL, TaptionFCPXMLProjectWriter.manifestURL(for: projectURL)]
        let before = try urls.map { try Data(contentsOf: $0) }
        let backupURL = srtURL.deletingLastPathComponent().appendingPathComponent("Project.backup.srt")
        let writer = TaptionFCPXMLProjectWriter(
            fileManager: SubtitleBackupWriteFailingFileManager(blockedBackupURL: backupURL)
        )
        do {
            _ = try writer.write(
                to: projectURL, video: video,
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "After")],
                clips: [], environment: .empty, styleSettings: .desktopDefault
            )
            Issue.record("An explicit backup failure must fail the save")
        } catch {
            // The existing transaction rollback preserves the previous save.
        }
        #expect(try urls.map { try Data(contentsOf: $0) } == before)
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedState(for: projectURL) != nil)
        #expect(!FileManager.default.fileExists(atPath: backupURL.path))
    }

    @Test func writesFcpxmlSidecarAndSrtThatRoundTrip() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLSave-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let src = URL(fileURLWithPath: "/tmp/save_source.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: src, displayName: "save_source.mov",
            duration: atFrame(200), fps: 30, width: 1920, height: 1080
        )
        // Two same-source clips (a cut) so the spine round trip is meaningful.
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(100)),
            FinalCutProjectExportClip(fileURL: src, displayName: "B",
                                      timelineStart: atFrame(100), sourceStart: atFrame(100), duration: lengthFrames(100))
        ]
        let leftSubtitleID = UUID(uuidString: "AAAAAAAA-1111-2222-3333-BBBBBBBBBBBB")!
        let rightSubtitleID = UUID(uuidString: "CCCCCCCC-1111-2222-3333-DDDDDDDDDDDD")!
        let subtitles = [
            SubtitleSegment(
                id: leftSubtitleID,
                index: 1,
                start: atFrame(10),
                end: atFrame(30),
                text: "cap"
            ),
            SubtitleSegment(
                id: rightSubtitleID,
                index: 2,
                start: atFrame(35),
                end: atFrame(60),
                text: "next"
            )
        ]
        let markers = [
            TaptionProjectMarkerRecord(
                id: "marker-review",
                frame: 75,
                time: atFrame(75),
                fps: 30,
                label: "Check this cut",
                color: TimelineMarker.defaultColorHex
            )
        ]
        let env = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: 42,
                selectedNLEClipID: "fcpxml_clip_1",
                subtitleStorage: "external_srt",
                subtitleSRTPath: "MyProject.srt",
                subtitleSegmentCount: 2,
                canvasDisplay: nil
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: "file",
                photoLibraryIdentifier: nil,
                securityScopedBookmarkBase64: nil
            ),
            sttTracks: nil,
            vad: nil
        )

        let fcpxmlURL = dir.appendingPathComponent("MyProject.fcpxml")
        let wordBoundaryProvenance = SpeechAnalysisProvenance(
            purpose: "word_boundary",
            strategyID: "fixture_alignment",
            strategyVersion: "1",
            generatedByCommitSHA: "fixture-sha",
            sourceFPS: 30,
            components: [
                SpeechAnalysisComponentProvenance(
                    role: "word_boundary_alignment",
                    engineID: "fixture-engine",
                    engineVersion: "1",
                    modelID: "fixture-model",
                    modelVersion: "1",
                    artifactSHA256: String(repeating: "a", count: 64),
                    codeLicense: "MIT",
                    modelLicense: "MIT",
                    source: "fixture"
                )
            ],
            parameters: [SpeechAnalysisParameter(key: "word_timestamps", value: "true")]
        )
        let boundaryProvenance = SpeechAnalysisKnownArtifacts.subtitleBoundaryMidpointFallback(
            sourceFPS: 30,
            boundaryDLStatus: SubtitleBoundaryDLDecisionStatus.notRun.rawValue
        )
        let leftEndFrameBeforeResolution = FrameClockSync.frame(
            for: subtitles[0].end,
            fps: 30
        )
        let resolvedBoundaryFrame = FrameClockSync.frame(
            for: subtitles[1].start,
            fps: 30
        )
        let boundaryDecision = SubtitleFinalBoundaryDecision(
            leftSegmentID: leftSubtitleID,
            rightSegmentID: rightSubtitleID,
            leftEndFrameBeforeResolution: leftEndFrameBeforeResolution,
            rightStartFrameBeforeResolution: resolvedBoundaryFrame + 5,
            resolvedBoundaryFrame: resolvedBoundaryFrame,
            source: .midpointFallback,
            boundaryDLStatus: .notRun,
            boundaryDLStrategyID: nil,
            confidence: nil,
            provenanceStrategyID: boundaryProvenance.strategyID,
            flags: ["deterministic_integer_frame_midpoint"]
        )
        let expectedProvenances = SpeechAnalysisProvenance.normalized([
            wordBoundaryProvenance,
            boundaryProvenance
        ])
        let speechTimelineAnalysis = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(uuidString: "12345678-1234-1234-1234-1234567890AB")!,
            wordTimings: [
                SubtitleWordTiming(
                    text: " cap",
                    tokenIDs: [7, 8],
                    start: atFrame(10),
                    end: atFrame(30),
                    probability: 0.91
                )
            ],
            vadSpeechRanges: [
                RecognitionTimeRange(start: atFrame(10), end: atFrame(30))
            ],
            vadStatus: "complete",
            subtitleCues: subtitles,
            canonicalFPS: 30,
            totalCanonicalFrames: 200,
            sourceFrameMaps: [],
            provenances: expectedProvenances,
            boundaryDecisions: [boundaryDecision]
        ))
        let translationTrack = try #require(SubtitleTranslationTrackBuilder.build(
            sourceSegments: subtitles,
            sourceRevision: 4,
            sourceLanguage: .init(
                languageTag: "en",
                origin: .importMetadata
            ),
            targetLanguageTag: "ko",
            providerID: .apple,
            outputStyle: .translatedOnly,
            responses: [
                .init(
                    clientIdentifier: leftSubtitleID.uuidString,
                    translatedText: "자막"
                ),
                .init(
                    clientIdentifier: rightSubtitleID.uuidString,
                    translatedText: "다음"
                )
            ]
        ))
        var translationState = SubtitleTranslationProjectState.initial
        translationState.isEnabled = true
        translationState.sourceLanguage = translationTrack.sourceLanguage
        translationState.targetLanguageTags = ["ko"]
        let installedTranslation = translationState.install(translationTrack)
        #expect(installedTranslation)
        let snapshot = TaptionFCPXMLProjectSaveSnapshot(
            destinationURL: fcpxmlURL,
            video: video,
            subtitles: subtitles,
            clips: clips,
            environment: env,
            styleSettings: SubtitleStyleSettings(),
            markers: markers,
            speechAnalysisProvenances: expectedProvenances,
            speechTimelineAnalysis: speechTimelineAnalysis,
            subtitleTranslationState: translationState
        )
        let result = try TaptionFCPXMLProjectWriter().write(snapshot: snapshot)

        // Canonical FCPXML and all required assets exist with the expected names.
        #expect(fm.fileExists(atPath: result.projectURL.path))
        #expect(fm.fileExists(atPath: result.sidecarURL.path))
        #expect(fm.fileExists(atPath: result.srtSidecarURL.path))
        #expect(fm.fileExists(atPath: result.manifestURL.path))
        #expect(fm.fileExists(atPath: TaptionFCPXMLProjectWriter.speechTimelineAnalysisURL(for: fcpxmlURL).path))
        let translationURL = SubtitleTranslationTrackStore.fileURL(for: fcpxmlURL)
        #expect(fm.fileExists(atPath: translationURL.path))
        #expect(
            SubtitleTranslationTrackStore.restore(projectURL: fcpxmlURL)
                == translationState
        )
        #expect(result.assetsDirectoryURL.lastPathComponent == "MyProject.assets")
        #expect(result.sidecarURL.lastPathComponent == "taption-project.json")
        #expect(result.srtSidecarURL.lastPathComponent == "MyProject.srt")
        #expect(result.clipCount == 2)
        let manifestText = try String(contentsOf: result.manifestURL, encoding: .utf8)
        #expect(manifestText.contains(SubtitleLearningPolicyLibrary.libraryVersion))
        #expect(manifestText.contains(SubtitleLearningPolicyLibrary.sourceSHA256))
        #expect(manifestText.contains("7aaf2f4d25d48135e0d5569ac4a4e9f76c74a07ad4ff98de3a01adeea2846c55"))
        #expect(manifestText.contains("subtitle_translation_tracks"))
        #expect(manifestText.contains(SubtitleTranslationTrackStore.filename))

        // FCPXML re-parses to the clip spine + subtitle.
        let xml = try String(contentsOf: result.projectURL, encoding: .utf8)
        let recon = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(recon.clips.count == 2)
        #expect(recon.clips[1].timelineStartFrame == 100)
        #expect(recon.subtitles.count == 2)
        #expect(recon.subtitles.first?.text == "cap")

        // Manifest hashes validate before app-only state is accepted.
        let loadedState = try TaptionFCPXMLProjectAssetsReader.validatedState(for: fcpxmlURL)
        let state = try #require(loadedState)
        let decoded = state.editEnvironment
        #expect(decoded.schemaVersion == TaptionEditEnvironment.currentSchemaVersion)
        #expect(decoded.editor?.lastPlayheadFrame == 42)
        #expect(decoded.editor?.selectedNLEClipID == "fcpxml_clip_1")
        #expect(decoded.editor?.subtitleStorage == "external_srt")
        #expect(decoded.media?.mediaSource == "file")
        #expect(state.markers == markers)
        #expect(state.speechAnalysisProvenances == expectedProvenances)
        #expect(
            try TaptionFCPXMLProjectAssetsReader.validatedSpeechTimelineAnalysis(
                for: fcpxmlURL
            ) == speechTimelineAnalysis
        )
        #expect(speechTimelineAnalysis.boundaryDecisions == [boundaryDecision])
    }

    @Test func sidecarPreservesStableClipPairTransitionAndDefaultsMissingFieldToEmpty() throws {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("FCPXMLTransition-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: directory) }

        let source = URL(fileURLWithPath: "/tmp/transition-sidecar.mov")
        let transition = NLEClipTransition(
            leftClipID: "stable-left",
            rightClipID: "stable-right",
            audioMode: .equalPower,
            durationFrames: 15
        )
        let easing = try #require(
            NLETransitionEffectParameter(key: "easing", value: "linear")
        )
        let transitionDetails = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 5,
            framesAfterEditPoint: 10,
            parameters: [easing]
        )
        let filler = TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: 120,
                endFrame: 135,
                fps: 30,
                canvasWidth: 1920,
                canvasHeight: 1080
            )
        ])
        let result = try TaptionFCPXMLProjectWriter().write(
            to: directory.appendingPathComponent("Transition.fcpxml"),
            video: FinalCutProjectExportVideo(
                fileURL: source,
                duration: 4,
                fps: 30,
                width: 1920,
                height: 1080
            ),
            subtitles: [],
            clips: [
                FinalCutProjectExportClip(
                    stableClipID: "stable-left",
                    fileURL: source,
                    displayName: "Left",
                    timelineStart: 0,
                    sourceStart: 0,
                    duration: 2
                ),
                FinalCutProjectExportClip(
                    stableClipID: "stable-right",
                    fileURL: source,
                    displayName: "Right",
                    timelineStart: 2,
                    sourceStart: 2,
                    duration: 2
                )
            ],
            clipTransitions: [transition],
            clipTransitionDetails: [transitionDetails],
            environment: .empty,
            styleSettings: .desktopDefault,
            timelineFillerState: filler
        )

        let loadedState = try TaptionFCPXMLProjectAssetsReader.validatedState(
            for: result.projectURL
        )
        let state = try #require(loadedState)
        #expect(state.clipTransitions == [transition])
        #expect(state.clipTransitionDetails == [transitionDetails])
        #expect(state.clips.map(\.clipID) == ["stable-left", "stable-right"])
        #expect(state.timelineFillerState == filler)
        let projectXML = try String(contentsOf: result.projectURL, encoding: .utf8)
        #expect(!projectXML.contains(TaptionTimelineFillerClip.trailingID))

        let data = try Data(contentsOf: result.sidecarURL)
        let jsonObject = try JSONSerialization.jsonObject(with: data)
        var object = try #require(jsonObject as? [String: Any])
        object.removeValue(forKey: "clip_transitions")
        object.removeValue(forKey: "clip_transition_details")
        object.removeValue(forKey: "timeline_filler_state")
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        let legacy = try JSONDecoder().decode(
            TaptionFCPXMLProjectAssetState.self,
            from: legacyData
        )
        #expect(legacy.clipTransitions.isEmpty)
        #expect(legacy.clipTransitionDetails.isEmpty)
        #expect(legacy.timelineFillerState == .empty)
    }

    @Test func writesVideoOnlyProjectWithOneFullDurationBlankSubtitle() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLVideoOnly-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let src = URL(fileURLWithPath: "/tmp/video_only_source.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: src,
            displayName: "video_only_source.mov",
            duration: atFrame(180),
            fps: 30,
            width: 1920,
            height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: src,
                displayName: "video_only_source.mov",
                timelineStart: 0,
                sourceStart: 0,
                duration: lengthFrames(180)
            )
        ]
        let environment = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: 0,
                selectedNLEClipID: nil,
                subtitleStorage: "external_srt",
                subtitleSRTPath: "VideoOnly.srt",
                subtitleSegmentCount: 1,
                canvasDisplay: nil
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: "file",
                photoLibraryIdentifier: nil,
                securityScopedBookmarkBase64: nil
            ),
            sttTracks: nil,
            vad: nil
        )

        let projectSubtitles = ContentViewModel.projectSubtitlesForFCPXMLSave(
            [],
            videoDuration: video.duration
        )
        let result = try TaptionFCPXMLProjectWriter().write(
            to: dir.appendingPathComponent("VideoOnly.fcpxml"),
            video: video,
            subtitles: projectSubtitles,
            clips: clips,
            environment: environment,
            styleSettings: SubtitleStyleSettings()
        )

        #expect(projectSubtitles.count == 1)
        #expect(projectSubtitles[0].start == 0)
        #expect(projectSubtitles[0].end == video.duration)
        #expect(projectSubtitles[0].text.isEmpty)
        #expect(result.subtitleCount == 1)
        #expect(result.clipCount == 1)
        #expect(fm.fileExists(atPath: result.projectURL.path))
        #expect(fm.fileExists(atPath: result.sidecarURL.path))
        #expect(fm.fileExists(atPath: result.srtSidecarURL.path))
        #expect(try String(contentsOf: result.srtSidecarURL, encoding: .utf8).isEmpty)

        let xml = try String(contentsOf: result.projectURL, encoding: .utf8)
        let reconstruction = FinalCutProjectImport.reconstruct(FinalCutProjectImport.parse(xml))
        #expect(reconstruction.clips.count == 1)
        #expect(reconstruction.subtitles.count == 1)
        #expect(reconstruction.subtitles[0].start == 0)
        #expect(abs(reconstruction.subtitles[0].end - video.duration) < (1.0 / video.fps))
        #expect(reconstruction.subtitles[0].text.isEmpty)

        let loadedState = try TaptionFCPXMLProjectAssetsReader.validatedState(for: result.projectURL)
        let decoded = try #require(loadedState).editEnvironment
        #expect(decoded.editor?.subtitleSegmentCount == 1)
        #expect(decoded.media?.mediaSource == "file")
    }

    @Test func backsUpPreviousSrtAsSingleFixedFile() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLBackup-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let src = URL(fileURLWithPath: "/tmp/backup_source.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: src, displayName: "backup_source.mov",
            duration: atFrame(60), fps: 30, width: 1920, height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(fileURL: src, displayName: "A",
                                      timelineStart: 0, sourceStart: 0, duration: lengthFrames(60))
        ]
        let writer = TaptionFCPXMLProjectWriter()
        let fcpxmlURL = dir.appendingPathComponent("Proj.fcpxml")

        func save(_ text: String, at now: Date) throws {
            _ = try writer.write(
                to: fcpxmlURL, video: video,
                subtitles: [SubtitleSegment(index: 1, start: atFrame(5), end: atFrame(20), text: text)],
                clips: clips, environment: .empty, styleSettings: SubtitleStyleSettings(), now: now
            )
        }
        func backups() -> [URL] {
            let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
            let all = (try? fm.contentsOfDirectory(at: assets, includingPropertiesForKeys: nil)) ?? []
            return all.filter {
                $0.lastPathComponent == "Proj.backup.srt"
            }
        }

        let t1 = Date(timeIntervalSince1970: 1_600_000_000)
        let t2 = Date(timeIntervalSince1970: 1_600_003_600) // +1h → different minute
        let t3 = Date(timeIntervalSince1970: 1_600_007_200) // +2h

        // First save: creates Proj.srt, nothing to back up.
        try save("AAA", at: t1)
        #expect(backups().isEmpty)

        // Second save: previous (AAA) becomes the single backup; current is BBB.
        try save("BBB", at: t2)
        let afterSecond = backups()
        #expect(afterSecond.count == 1)
        #expect(try String(contentsOf: afterSecond[0], encoding: .utf8).contains("AAA"))

        // Third save: the old backup is replaced (still one), holding the new
        // "previous" (BBB); current srt is CCC.
        try save("CCC", at: t3)
        let afterThird = backups()
        #expect(afterThird.count == 1)
        #expect(try String(contentsOf: afterThird[0], encoding: .utf8).contains("BBB"))
        let currentSRT = TaptionFCPXMLProjectWriter.srtSidecarURL(for: fcpxmlURL)
        #expect(try String(contentsOf: currentSRT, encoding: .utf8).contains("CCC"))
    }

    @Test func manifestValidationFailsAfterCanonicalSRTTamper() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLTamper-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let source = URL(fileURLWithPath: "/tmp/tamper.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: source,
            duration: 2,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let result = try TaptionFCPXMLProjectWriter().write(
            to: dir.appendingPathComponent("tamper.fcpxml"),
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "original")],
            clips: [],
            environment: .empty,
            styleSettings: .desktopDefault
        )
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedState(for: result.projectURL) != nil)

        try "tampered".write(to: result.srtSidecarURL, atomically: true, encoding: .utf8)
        #expect(throws: TaptionFCPXMLProjectAssetsError.self) {
            try TaptionFCPXMLProjectAssetsReader.validatedState(for: result.projectURL)
        }
    }

    @Test func requiredSubtitleMetadataRestoresCueAvatarPerformanceOnCanonicalSRT() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLSubtitleMetadata-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let source = URL(fileURLWithPath: "/tmp/subtitle_metadata.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: source,
            duration: 2,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(pack: .expression, tile: 8),
            animationSeed: 991
        )
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Hello\nWorld",
            speaker: "00",
            speakerLineAssignments: ["00", "01"],
            speakerAvatarLinePerformances: [nil, performance]
        )
        let result = try TaptionFCPXMLProjectWriter().write(
            to: dir.appendingPathComponent("Metadata.fcpxml"),
            video: video,
            subtitles: [subtitle],
            clips: [],
            environment: .empty,
            styleSettings: .desktopDefault,
            now: Date(timeIntervalSince1970: 1_600_000_000)
        )

        let metadataURL = TaptionFCPXMLProjectWriter.subtitleMetadataSidecarURL(
            for: result.projectURL
        )
        #expect(fm.fileExists(atPath: metadataURL.path))
        let validatedMetadata = try TaptionFCPXMLProjectAssetsReader.validatedSubtitleMetadata(
            for: result.projectURL
        )
        let metadata = try #require(validatedMetadata)
        let parsed = SRTParser.parse(
            try String(contentsOf: result.srtSidecarURL, encoding: .utf8)
        )
        let application = metadata.applying(to: parsed)

        #expect(application.didApplySegmentMetadata)
        #expect(application.subtitles.first?.speakerLineAssignments == ["00", "01"])
        #expect(application.subtitles.first?.speakerAvatarLinePerformances == [nil, performance])
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedState(for: result.projectURL) != nil)

        var tampered = try Data(contentsOf: metadataURL)
        tampered.append(0x20)
        try tampered.write(to: metadataURL, options: .atomic)
        #expect(throws: TaptionFCPXMLProjectAssetsError.self) {
            try TaptionFCPXMLProjectAssetsReader.validatedState(for: result.projectURL)
        }
    }

    @Test func externalSubtitleAssetsClipSignedTimesToTheZeroBasedDomain() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLSignedSubtitle-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/signed_subtitle.mov"),
            duration: 2,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let result = try TaptionFCPXMLProjectWriter().write(
            to: dir.appendingPathComponent("Signed.fcpxml"),
            video: video,
            subtitles: [
                SubtitleSegment(index: 1, start: -1, end: -0.1, text: "Before zero"),
                SubtitleSegment(
                    index: 2,
                    start: -0.5,
                    end: 0.25,
                    text: "Crosses zero",
                    speaker: "00"
                ),
                SubtitleSegment(index: 3, start: 1, end: 1.5, text: "After zero")
            ],
            clips: [],
            environment: .empty,
            styleSettings: .desktopDefault
        )

        let srt = try String(contentsOf: result.srtSidecarURL, encoding: .utf8)
        let xml = try String(contentsOf: result.projectURL, encoding: .utf8)
        #expect(!srt.contains("Before zero"))
        #expect(!xml.contains("Before zero"))
        #expect(srt.contains("00:00:00,000 --> 00:00:00,250"))
        #expect(srt.contains("Crosses zero"))
        #expect(srt.contains("After zero"))

        let validatedMetadata = try TaptionFCPXMLProjectAssetsReader.validatedSubtitleMetadata(
            for: result.projectURL
        )
        let metadata = try #require(validatedMetadata)
        let application = metadata.applying(to: SRTParser.parse(srt))
        #expect(application.subtitles.count == 2)
        #expect(application.subtitles.map(\.text) == ["Crosses zero", "After zero"])
        #expect(application.subtitles.first?.start == 0)
    }

    @Test func failedAvatarCommitRollsBackCanonicalProjectGeneration() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
            .appendingPathComponent("FCPXMLAvatarRollback-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let source = URL(fileURLWithPath: "/tmp/avatar_rollback.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: source,
            duration: 2,
            fps: 30,
            width: 1920,
            height: 1080
        )
        let projectURL = dir.appendingPathComponent("Rollback.fcpxml")
        let writer = TaptionFCPXMLProjectWriter()
        _ = try writer.write(
            to: projectURL,
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Before")],
            clips: [],
            environment: .empty,
            styleSettings: .desktopDefault
        )
        let canonicalURLs = [
            projectURL,
            TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL),
            TaptionFCPXMLProjectWriter.sidecarURL(for: projectURL),
            TaptionFCPXMLProjectWriter.projectUserSettingsURL(for: projectURL),
            SubtitleTranslationTrackStore.fileURL(for: projectURL),
            TaptionFCPXMLProjectWriter.manifestURL(for: projectURL)
        ]
        let previousData = try Dictionary(
            uniqueKeysWithValues: canonicalURLs.map { ($0, try Data(contentsOf: $0)) }
        )
        let staged = SpeakerAvatarProjectAssetStore.StagedSave(
            temporaryDirectoryURL: dir.appendingPathComponent("missing-avatar-stage"),
            destinationDirectoryURL: SpeakerAvatarProjectAssetStore.directoryURL(
                projectURL: projectURL
            ),
            files: []
        )

        do {
            _ = try writer.write(
                to: projectURL,
                video: video,
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "After")],
                clips: [],
                environment: .empty,
                styleSettings: .desktopDefault,
                stagedSpeakerAvatarAssets: staged
            )
            Issue.record("expected staged avatar commit failure")
        } catch {
            // Expected: the staged source does not exist.
        }

        for url in canonicalURLs {
            let expectedData = try #require(previousData[url])
            #expect(try Data(contentsOf: url) == expectedData)
        }
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedState(for: projectURL) != nil)
        #expect(!fm.fileExists(
            atPath: projectURL.deletingPathExtension()
                .appendingPathExtension("assets")
                .appendingPathComponent("Rollback.backup.srt")
                .path
        ))
    }
}
