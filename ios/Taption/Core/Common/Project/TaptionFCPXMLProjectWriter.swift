import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import TaptionProjectFormatKit
import TaptionSubtitlePolicy

/// Immutable input captured on the main actor before project disk I/O begins.
///
/// The snapshot keeps the writer independent from `ContentViewModel` and makes
/// one save generation's canonical inputs explicit. The writer still owns file
/// staging, rollback and publication ordering.
nonisolated struct TaptionFCPXMLProjectSaveSnapshot: Equatable, Sendable {
    let destinationURL: URL
    let video: FinalCutProjectExportVideo
    let subtitles: [SubtitleSegment]
    let clips: [FinalCutProjectExportClip]
    let clipTransitions: [NLEClipTransition]
    let clipTransitionDetails: [NLEClipTransitionDetails]
    let environment: TaptionEditEnvironment
    let styleSettings: SubtitleStyleSettings
    let projectUserSettings: TaptionProjectUserSettingsAsset?
    let markers: [TaptionProjectMarkerRecord]
    let timelineFillerState: TaptionTimelineFillerState
    let cutCandidates: TimelineCutBoundaryCandidateStore
    let speechRanges: [WaveformSpeechRange]
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let waveformVADSettings: WaveformVADSensitivitySettings
    let waveformVADEnabled: Bool
    let waveformVADNoiseSuppressionEnabled: Bool
    let speechAnalysisProvenances: [SpeechAnalysisProvenance]
    let speechTimelineAnalysis: SpeechTimelineAnalysis?
    let wordCorrectionRecognitionBaseline: WordCorrectionRecognitionBaseline?
    let referenceTracks: [TaptionFCPXMLProjectAssetState.ReferenceTrackState]
    let subtitleTranslationState: SubtitleTranslationProjectState
    let videoMode: FinalCutProjectExportVideoMode
    let createsSubtitleBackup: Bool
    let stagedSpeakerAvatarAssets: SpeakerAvatarProjectAssetStore.StagedSave?
    let now: Date

    init(
        destinationURL: URL,
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        clips: [FinalCutProjectExportClip],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        environment: TaptionEditEnvironment,
        styleSettings: SubtitleStyleSettings,
        projectUserSettings: TaptionProjectUserSettingsAsset? = nil,
        markers: [TaptionProjectMarkerRecord] = [],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        speechRanges: [WaveformSpeechRange] = [],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        waveformVADSettings: WaveformVADSensitivitySettings = .default,
        waveformVADEnabled: Bool = false,
        waveformVADNoiseSuppressionEnabled: Bool = false,
        speechAnalysisProvenances: [SpeechAnalysisProvenance] = [],
        speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
        wordCorrectionRecognitionBaseline: WordCorrectionRecognitionBaseline? = nil,
        referenceTracks: [TaptionFCPXMLProjectAssetState.ReferenceTrackState] = [],
        subtitleTranslationState: SubtitleTranslationProjectState = .initial,
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        createsSubtitleBackup: Bool = true,
        stagedSpeakerAvatarAssets: SpeakerAvatarProjectAssetStore.StagedSave? = nil,
        now: Date = Date()
    ) {
        self.destinationURL = destinationURL
        self.video = video
        self.subtitles = subtitles
        self.clips = clips
        self.clipTransitions = clipTransitions
        self.clipTransitionDetails = clipTransitionDetails
        self.environment = environment
        self.styleSettings = styleSettings
        self.projectUserSettings = projectUserSettings
        self.markers = markers
        self.timelineFillerState = timelineFillerState
        self.cutCandidates = cutCandidates
        self.speechRanges = speechRanges
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.waveformVADSettings = waveformVADSettings
        self.waveformVADEnabled = waveformVADEnabled
        self.waveformVADNoiseSuppressionEnabled = waveformVADNoiseSuppressionEnabled
        self.speechAnalysisProvenances = speechAnalysisProvenances
        self.speechTimelineAnalysis = speechTimelineAnalysis
        self.wordCorrectionRecognitionBaseline = wordCorrectionRecognitionBaseline
        self.referenceTracks = referenceTracks
        self.subtitleTranslationState = subtitleTranslationState
        self.videoMode = videoMode
        self.createsSubtitleBackup = createsSubtitleBackup
        self.stagedSpeakerAvatarAssets = stagedSpeakerAvatarAssets
        self.now = now
    }
}

nonisolated struct TaptionFCPXMLProjectSaveResult: Equatable, Sendable {
    /// `<name>.fcpxml` — the project spine (clips/cuts/titles).
    let projectURL: URL
    /// `<name>.taption.json` — app-only edit-status sidecar.
    let sidecarURL: URL
    /// `<name>.srt` — plain subtitle sidecar referenced by the fcpxml comment.
    let srtSidecarURL: URL
    /// `<name>.backup.srt` — previous latest subtitle, created by explicit Save only.
    let subtitleBackupURL: URL?
    /// `<name>.assets/project-settings.json` — project-scoped user settings.
    let projectUserSettingsURL: URL
    /// `<name>.assets` — all non-FCPXML project assets.
    let assetsDirectoryURL: URL
    /// `<name>.assets/manifest.json` — versioned asset identity/hash manifest.
    let manifestURL: URL
    let subtitleCount: Int
    let clipCount: Int
}

/// Writes the canonical project as `<name>.fcpxml` plus a sibling
/// `<name>.assets` directory. FCPXML owns clips/cuts and an interoperable title
/// projection; the validated assets SRT owns the canonical subtitle document.
/// The assets directory also owns `manifest.json` and versioned Taption-only state.
///
/// Pure disk I/O (no view model) so the save round trip is unit-testable
/// device-free: parse the emitted `.fcpxml` back with `FinalCutProjectImport`
/// and decode the sidecar with `TaptionEditEnvironment.decode`.
nonisolated struct TaptionFCPXMLProjectWriter {
    let fileManager: FileManager

    nonisolated init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    nonisolated static func assetsDirectoryURL(for fcpxmlURL: URL) -> URL {
        fcpxmlURL.deletingPathExtension().appendingPathExtension("assets")
    }

    /// `<name>.assets/taption-project.json`.
    nonisolated static func sidecarURL(for fcpxmlURL: URL) -> URL {
        assetsDirectoryURL(for: fcpxmlURL).appendingPathComponent("taption-project.json")
    }

    /// `<name>.assets/<name>.srt`.
    nonisolated static func srtSidecarURL(for fcpxmlURL: URL) -> URL {
        assetsDirectoryURL(for: fcpxmlURL).appendingPathComponent(
            "\(fcpxmlURL.deletingPathExtension().lastPathComponent).srt"
        )
    }

    nonisolated static func projectUserSettingsURL(for fcpxmlURL: URL) -> URL {
        assetsDirectoryURL(for: fcpxmlURL).appendingPathComponent("project-settings.json")
    }

    nonisolated static func subtitleMetadataSidecarURL(for fcpxmlURL: URL) -> URL {
        SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtSidecarURL(for: fcpxmlURL))
    }

    /// `<name>.assets/speech-timeline-analysis.json`.
    nonisolated static func speechTimelineAnalysisURL(for fcpxmlURL: URL) -> URL {
        assetsDirectoryURL(for: fcpxmlURL)
            .appendingPathComponent("speech-timeline-analysis.json")
    }

    /// `<name>.assets/recognition-original-subtitles.json`.
    nonisolated static func recognitionOriginalSubtitlesURL(for fcpxmlURL: URL) -> URL {
        assetsDirectoryURL(for: fcpxmlURL)
            .appendingPathComponent("recognition-original-subtitles.json")
    }

    nonisolated static func manifestURL(for fcpxmlURL: URL) -> URL {
        assetsDirectoryURL(for: fcpxmlURL).appendingPathComponent("manifest.json")
    }

    /// The canonical files one save generation publishes, in write order.
    ///
    /// This is the single source of truth for both recovery layers: the in-memory
    /// rollback snapshots and the on-disk save journal both snapshot exactly this
    /// set. Adding a canonical file here is what makes it recoverable.
    nonisolated static func saveGenerationTargets(
        for fcpxmlURL: URL
    ) -> [TaptionFCPXMLProjectSaveJournal.Target] {
        let srtURL = srtSidecarURL(for: fcpxmlURL)
        let subtitleBackupURL = fixedSubtitleBackupURL(for: srtURL)
        return [
            TaptionFCPXMLProjectSaveJournal.Target(
                url: fcpxmlURL,
                relativePath: "../\(fcpxmlURL.lastPathComponent)",
                role: "canonical_fcpxml"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: srtURL,
                relativePath: srtURL.lastPathComponent,
                role: "canonical_srt"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: sidecarURL(for: fcpxmlURL),
                relativePath: sidecarURL(for: fcpxmlURL).lastPathComponent,
                role: "taption_project_state"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: projectUserSettingsURL(for: fcpxmlURL),
                relativePath: projectUserSettingsURL(for: fcpxmlURL).lastPathComponent,
                role: "project_user_settings"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: subtitleMetadataSidecarURL(for: fcpxmlURL),
                relativePath: subtitleMetadataSidecarURL(for: fcpxmlURL).lastPathComponent,
                role: "subtitle_metadata"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: speechTimelineAnalysisURL(for: fcpxmlURL),
                relativePath: speechTimelineAnalysisURL(for: fcpxmlURL).lastPathComponent,
                role: "speech_timeline_analysis"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: recognitionOriginalSubtitlesURL(for: fcpxmlURL),
                relativePath: recognitionOriginalSubtitlesURL(for: fcpxmlURL).lastPathComponent,
                role: "recognition_original_subtitles"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: SubtitleTranslationTrackStore.fileURL(for: fcpxmlURL),
                relativePath: SubtitleTranslationTrackStore.fileURL(for: fcpxmlURL)
                    .lastPathComponent,
                role: "subtitle_translation_tracks"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: manifestURL(for: fcpxmlURL),
                relativePath: manifestURL(for: fcpxmlURL).lastPathComponent,
                role: "manifest"
            ),
            TaptionFCPXMLProjectSaveJournal.Target(
                url: subtitleBackupURL,
                relativePath: subtitleBackupURL.lastPathComponent,
                role: "subtitle_backup"
            )
        ]
    }

    nonisolated func write(
        snapshot: TaptionFCPXMLProjectSaveSnapshot
    ) throws -> TaptionFCPXMLProjectSaveResult {
        try write(
            to: snapshot.destinationURL,
            video: snapshot.video,
            subtitles: snapshot.subtitles,
            clips: snapshot.clips,
            clipTransitions: snapshot.clipTransitions,
            clipTransitionDetails: snapshot.clipTransitionDetails,
            environment: snapshot.environment,
            styleSettings: snapshot.styleSettings,
            projectUserSettings: snapshot.projectUserSettings,
            markers: snapshot.markers,
            timelineFillerState: snapshot.timelineFillerState,
            cutCandidates: snapshot.cutCandidates,
            speechRanges: snapshot.speechRanges,
            videoCanvasDisplaySettings: snapshot.videoCanvasDisplaySettings,
            waveformVADSettings: snapshot.waveformVADSettings,
            waveformVADEnabled: snapshot.waveformVADEnabled,
            waveformVADNoiseSuppressionEnabled: snapshot.waveformVADNoiseSuppressionEnabled,
            speechAnalysisProvenances: snapshot.speechAnalysisProvenances,
            speechTimelineAnalysis: snapshot.speechTimelineAnalysis,
            wordCorrectionRecognitionBaseline: snapshot.wordCorrectionRecognitionBaseline,
            referenceTracks: snapshot.referenceTracks,
            subtitleTranslationState: snapshot.subtitleTranslationState,
            videoMode: snapshot.videoMode,
            createsSubtitleBackup: snapshot.createsSubtitleBackup,
            stagedSpeakerAvatarAssets: snapshot.stagedSpeakerAvatarAssets,
            now: snapshot.now
        )
    }

    nonisolated func write(
        to fcpxmlURL: URL,
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        clips: [FinalCutProjectExportClip],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        environment: TaptionEditEnvironment,
        styleSettings: SubtitleStyleSettings,
        projectUserSettings: TaptionProjectUserSettingsAsset? = nil,
        markers: [TaptionProjectMarkerRecord] = [],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        speechRanges: [WaveformSpeechRange] = [],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        waveformVADSettings: WaveformVADSensitivitySettings = .default,
        waveformVADEnabled: Bool = false,
        waveformVADNoiseSuppressionEnabled: Bool = false,
        speechAnalysisProvenances: [SpeechAnalysisProvenance] = [],
        speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
        wordCorrectionRecognitionBaseline: WordCorrectionRecognitionBaseline? = nil,
        referenceTracks: [TaptionFCPXMLProjectAssetState.ReferenceTrackState] = [],
        subtitleTranslationState: SubtitleTranslationProjectState = .initial,
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        createsSubtitleBackup: Bool = true,
        stagedSpeakerAvatarAssets: SpeakerAvatarProjectAssetStore.StagedSave? = nil,
        now: Date = Date()
    ) throws -> TaptionFCPXMLProjectSaveResult {
        let directoryURL = fcpxmlURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let assetsDirectoryURL = Self.assetsDirectoryURL(for: fcpxmlURL)
        try fileManager.createDirectory(at: assetsDirectoryURL, withIntermediateDirectories: true)
        let srtURL = Self.srtSidecarURL(for: fcpxmlURL)
        let sidecar = Self.sidecarURL(for: fcpxmlURL)
        let projectUserSettingsURL = Self.projectUserSettingsURL(for: fcpxmlURL)
        let subtitleMetadataURL = Self.subtitleMetadataSidecarURL(for: fcpxmlURL)
        let speechTimelineAnalysisURL = Self.speechTimelineAnalysisURL(for: fcpxmlURL)
        let recognitionOriginalSubtitlesURL = Self.recognitionOriginalSubtitlesURL(for: fcpxmlURL)
        let subtitleTranslationURL = SubtitleTranslationTrackStore.fileURL(for: fcpxmlURL)
        let manifestURL = Self.manifestURL(for: fcpxmlURL)
        // One list, two layers. `rollbackSnapshots` is the in-process layer that
        // dies with the process; the journal is the on-disk layer that survives a
        // kill mid-save and makes the next open decidable. Sharing the list keeps
        // the two from drifting apart.
        let generationTargets = Self.saveGenerationTargets(for: fcpxmlURL)
        let rollbackSnapshots: [TaptionFCPXMLProjectFileSnapshot]
        do {
            rollbackSnapshots = try generationTargets.map {
                try TaptionFCPXMLProjectFileSnapshot.capture(
                    url: $0.url,
                    fileManager: fileManager
                )
            }
        } catch {
            if let stagedSpeakerAvatarAssets {
                SpeakerAvatarProjectAssetStore.discard(
                    stagedSpeakerAvatarAssets,
                    fileManager: fileManager
                )
            }
            throw error
        }

        let journal: TaptionFCPXMLProjectSaveJournalSession
        do {
            journal = try TaptionFCPXMLProjectSaveJournal.begin(
                fcpxmlURL: fcpxmlURL,
                targets: generationTargets,
                avatarDirectoryName: stagedSpeakerAvatarAssets == nil
                    ? nil
                    : SpeakerAvatarProjectAssetStore.directoryName,
                startedAt: now,
                fileManager: fileManager
            )
        } catch {
            if let stagedSpeakerAvatarAssets {
                SpeakerAvatarProjectAssetStore.discard(
                    stagedSpeakerAvatarAssets,
                    fileManager: fileManager
                )
            }
            throw error
        }

        do {
            // Explicit Save preserves the previous latest subtitle as one fixed
            // backup. Autosave skips this and updates only the latest subtitle.
            let subtitleBackupURL = createsSubtitleBackup
                ? try backupPreviousSRTIfPresent(srtURL: srtURL)
                : nil

            // SRT uses the normalized style (matches the .aissproj / FCPXML export
            // paths); the fcpxml references this sidecar by name.
            let srtContents = SRTExport.contents(
                for: subtitles,
                speakerColorMode: .plain,
                styleSettings: styleSettings.normalized
            )
            try srtContents.write(to: srtURL, atomically: true, encoding: .utf8)

            // Per-cue speaker/avatar metadata is a required project asset rather
            // than a frame-cache-only optimization. It is hash-bound by the main
            // manifest and reapplied to the canonical SRT on the slow open path.
            let subtitleMetadata = Self.subtitleMetadataSnapshot(
                subtitles: subtitles,
                styleSettings: styleSettings,
                savedAt: now
            )
            let writtenSubtitleMetadataURL = try SubtitleMetadataSidecar.sync(
                snapshot: subtitleMetadata,
                alongside: srtURL,
                removeItem: { try fileManager.removeItem(at: $0) }
            )

            // A freshly imported, unedited video has one full-length NLE clip. The
            // multiclip exporter splits a connected title at every clip boundary;
            // using the equivalent single-asset spine here preserves the owner's
            // required one full-duration blank subtitle as exactly one row when the
            // project is reopened. Trimmed or genuinely multiclip projects retain
            // their explicit clip spine.
            let fcpxmlClips: [FinalCutProjectExportClip]
            if !videoMode.includesVideoReference {
                fcpxmlClips = []
            } else if subtitles.count == 1,
               subtitles[0].source == "video_only_project_placeholder",
               clips.count == 1,
               clips[0].timelineStart == 0,
               clips[0].sourceStart == 0,
               abs(clips[0].duration - video.duration) <= max(0.05, 1 / max(1, video.fps)) {
                fcpxmlClips = []
            } else {
                fcpxmlClips = clips
            }

            let xml = try FinalCutProjectExport.makeXML(
                video: video,
                subtitles: subtitles,
                srtSidecarURL: srtURL,
                videoMode: videoMode,
                mediaReferenceMode: .absolute,
                styleSettings: styleSettings,
                clips: fcpxmlClips,
                clipTransitions: clipTransitions,
                clipTransitionDetails: clipTransitionDetails,
                allowsEmptySubtitles: true
            )
            try xml.write(to: fcpxmlURL, atomically: true, encoding: .utf8)

            let projectState = TaptionFCPXMLProjectAssetState(
                editEnvironment: environment,
                subtitleStyle: styleSettings.normalized,
                cutEvidence: cutCandidates.candidates.map {
                    TaptionFCPXMLProjectAssetState.CutEvidence(
                        frame: $0.frame,
                        kind: $0.kind.rawValue,
                        origin: $0.origin.rawValue
                    )
                },
                cutEvidenceTotalFrames: cutCandidates.totalFrames,
                speechRanges: speechRanges,
                videoCanvasDisplaySettings: videoCanvasDisplaySettings,
                waveformVADSettings: waveformVADSettings,
                waveformVADEnabled: waveformVADEnabled,
                waveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
                speechAnalysisProvenances: speechAnalysisProvenances,
                markers: markers,
                timelineFillerState: timelineFillerState,
                referenceTracks: referenceTracks,
                clipTransitions: clipTransitions,
                clipTransitionDetails: clipTransitionDetails,
                clips: clips.map {
                    TaptionFCPXMLProjectAssetState.ClipState(
                        clipID: $0.stableClipID,
                        displayName: $0.displayName,
                        timelineStart: $0.timelineStart,
                        sourceStart: $0.sourceStart,
                        duration: $0.duration,
                        sourceURL: $0.fileURL?.absoluteString,
                        // Persist the app-only lineage the FCPXML spine drops so a
                        // reopen restores the exact per-instance identity and real
                        // media length (rev430 atomic C).
                        sourceInstanceID: $0.sourceInstanceID,
                        sourceMediaFrameCount: $0.sourceMediaFrameCount
                    )
                }
            )
            let projectStateData = try Self.sortedJSONEncoder.encode(projectState)
            try projectStateData.write(to: sidecar, options: .atomic)

            let resolvedProjectUserSettings = projectUserSettings ?? TaptionProjectUserSettingsAsset(
                subtitleStyle: styleSettings,
                editorInterfaceSettings: .factoryDefault,
                videoCanvasDisplaySettings: videoCanvasDisplaySettings,
                clipAnalysisPrecisionStep: TaptionFactoryDefaults.current.clipAnalysisPrecisionStep,
                autoCutBoundaryDuringVADEnabled: TaptionFactoryDefaults.current.autoCutBoundaryDuringVADEnabled,
                subtitleAutoSnapToCutEnabled: TaptionFactoryDefaults.current.subtitleAutoSnapToCutEnabled
            )
            try Self.sortedJSONEncoder.encode(resolvedProjectUserSettings)
                .write(to: projectUserSettingsURL, options: .atomic)

            let writtenSpeechTimelineAnalysisURL: URL?
            if let speechTimelineAnalysis {
                guard speechTimelineAnalysis.schema == SpeechTimelineAnalysis.currentSchema else {
                    throw TaptionFCPXMLProjectAssetsError.invalidSpeechTimelineAnalysis
                }
                try Self.sortedJSONEncoder.encode(speechTimelineAnalysis)
                    .write(to: speechTimelineAnalysisURL, options: .atomic)
                writtenSpeechTimelineAnalysisURL = speechTimelineAnalysisURL
            } else {
                if fileManager.fileExists(atPath: speechTimelineAnalysisURL.path) {
                    try fileManager.removeItem(at: speechTimelineAnalysisURL)
                }
                writtenSpeechTimelineAnalysisURL = nil
            }

            let writtenRecognitionOriginalSubtitlesURL: URL?
            if let wordCorrectionRecognitionBaseline {
                guard wordCorrectionRecognitionBaseline.isValid else {
                    throw TaptionFCPXMLProjectAssetsError.invalidRecognitionBaseline
                }
                try Self.sortedJSONEncoder.encode(wordCorrectionRecognitionBaseline)
                    .write(to: recognitionOriginalSubtitlesURL, options: .atomic)
                writtenRecognitionOriginalSubtitlesURL = recognitionOriginalSubtitlesURL
            } else {
                if fileManager.fileExists(atPath: recognitionOriginalSubtitlesURL.path) {
                    try fileManager.removeItem(at: recognitionOriginalSubtitlesURL)
                }
                writtenRecognitionOriginalSubtitlesURL = nil
            }

            guard SubtitleTranslationTrackStore.save(
                subtitleTranslationState,
                projectURL: fcpxmlURL,
                fileManager: fileManager
            ) else {
                throw TaptionFCPXMLProjectAssetsError.invalidSubtitleTranslationState
            }

            var manifestEntries = [
                try Self.manifestEntry(
                    url: fcpxmlURL,
                    relativePath: "../\(fcpxmlURL.lastPathComponent)",
                    role: "canonical_fcpxml"
                ),
                try Self.manifestEntry(
                    url: srtURL,
                    relativePath: srtURL.lastPathComponent,
                    role: "canonical_srt"
                ),
                try Self.manifestEntry(
                    url: sidecar,
                    relativePath: sidecar.lastPathComponent,
                    role: "taption_project_state"
                ),
                try Self.manifestEntry(
                    url: projectUserSettingsURL,
                    relativePath: projectUserSettingsURL.lastPathComponent,
                    role: "project_user_settings"
                ),
                try Self.manifestEntry(
                    url: subtitleTranslationURL,
                    relativePath: subtitleTranslationURL.lastPathComponent,
                    role: "subtitle_translation_tracks"
                )
            ]
            if let writtenSubtitleMetadataURL {
                manifestEntries.append(
                    try Self.manifestEntry(
                        url: writtenSubtitleMetadataURL,
                        relativePath: writtenSubtitleMetadataURL.lastPathComponent,
                        role: "subtitle_metadata"
                    )
                )
            }
            if let writtenSpeechTimelineAnalysisURL {
                manifestEntries.append(
                    try Self.manifestEntry(
                        url: writtenSpeechTimelineAnalysisURL,
                        relativePath: writtenSpeechTimelineAnalysisURL.lastPathComponent,
                        role: "speech_timeline_analysis"
                    )
                )
            }
            if let writtenRecognitionOriginalSubtitlesURL {
                manifestEntries.append(
                    try Self.manifestEntry(
                        url: writtenRecognitionOriginalSubtitlesURL,
                        relativePath: writtenRecognitionOriginalSubtitlesURL.lastPathComponent,
                        role: "recognition_original_subtitles"
                    )
                )
            }
            for stagedFile in stagedSpeakerAvatarAssets?.files ?? [] {
                manifestEntries.append(
                    try Self.manifestEntry(
                        url: stagedFile.sourceURL,
                        relativePath: stagedFile.relativePath,
                        role: "speaker_avatar_asset"
                    )
                )
            }
            let manifest = TaptionProjectAssetManifest(
                projectFilename: fcpxmlURL.lastPathComponent,
                policyVersion: SubtitleLearningPolicyLibrary.libraryVersion,
                policySHA256: SubtitleLearningPolicyLibrary.sourceSHA256,
                entries: manifestEntries
            )
            try Self.sortedJSONEncoder.encode(manifest).write(to: manifestURL, options: .atomic)

            let result = TaptionFCPXMLProjectSaveResult(
                projectURL: fcpxmlURL,
                sidecarURL: sidecar,
                srtSidecarURL: srtURL,
                subtitleBackupURL: subtitleBackupURL,
                projectUserSettingsURL: projectUserSettingsURL,
                assetsDirectoryURL: assetsDirectoryURL,
                manifestURL: manifestURL,
                subtitleCount: subtitles.count,
                clipCount: clips.count
            )
            if let stagedSpeakerAvatarAssets {
                // The manifest lists avatar files, so the install has to finish
                // before the commit marker: committing earlier would let a kill
                // between the two publish a generation whose avatars are gone.
                // The live directory is moved aside first because the install
                // replaces the destination in place.
                try journal.suspendAvatar(fileManager: fileManager)
                try SpeakerAvatarProjectAssetStore.commit(
                    stagedSpeakerAvatarAssets,
                    fileManager: fileManager
                )
            }
            try journal.commit(fileManager: fileManager)
            journal.finishCleanup(fileManager: fileManager)
            return result
        } catch {
            let originalError = error
            if let stagedSpeakerAvatarAssets {
                SpeakerAvatarProjectAssetStore.discard(
                    stagedSpeakerAvatarAssets,
                    fileManager: fileManager
                )
            }
            do {
                try journal.restoreSuspendedAvatar(fileManager: fileManager)
                for snapshot in rollbackSnapshots.reversed() {
                    try snapshot.restore(fileManager: fileManager)
                }
            } catch {
                // The journal stays on disk on purpose: the next open retries the
                // rollback from `previous/`, which is the only copy of the
                // pre-save generation that outlives this process.
                throw TaptionFCPXMLProjectWriteTransactionError.rollbackFailed(
                    original: originalError.localizedDescription,
                    rollback: error.localizedDescription
                )
            }
            journal.finishCleanup(fileManager: fileManager)
            throw originalError
        }
    }

    /// Copies the existing `<name>.srt` to `<name>.backup.srt`. The fixed path
    /// atomically replaces the previous backup so exactly one is retained.
    /// No-op on the first save. Backs up the subtitle file only.
    private nonisolated func backupPreviousSRTIfPresent(srtURL: URL) throws -> URL? {
        guard fileManager.fileExists(atPath: srtURL.path) else { return nil }
        let directory = srtURL.deletingLastPathComponent()
        let stem = srtURL.deletingPathExtension().lastPathComponent
        let backupPrefix = "\(stem)_"

        // Remove timestamped backups created by earlier app versions.
        if let entries = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for entry in entries
            where entry.pathExtension.lowercased() == "srt"
                && entry.deletingPathExtension().lastPathComponent.hasPrefix(backupPrefix) {
                try? fileManager.removeItem(at: entry)
            }
        }

        let backupURL = directory.appendingPathComponent("\(stem).backup.srt")
        let previousLatest = try Data(contentsOf: srtURL)
        try previousLatest.write(to: backupURL, options: .atomic)
        return backupURL
    }

    private nonisolated static func fixedSubtitleBackupURL(for srtURL: URL) -> URL {
        srtURL.deletingLastPathComponent().appendingPathComponent(
            "\(srtURL.deletingPathExtension().lastPathComponent).backup.srt"
        )
    }

    private nonisolated static func subtitleMetadataSnapshot(
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings,
        savedAt: Date
    ) -> SubtitleMetadataSidecar? {
        // Match SRTFormatter's export filter exactly. Blank/gap rows are absent
        // from the canonical SRT and therefore cannot participate in cue-index
        // matching on reopen.
        let exportedSubtitles = subtitles.filter { segment in
            guard !segment.isGap,
                  segment.end.isFinite,
                  segment.end >= 0 else {
                return false
            }
            let text = SRTSpeakerColorCodec.formattedLines(
                for: segment,
                mode: .plain
            ).joined(separator: "\n")
            return !text.isEmpty && text != "\u{200B}"
        }
        let storedSegments = exportedSubtitles.enumerated().map { offset, segment in
            let canonicalStart = max(0, segment.start.isFinite ? segment.start : 0)
            let canonicalEnd = max(
                max(0, segment.end.isFinite ? segment.end : 0),
                canonicalStart + 0.1
            )
            let canonicalSegment = SubtitleSegment(
                id: segment.id,
                index: segment.index,
                start: canonicalStart,
                end: canonicalEnd,
                text: segment.text,
                speaker: segment.speaker,
                speakerLineAssignments: segment.speakerLineAssignments,
                speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                isGap: segment.isGap,
                source: segment.source
            )
            return SubtitleMetadataSidecar.StoredSegmentMetadata(
                cueIndex: offset + 1,
                segment: canonicalSegment
            )
        }
        let normalizedStyle = styleSettings.normalized
        guard normalizedStyle.hasSpeakerAppearanceCustomization
                || storedSegments.contains(where: \.hasSpeakerMetadata) else {
            return nil
        }
        return SubtitleMetadataSidecar(
            savedAt: savedAt,
            styleSettings: normalizedStyle,
            segments: storedSegments
        )
    }

    private nonisolated static var sortedJSONEncoder: JSONEncoder {
        TaptionJSONFileStore.makeEncoder(.prettySortedUnescaped)
    }

    private nonisolated static func manifestEntry(
        url: URL,
        relativePath: String,
        role: String
    ) throws -> TaptionProjectAssetManifest.Entry {
        let data = try Data(contentsOf: url)
        return TaptionProjectAssetIntegrity.entry(
            data: data,
            relativePath: relativePath,
            role: role
        )
    }
}

nonisolated struct TaptionFCPXMLProjectFileSnapshot: Sendable {
    let url: URL
    let originalData: Data?

    static func capture(
        url: URL,
        fileManager: FileManager
    ) throws -> TaptionFCPXMLProjectFileSnapshot {
        guard fileManager.fileExists(atPath: url.path) else {
            return TaptionFCPXMLProjectFileSnapshot(url: url, originalData: nil)
        }
        return TaptionFCPXMLProjectFileSnapshot(
            url: url,
            originalData: try Data(contentsOf: url)
        )
    }

    func restore(fileManager: FileManager) throws {
        if let originalData {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try originalData.write(to: url, options: .atomic)
        } else if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }
}

enum TaptionFCPXMLProjectWriteTransactionError: LocalizedError {
    case rollbackFailed(original: String, rollback: String)

    var errorDescription: String? {
        switch self {
        case .rollbackFailed(let original, let rollback):
            return "Taption project save failed (\(original)); rollback also failed (\(rollback))."
        }
    }
}

nonisolated struct TaptionProjectUserSettingsAsset: Codable, Equatable, Sendable {
    static let schema = "taption.project_user_settings.v3"
    static let previousSchema = "taption.project_user_settings.v2"
    static let legacySchema = "taption.project_user_settings.v1"
    static let `default` = TaptionProjectUserSettingsAsset(
        subtitleStyle: .desktopDefault,
        editorInterfaceSettings: .factoryDefault,
        videoCanvasDisplaySettings: TaptionFactoryDefaults.current.videoCanvasDisplay,
        clipAnalysisPrecisionStep: TaptionFactoryDefaults.current.clipAnalysisPrecisionStep,
        autoCutBoundaryDuringVADEnabled: TaptionFactoryDefaults.current.autoCutBoundaryDuringVADEnabled,
        subtitleAutoSnapToCutEnabled: TaptionFactoryDefaults.current.subtitleAutoSnapToCutEnabled,
        silenceCutSplitEnabled: false,
        silenceCutAutoDeleteEnabled: false,
        silenceCutMinimumSeconds: SilenceCutFramePolicy.defaultMinimumSilenceSeconds,
        silenceCutSpeechGuardSeconds: SilenceCutFramePolicy.defaultSpeechGuardSeconds,
        autoCaptionAlignsCutsAndGapsOnStart: TaptionFactoryDefaults.current.autoCaptionAlignsCutsAndGapsOnStart,
        trackpadDetailSearchRate: TaptionFactoryDefaults.current.trackpadDetailSearchRate,
        speakerDiarizationEngineID: TaptionFactoryDefaults.current.speakerDiarizationEngineID
    )

    let schemaVersion: String
    let subtitleStyle: SubtitleStyleSettings
    let editorInterfaceSettings: EditorInterfaceSettings
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let clipAnalysisPrecisionStep: Int
    let autoCutBoundaryDuringVADEnabled: Bool
    let subtitleAutoSnapToCutEnabled: Bool
    let silenceCutSplitEnabled: Bool
    let silenceCutAutoDeleteEnabled: Bool
    let silenceCutMinimumSeconds: Double
    let silenceCutSpeechGuardSeconds: Double
    let autoCaptionAlignsCutsAndGapsOnStart: Bool
    let trackpadDetailSearchRate: Double
    let speakerDiarizationEngineID: String

    init(
        subtitleStyle: SubtitleStyleSettings,
        editorInterfaceSettings: EditorInterfaceSettings,
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings,
        clipAnalysisPrecisionStep: Int,
        autoCutBoundaryDuringVADEnabled: Bool,
        subtitleAutoSnapToCutEnabled: Bool,
        silenceCutSplitEnabled: Bool = false,
        silenceCutAutoDeleteEnabled: Bool = false,
        silenceCutMinimumSeconds: Double = SilenceCutFramePolicy.defaultMinimumSilenceSeconds,
        silenceCutSpeechGuardSeconds: Double = SilenceCutFramePolicy.defaultSpeechGuardSeconds,
        autoCaptionAlignsCutsAndGapsOnStart: Bool = TaptionFactoryDefaults.current.autoCaptionAlignsCutsAndGapsOnStart,
        trackpadDetailSearchRate: Double = TaptionFactoryDefaults.current.trackpadDetailSearchRate,
        speakerDiarizationEngineID: String = TaptionFactoryDefaults.current.speakerDiarizationEngineID
    ) {
        self.schemaVersion = Self.schema
        self.subtitleStyle = subtitleStyle.normalized
        self.editorInterfaceSettings = editorInterfaceSettings.normalized
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.clipAnalysisPrecisionStep = min(10, max(-10, clipAnalysisPrecisionStep))
        self.autoCutBoundaryDuringVADEnabled = autoCutBoundaryDuringVADEnabled
        self.subtitleAutoSnapToCutEnabled = subtitleAutoSnapToCutEnabled
        self.silenceCutAutoDeleteEnabled = silenceCutAutoDeleteEnabled
        self.silenceCutSplitEnabled = silenceCutSplitEnabled || silenceCutAutoDeleteEnabled
        self.silenceCutMinimumSeconds = SilenceCutFramePolicy.normalizedMinimumSilenceSeconds(
            silenceCutMinimumSeconds
        )
        self.silenceCutSpeechGuardSeconds = SilenceCutFramePolicy.normalizedSpeechGuardSeconds(
            silenceCutSpeechGuardSeconds
        )
        self.autoCaptionAlignsCutsAndGapsOnStart = autoCaptionAlignsCutsAndGapsOnStart
        self.trackpadDetailSearchRate = trackpadDetailSearchRate
        self.speakerDiarizationEngineID = speakerDiarizationEngineID
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case subtitleStyle = "subtitle_style"
        case editorInterfaceSettings = "editor_interface_settings"
        case videoCanvasDisplaySettings = "video_canvas_display_settings"
        case clipAnalysisPrecisionStep = "clip_analysis_precision_step"
        case autoCutBoundaryDuringVADEnabled = "auto_cut_boundary_during_vad_enabled"
        case subtitleAutoSnapToCutEnabled = "subtitle_auto_snap_to_cut_enabled"
        case silenceCutSplitEnabled = "silence_cut_split_enabled"
        case silenceCutAutoDeleteEnabled = "silence_cut_auto_delete_enabled"
        case silenceCutMinimumSeconds = "silence_cut_minimum_seconds"
        case silenceCutSpeechGuardSeconds = "silence_cut_speech_guard_seconds"
        case autoCaptionAlignsCutsAndGapsOnStart = "auto_caption_aligns_cuts_and_gaps_on_start"
        case trackpadDetailSearchRate = "trackpad_detail_search_rate"
        case speakerDiarizationEngineID = "speaker_diarization_engine_id"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedSchema = try container.decodeIfPresent(String.self, forKey: .schemaVersion)
            ?? Self.legacySchema
        guard decodedSchema == Self.schema
            || decodedSchema == Self.previousSchema
            || decodedSchema == Self.legacySchema else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion,
                in: container,
                debugDescription: "Unsupported project settings schema"
            )
        }
        let subtitleStyle = try container.decode(SubtitleStyleSettings.self, forKey: .subtitleStyle)
        let editorInterfaceSettings = try container.decode(
            EditorInterfaceSettings.self,
            forKey: .editorInterfaceSettings
        )
        let videoCanvasDisplaySettings = try container.decode(
            VideoCanvasDisplaySettings.self,
            forKey: .videoCanvasDisplaySettings
        )
        let clipAnalysisPrecisionStep = try container.decode(
            Int.self,
            forKey: .clipAnalysisPrecisionStep
        )
        let autoCutBoundaryDuringVADEnabled = try container.decode(
            Bool.self,
            forKey: .autoCutBoundaryDuringVADEnabled
        )
        let subtitleAutoSnapToCutEnabled = try container.decode(
            Bool.self,
            forKey: .subtitleAutoSnapToCutEnabled
        )
        self.init(
            subtitleStyle: subtitleStyle,
            editorInterfaceSettings: editorInterfaceSettings,
            videoCanvasDisplaySettings: videoCanvasDisplaySettings,
            clipAnalysisPrecisionStep: clipAnalysisPrecisionStep,
            autoCutBoundaryDuringVADEnabled: autoCutBoundaryDuringVADEnabled,
            subtitleAutoSnapToCutEnabled: subtitleAutoSnapToCutEnabled,
            silenceCutSplitEnabled: try container.decodeIfPresent(
                Bool.self, forKey: .silenceCutSplitEnabled
            ) ?? false,
            silenceCutAutoDeleteEnabled: try container.decodeIfPresent(
                Bool.self, forKey: .silenceCutAutoDeleteEnabled
            ) ?? false,
            silenceCutMinimumSeconds: try container.decodeIfPresent(
                Double.self, forKey: .silenceCutMinimumSeconds
            ) ?? SilenceCutFramePolicy.defaultMinimumSilenceSeconds,
            silenceCutSpeechGuardSeconds: try container.decodeIfPresent(
                Double.self, forKey: .silenceCutSpeechGuardSeconds
            ) ?? SilenceCutFramePolicy.defaultSpeechGuardSeconds,
            autoCaptionAlignsCutsAndGapsOnStart: decodedSchema == Self.legacySchema
                ? false
                : try container.decode(Bool.self, forKey: .autoCaptionAlignsCutsAndGapsOnStart),
            trackpadDetailSearchRate: decodedSchema == Self.legacySchema
                ? 0.5
                : try container.decode(Double.self, forKey: .trackpadDetailSearchRate),
            speakerDiarizationEngineID: decodedSchema == Self.schema
                ? try container.decode(String.self, forKey: .speakerDiarizationEngineID)
                : TaptionFactoryDefaults.current.speakerDiarizationEngineID
        )
    }
}

nonisolated struct TaptionFCPXMLProjectAssetState: Codable, Equatable, Sendable {
    static let schema = "taption.fcpxml_project_state.v1"

    struct CutEvidence: Codable, Equatable, Sendable {
        let frame: Int
        let kind: String
        let origin: String?
    }

    struct ClipState: Codable, Equatable, Sendable {
        let clipID: String?
        let displayName: String
        let timelineStart: TimeInterval
        let sourceStart: TimeInterval
        let duration: TimeInterval
        let sourceURL: String?
        /// App-only per-instance lineage the interoperable FCPXML spine cannot
        /// carry (rev430 atomic C): the source-instance token (split siblings share
        /// one; independent re-adds stay distinct) and the real source media frame
        /// count (so reopen can tell a full-length split from a tail-trimmed one).
        /// Optional so sidecars written before this metadata existed still decode.
        let sourceInstanceID: String?
        let sourceMediaFrameCount: Int?

        init(
            clipID: String? = nil,
            displayName: String,
            timelineStart: TimeInterval,
            sourceStart: TimeInterval,
            duration: TimeInterval,
            sourceURL: String?,
            sourceInstanceID: String? = nil,
            sourceMediaFrameCount: Int? = nil
        ) {
            self.clipID = clipID
            self.displayName = displayName
            self.timelineStart = timelineStart
            self.sourceStart = sourceStart
            self.duration = duration
            self.sourceURL = sourceURL
            self.sourceInstanceID = sourceInstanceID
            self.sourceMediaFrameCount = sourceMediaFrameCount
        }

    }

    struct ReferenceTrackState: Codable, Equatable, Sendable {
        let key: String
        let source: String
        let role: String
        let format: String
        let segmentCount: Int
        let signature: String
        let originalText: String?

        enum CodingKeys: String, CodingKey {
            case key, source, role, format, signature
            case segmentCount = "segment_count"
            case originalText = "original_text"
        }
    }

    let schemaVersion: String
    let canonicalAuthority: String
    let editEnvironment: TaptionEditEnvironment
    let subtitleStyle: SubtitleStyleSettings
    let cutEvidence: [CutEvidence]
    let cutEvidenceTotalFrames: Int
    let speechRanges: [WaveformSpeechRange]
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let waveformVADSettings: WaveformVADSensitivitySettings
    let waveformVADEnabled: Bool
    let waveformVADNoiseSuppressionEnabled: Bool
    /// Optional so projects saved before provenance v1 continue to decode.
    /// Entries contain no media path or recognized text.
    let speechAnalysisProvenances: [SpeechAnalysisProvenance]?
    /// User-created timeline markers, including their memo text. Optional on
    /// decode so projects written before marker persistence remain valid.
    let markers: [TaptionProjectMarkerRecord]?
    private let storedTimelineFillerState: TaptionTimelineFillerState?
    var timelineFillerState: TaptionTimelineFillerState {
        storedTimelineFillerState ?? .empty
    }
    let referenceTracks: [ReferenceTrackState]
    /// Optional storage keeps v1 sidecars byte-compatible. Public project
    /// semantics always expose a concrete empty collection for a missing key.
    private let storedClipTransitions: [NLEClipTransition]?
    var clipTransitions: [NLEClipTransition] { storedClipTransitions ?? [] }
    private let storedClipTransitionDetails: [NLEClipTransitionDetails]?
    var clipTransitionDetails: [NLEClipTransitionDetails] {
        storedClipTransitionDetails ?? []
    }
    let clips: [ClipState]

    init(
        editEnvironment: TaptionEditEnvironment,
        subtitleStyle: SubtitleStyleSettings,
        cutEvidence: [CutEvidence],
        cutEvidenceTotalFrames: Int,
        speechRanges: [WaveformSpeechRange],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings,
        waveformVADSettings: WaveformVADSensitivitySettings,
        waveformVADEnabled: Bool,
        waveformVADNoiseSuppressionEnabled: Bool,
        speechAnalysisProvenances: [SpeechAnalysisProvenance] = [],
        markers: [TaptionProjectMarkerRecord],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        referenceTracks: [ReferenceTrackState],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        clips: [ClipState]
    ) {
        self.schemaVersion = Self.schema
        self.canonicalAuthority = "fcpxml_clip_spine_and_titles"
        self.editEnvironment = editEnvironment
        self.subtitleStyle = subtitleStyle
        self.cutEvidence = cutEvidence
        self.cutEvidenceTotalFrames = cutEvidenceTotalFrames
        self.speechRanges = speechRanges
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.waveformVADSettings = waveformVADSettings
        self.waveformVADEnabled = waveformVADEnabled
        self.waveformVADNoiseSuppressionEnabled = waveformVADNoiseSuppressionEnabled
        self.speechAnalysisProvenances = SpeechAnalysisProvenance.normalized(
            speechAnalysisProvenances
        )
        self.markers = markers
        self.storedTimelineFillerState = timelineFillerState.isEmpty
            ? nil
            : timelineFillerState
        self.referenceTracks = referenceTracks
        self.storedClipTransitions = clipTransitions.isEmpty ? nil : clipTransitions
        self.storedClipTransitionDetails = clipTransitionDetails.isEmpty
            ? nil
            : clipTransitionDetails
        self.clips = clips
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case canonicalAuthority = "canonical_authority"
        case editEnvironment = "edit_environment"
        case subtitleStyle = "subtitle_style"
        case cutEvidence = "cut_analysis_evidence"
        case cutEvidenceTotalFrames = "cut_analysis_total_frames"
        case speechRanges = "speech_ranges"
        case videoCanvasDisplaySettings = "video_canvas_display_settings"
        case waveformVADSettings = "waveform_vad_settings"
        case waveformVADEnabled = "waveform_vad_enabled"
        case waveformVADNoiseSuppressionEnabled = "waveform_vad_noise_suppression_enabled"
        case speechAnalysisProvenances = "speech_analysis_provenances"
        case markers = "timeline_markers"
        case storedTimelineFillerState = "timeline_filler_state"
        case referenceTracks = "reference_subtitle_tracks"
        case storedClipTransitions = "clip_transitions"
        case storedClipTransitionDetails = "clip_transition_details"
        case clips = "project_graph_clips"
    }
}

enum TaptionFCPXMLProjectAssetsError: LocalizedError {
    case invalidManifest
    case invalidAssetPath(String)
    case assetHashMismatch(String)
    case invalidProjectState
    case invalidProjectUserSettings
    case invalidSubtitleMetadata
    case invalidSpeechTimelineAnalysis
    case invalidRecognitionBaseline
    case invalidSubtitleTranslationState

    var errorDescription: String? {
        switch self {
        case .invalidManifest:
            return "Invalid Taption FCPXML asset manifest."
        case .invalidAssetPath(let path):
            return "Invalid Taption project asset path: \(path)"
        case .assetHashMismatch(let path):
            return "Taption project asset hash mismatch: \(path)"
        case .invalidProjectState:
            return "Invalid Taption project state."
        case .invalidProjectUserSettings:
            return "Invalid Taption project user settings."
        case .invalidSubtitleMetadata:
            return "Invalid Taption project subtitle metadata."
        case .invalidSpeechTimelineAnalysis:
            return "Invalid Taption project speech timeline analysis."
        case .invalidRecognitionBaseline:
            return "Invalid Taption project recognition baseline."
        case .invalidSubtitleTranslationState:
            return "Invalid Taption project subtitle translation state."
        }
    }
}

nonisolated enum TaptionFCPXMLProjectAssetsReader {
    static func validatedState(
        for fcpxmlURL: URL,
        fileManager: FileManager = .default
    ) throws -> TaptionFCPXMLProjectAssetState? {
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: fcpxmlURL)
        guard fileManager.fileExists(atPath: manifestURL.path) else { return nil }
        let manifest = try JSONDecoder().decode(
            TaptionProjectAssetManifest.self,
            from: Data(contentsOf: manifestURL)
        )
        guard manifest.matches(projectFilename: fcpxmlURL.lastPathComponent) else {
            throw TaptionFCPXMLProjectAssetsError.invalidManifest
        }

        let assetsDirectory = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
            .standardizedFileURL
        for entry in manifest.entries {
            // The recognizer baseline is optional learning context. Its own
            // reader authenticates it independently so a corrupt optional
            // baseline cannot reset otherwise valid project assets.
            if entry.role == "recognition_original_subtitles" {
                continue
            }
            let resolvedURL: URL
            if entry.relativePath == "../\(fcpxmlURL.lastPathComponent)" {
                resolvedURL = fcpxmlURL.standardizedFileURL
            } else {
                resolvedURL = assetsDirectory
                    .appendingPathComponent(entry.relativePath)
                    .standardizedFileURL
                guard resolvedURL.path.hasPrefix(assetsDirectory.path + "/") else {
                    throw TaptionFCPXMLProjectAssetsError.invalidAssetPath(entry.relativePath)
                }
            }
            let data = try Data(contentsOf: resolvedURL)
            guard TaptionProjectAssetIntegrity.matches(data, entry: entry) else {
                throw TaptionFCPXMLProjectAssetsError.assetHashMismatch(entry.relativePath)
            }
        }

        let stateURL = TaptionFCPXMLProjectWriter.sidecarURL(for: fcpxmlURL)
        let state = try JSONDecoder().decode(
            TaptionFCPXMLProjectAssetState.self,
            from: Data(contentsOf: stateURL)
        )
        guard state.schemaVersion == TaptionFCPXMLProjectAssetState.schema,
              state.canonicalAuthority == "fcpxml_clip_spine_and_titles",
              NLEClipTransitionDetailsResolver.validatedIndex(
                  state.clipTransitionDetails,
                  matching: state.clipTransitions
              ) != nil else {
            throw TaptionFCPXMLProjectAssetsError.invalidProjectState
        }
        return state
    }

    static func validatedProjectUserSettings(
        for fcpxmlURL: URL,
        fileManager: FileManager = .default
    ) throws -> TaptionProjectUserSettingsAsset? {
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: fcpxmlURL)
        guard fileManager.fileExists(atPath: manifestURL.path) else { return nil }
        let manifest = try JSONDecoder().decode(
            TaptionProjectAssetManifest.self,
            from: Data(contentsOf: manifestURL)
        )
        let settingsURL = TaptionFCPXMLProjectWriter.projectUserSettingsURL(for: fcpxmlURL)
        guard let entry = manifest.entries.first(where: {
            $0.relativePath == settingsURL.lastPathComponent && $0.role == "project_user_settings"
        }) else {
            return nil
        }
        let data = try Data(contentsOf: settingsURL)
        guard TaptionProjectAssetIntegrity.matches(data, entry: entry) else {
            throw TaptionFCPXMLProjectAssetsError.assetHashMismatch(entry.relativePath)
        }
        let settings = try JSONDecoder().decode(TaptionProjectUserSettingsAsset.self, from: data)
        guard settings.schemaVersion == TaptionProjectUserSettingsAsset.schema else {
            throw TaptionFCPXMLProjectAssetsError.invalidProjectUserSettings
        }
        return settings
    }

    static func validatedSubtitleMetadata(
        for fcpxmlURL: URL,
        fileManager: FileManager = .default
    ) throws -> SubtitleMetadataSidecar? {
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: fcpxmlURL)
        guard fileManager.fileExists(atPath: manifestURL.path) else { return nil }
        let manifest = try JSONDecoder().decode(
            TaptionProjectAssetManifest.self,
            from: Data(contentsOf: manifestURL)
        )
        guard manifest.matches(projectFilename: fcpxmlURL.lastPathComponent) else {
            throw TaptionFCPXMLProjectAssetsError.invalidManifest
        }

        let metadataURL = TaptionFCPXMLProjectWriter.subtitleMetadataSidecarURL(for: fcpxmlURL)
        guard let entry = manifest.entries.first(where: {
            $0.relativePath == metadataURL.lastPathComponent && $0.role == "subtitle_metadata"
        }) else {
            return nil
        }
        let data = try Data(contentsOf: metadataURL)
        guard TaptionProjectAssetIntegrity.matches(data, entry: entry) else {
            throw TaptionFCPXMLProjectAssetsError.assetHashMismatch(entry.relativePath)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let metadata = try decoder.decode(SubtitleMetadataSidecar.self, from: data)
        guard metadata.format == SubtitleMetadataSidecar.formatIdentifier,
              metadata.version >= 1,
              metadata.version <= SubtitleMetadataSidecar.currentVersion else {
            throw TaptionFCPXMLProjectAssetsError.invalidSubtitleMetadata
        }
        return metadata
    }

    static func validatedSpeechTimelineAnalysis(
        for fcpxmlURL: URL,
        fileManager: FileManager = .default
    ) throws -> SpeechTimelineAnalysis? {
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: fcpxmlURL)
        guard fileManager.fileExists(atPath: manifestURL.path) else { return nil }
        let manifest = try JSONDecoder().decode(
            TaptionProjectAssetManifest.self,
            from: Data(contentsOf: manifestURL)
        )
        guard manifest.matches(projectFilename: fcpxmlURL.lastPathComponent) else {
            throw TaptionFCPXMLProjectAssetsError.invalidManifest
        }
        let analysisURL = TaptionFCPXMLProjectWriter.speechTimelineAnalysisURL(
            for: fcpxmlURL
        )
        guard let entry = manifest.entries.first(where: {
            $0.relativePath == analysisURL.lastPathComponent
                && $0.role == "speech_timeline_analysis"
        }) else {
            return nil
        }
        let data = try Data(contentsOf: analysisURL)
        guard TaptionProjectAssetIntegrity.matches(data, entry: entry) else {
            throw TaptionFCPXMLProjectAssetsError.assetHashMismatch(entry.relativePath)
        }
        let analysis = try JSONDecoder().decode(SpeechTimelineAnalysis.self, from: data)
        guard analysis.schema == SpeechTimelineAnalysis.currentSchema,
              analysis.totalCanonicalFrames > 0,
              analysis.canonicalFrameRate.numerator > 0,
              analysis.canonicalFrameRate.denominator > 0 else {
            throw TaptionFCPXMLProjectAssetsError.invalidSpeechTimelineAnalysis
        }
        return analysis
    }

    static func validatedRecognitionBaseline(
        for fcpxmlURL: URL,
        fileManager: FileManager = .default
    ) throws -> WordCorrectionRecognitionBaseline? {
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: fcpxmlURL)
        guard fileManager.fileExists(atPath: manifestURL.path) else { return nil }
        let manifest = try JSONDecoder().decode(
            TaptionProjectAssetManifest.self,
            from: Data(contentsOf: manifestURL)
        )
        guard manifest.matches(projectFilename: fcpxmlURL.lastPathComponent) else {
            throw TaptionFCPXMLProjectAssetsError.invalidManifest
        }
        let baselineURL = TaptionFCPXMLProjectWriter.recognitionOriginalSubtitlesURL(
            for: fcpxmlURL
        )
        guard let entry = manifest.entry(
            relativePath: baselineURL.lastPathComponent,
            role: "recognition_original_subtitles"
        ) else {
            return nil
        }
        let data = try Data(contentsOf: baselineURL)
        guard TaptionProjectAssetIntegrity.matches(data, entry: entry) else {
            throw TaptionFCPXMLProjectAssetsError.assetHashMismatch(entry.relativePath)
        }
        let baseline = try JSONDecoder().decode(
            WordCorrectionRecognitionBaseline.self,
            from: data
        )
        guard baseline.isValid else {
            throw TaptionFCPXMLProjectAssetsError.invalidRecognitionBaseline
        }
        return baseline
    }
}
