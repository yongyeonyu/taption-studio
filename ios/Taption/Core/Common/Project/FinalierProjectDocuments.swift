import CoreGraphics
import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import FinalierDecorKit
import FinalierProjectFormatKit

// MARK: - JSON slot bridge

/// Converts app DTOs to and from the opaque JSON slots of
/// `TaptionFinalierDocument`. The package guarantees lossless, deterministic
/// slot bytes; the DTO owners keep their own schemas.
nonisolated enum FinalierJSON {
    static func value<T: Encodable>(_ dto: T) throws -> TaptionFinalierJSONValue {
        try value(from: JSONEncoder().encode(dto))
    }

    static func value(from data: Data) throws -> TaptionFinalierJSONValue {
        try JSONDecoder().decode(TaptionFinalierJSONValue.self, from: data)
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: TaptionFinalierJSONValue) throws -> T {
        try JSONDecoder().decode(type, from: TaptionFinalierCodec.encode(value))
    }

    static func data(from value: TaptionFinalierJSONValue) throws -> Data {
        try TaptionFinalierCodec.encode(value)
    }
}

// MARK: - Documents

/// `timeline.json`: rational fps, total frames and every timeline-owned record in
/// integer frames. No float seconds.
nonisolated struct FinalierTimelineDocument: Codable, Equatable, Sendable {
    typealias Records = AISSProjectTimelineFrameSidecarStore

    /// The version this app writes, owned by `FinalierProjectFormatKit`: v2 adds
    /// `is_deleted` to a clip record, so a project can keep a deleted clip instead
    /// of dropping it; nothing else in the document changed, which is why v1 files
    /// read unchanged (see `readableSchemas`).
    static let schema = TaptionFinalierTimelineSchema.current
    /// Every version this app can open. v1 has no `is_deleted`, and its absence is
    /// read as "nothing was deleted".
    static let readableSchemas: Set<String> = TaptionFinalierTimelineSchema.readable

    let schema: String
    let fps: Records.RationalRate
    let totalFrames: Int
    let clips: [Records.ClipFrameRecord]
    let fillerState: TaptionTimelineFillerState?
    var clipLinks: NLEClipLinks? = nil
    let clipTransitions: [NLEClipTransition]?
    let clipTransitionDetails: [NLEClipTransitionDetails]?
    let cutEvidence: [TaptionFCPXMLProjectAssetState.CutEvidence]
    let cutEvidenceTotalFrames: Int
    let markers: [TaptionProjectMarkerRecord]

    enum CodingKeys: String, CodingKey {
        case schema, fps, clips, markers
        case totalFrames = "total_frames"
        case fillerState = "timeline_filler_state"
        case clipLinks = "clip_links"
        case clipTransitions = "clip_transitions"
        case clipTransitionDetails = "clip_transition_details"
        case cutEvidence = "cut_analysis_evidence"
        case cutEvidenceTotalFrames = "cut_analysis_total_frames"
    }
}

/// `subtitles.json`: stable ids, frame ranges, text, speaker and per-cue avatar
/// performance for every row (including silence rows).
nonisolated struct FinalierSubtitlesDocument: Codable, Equatable, Sendable {
    typealias Records = AISSProjectTimelineFrameSidecarStore
    static let schema = "finalier.subtitles.v1"

    let schema: String
    let fps: Records.RationalRate
    let totalFrames: Int
    let records: [Records.SubtitleFrameRecord]

    enum CodingKeys: String, CodingKey {
        case schema, fps, records
        case totalFrames = "total_frames"
    }
}

/// `settings.json`: project user settings, edit environment, VAD, canvas,
/// reference-track ledger and the project-browser memo.
nonisolated struct FinalierSettingsDocument: Codable, Equatable, Sendable {
    static let schema = "finalier.settings.v1"

    let schema: String
    let userSettings: TaptionProjectUserSettingsAsset
    let editEnvironment: TaptionEditEnvironment
    let speechRanges: [WaveformSpeechRange]
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let waveformVADSettings: WaveformVADSensitivitySettings
    let waveformVADEnabled: Bool
    let waveformVADNoiseSuppressionEnabled: Bool
    let speechAnalysisProvenances: [SpeechAnalysisProvenance]?
    let referenceTracks: [TaptionFCPXMLProjectAssetState.ReferenceTrackState]
    let browserMemo: String?

    enum CodingKeys: String, CodingKey {
        case schema
        case userSettings = "user_settings"
        case editEnvironment = "edit_environment"
        case speechRanges = "speech_ranges"
        case videoCanvasDisplaySettings = "video_canvas_display_settings"
        case waveformVADSettings = "waveform_vad_settings"
        case waveformVADEnabled = "waveform_vad_enabled"
        case waveformVADNoiseSuppressionEnabled = "waveform_vad_noise_suppression_enabled"
        case speechAnalysisProvenances = "speech_analysis_provenances"
        case referenceTracks = "reference_subtitle_tracks"
        case browserMemo = "browser_memo"
    }
}

// MARK: - Save snapshot

/// Immutable input captured on the main actor before any project disk I/O.
/// One snapshot becomes exactly one generation.
nonisolated struct TaptionFinalierSaveSnapshot: Equatable, Sendable {
    let destinationURL: URL
    let subtitles: [SubtitleSegment]
    /// Frame-native timeline clips (`nleTimelineClips`).
    let clips: [AISSProjectMappedClip]
    let fps: Double
    let totalFrames: Int
    let clipTransitions: [NLEClipTransition]
    let clipTransitionDetails: [NLEClipTransitionDetails]
    let environment: TaptionEditEnvironment
    let styleSettings: SubtitleStyleSettings
    let projectUserSettings: TaptionProjectUserSettingsAsset?
    let markers: [TaptionProjectMarkerRecord]
    let timelineFillerState: TaptionTimelineFillerState
    let clipLinks: NLEClipLinks
    let cutCandidates: TimelineCutBoundaryCandidateStore
    let speechRanges: [WaveformSpeechRange]
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let subtitleTypingEffect: SubtitleTypingEffectSettings
    let subtitleEmphasis: SubtitleEmphasis
    /// TXTDCR1205: text stickers and decoration, saved as their own blob.
    let decorDocument: DecorDocument
    let waveformVADSettings: WaveformVADSensitivitySettings
    let waveformVADEnabled: Bool
    let waveformVADNoiseSuppressionEnabled: Bool
    let speechAnalysisProvenances: [SpeechAnalysisProvenance]
    let speechTimelineAnalysis: SpeechTimelineAnalysis?
    let wordCorrectionRecognitionBaseline: WordCorrectionRecognitionBaseline?
    let referenceTracks: [TaptionFCPXMLProjectAssetState.ReferenceTrackState]
    let subtitleTranslationState: SubtitleTranslationProjectState
    /// Nil keeps the memo the project already has.
    let browserMemo: String?
    let stagedSpeakerAvatarAssets: SpeakerAvatarProjectAssetStore.StagedSave?
    let now: Date
    /// True when the destination package was already on disk when this snapshot
    /// was captured. Publishing then refuses to mint a new package (a new
    /// identity) if that package was renamed or deleted in the meantime.
    let packageExistedAtCapture: Bool

    init(
        destinationURL: URL,
        subtitles: [SubtitleSegment],
        clips: [AISSProjectMappedClip],
        fps: Double,
        totalFrames: Int,
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        environment: TaptionEditEnvironment,
        styleSettings: SubtitleStyleSettings,
        projectUserSettings: TaptionProjectUserSettingsAsset? = nil,
        markers: [TaptionProjectMarkerRecord] = [],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        clipLinks: NLEClipLinks = .init(),
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        speechRanges: [WaveformSpeechRange] = [],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        subtitleTypingEffect: SubtitleTypingEffectSettings = .empty,
        subtitleEmphasis: SubtitleEmphasis = .empty,
        decorDocument: DecorDocument = DecorDocument(),
        waveformVADSettings: WaveformVADSensitivitySettings = .default,
        waveformVADEnabled: Bool = false,
        waveformVADNoiseSuppressionEnabled: Bool = false,
        speechAnalysisProvenances: [SpeechAnalysisProvenance] = [],
        speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
        wordCorrectionRecognitionBaseline: WordCorrectionRecognitionBaseline? = nil,
        referenceTracks: [TaptionFCPXMLProjectAssetState.ReferenceTrackState] = [],
        subtitleTranslationState: SubtitleTranslationProjectState = .initial,
        browserMemo: String? = nil,
        stagedSpeakerAvatarAssets: SpeakerAvatarProjectAssetStore.StagedSave? = nil,
        now: Date = Date(),
        packageExistedAtCapture: Bool = false
    ) {
        self.destinationURL = destinationURL
        self.subtitles = subtitles
        self.clips = clips
        self.fps = fps
        self.totalFrames = totalFrames
        self.clipTransitions = clipTransitions
        self.clipTransitionDetails = clipTransitionDetails
        self.environment = environment
        self.styleSettings = styleSettings
        self.projectUserSettings = projectUserSettings
        self.markers = markers
        self.timelineFillerState = timelineFillerState
        self.clipLinks = clipLinks
        self.cutCandidates = cutCandidates
        self.speechRanges = speechRanges
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.subtitleTypingEffect = subtitleTypingEffect
        self.subtitleEmphasis = subtitleEmphasis
        self.decorDocument = decorDocument
        self.waveformVADSettings = waveformVADSettings
        self.waveformVADEnabled = waveformVADEnabled
        self.waveformVADNoiseSuppressionEnabled = waveformVADNoiseSuppressionEnabled
        self.speechAnalysisProvenances = speechAnalysisProvenances
        self.speechTimelineAnalysis = speechTimelineAnalysis
        self.wordCorrectionRecognitionBaseline = wordCorrectionRecognitionBaseline
        self.referenceTracks = referenceTracks
        self.subtitleTranslationState = subtitleTranslationState
        self.browserMemo = browserMemo
        self.stagedSpeakerAvatarAssets = stagedSpeakerAvatarAssets
        self.now = now
        self.packageExistedAtCapture = packageExistedAtCapture
    }
}

// MARK: - Record mapping (pure)

nonisolated enum FinalierTimelineRecordBuilder {
    typealias Records = AISSProjectTimelineFrameSidecarStore

    /// Subtitle rows to half-open frame records. Reuses
    /// `SubtitleTimeEditing.signedFrame` so persisted ranges equal the ones the
    /// timeline cache derives.
    static func subtitleRecords(
        from subtitles: [SubtitleSegment],
        fps: Double
    ) -> [Records.SubtitleFrameRecord] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return subtitles.map { segment in
            let startFrame = SubtitleTimeEditing.signedFrame(for: segment.start, fps: normalizedFPS)
            let endFrame = max(
                startFrame + 1,
                SubtitleTimeEditing.signedFrame(for: segment.end, fps: normalizedFPS)
            )
            return Records.SubtitleFrameRecord(
                id: segment.id.uuidString,
                index: segment.index,
                startFrame: startFrame,
                endFrame: endFrame,
                text: segment.text,
                speaker: segment.speaker,
                isGap: segment.storedAsGap,
                source: segment.source,
                speakerLineAssignments: segment.speakerLineAssignments,
                speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances
            )
        }
    }

    /// Clips to frame records. `mediaRef` returns the reference stored in
    /// `sourceRef` (a `media.json` id inside a package; the absolute URL string
    /// for the legacy-shaped test helper).
    static func clipRecords(
        from clips: [AISSProjectMappedClip],
        mediaRef: (AISSProjectMappedClip) -> String?
    ) -> [Records.ClipFrameRecord] {
        clips.map { clip in
            let rate = FrameTimeQuantizer.rate(for: clip.fps)
            return Records.ClipFrameRecord(
                id: clip.id,
                trackID: clip.timelineTrackID,
                trackType: clip.timelineTrackType,
                trackOrder: clip.timelineTrackOrder,
                order: clip.order,
                kind: clip.kind.rawValue,
                sourceInstanceID: clip.sourceInstanceID,
                sourceRef: mediaRef(clip),
                displayName: clip.displayName,
                timelineStartFrame: clip.timelineStartFrame,
                timelineEndFrame: clip.timelineEndFrame,
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: clip.sourceEndFrame,
                sourceMediaFrameCount: clip.sourceMediaFrameCount,
                sourceFPS: Records.RationalRate(
                    numerator: Int(rate.numerator),
                    denominator: Int(rate.denominator)
                ),
                sourceWidth: Int((clip.sourceSize?.width ?? 0).rounded()),
                sourceHeight: Int((clip.sourceSize?.height ?? 0).rounded()),
                isDeleted: clip.isDeleted
            )
        }
    }
}

extension AISSProjectTimelineFrameSidecarStore.ClipFrameRecord {
    nonisolated func replacingSourceRef(_ sourceRef: String?) -> Self {
        Self(
            id: id, trackID: trackID, trackType: trackType, trackOrder: trackOrder, order: order,
            kind: kind, sourceInstanceID: sourceInstanceID, sourceRef: sourceRef,
            displayName: displayName, timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame, sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame, sourceMediaFrameCount: sourceMediaFrameCount,
            sourceFPS: sourceFPS, sourceWidth: sourceWidth, sourceHeight: sourceHeight,
            isDeleted: isDeleted
        )
    }
}

// MARK: - Document mapping

nonisolated enum FinalierProjectStoreError: LocalizedError, Equatable {
    case invalidTimeline(String)
    case invalidSubtitles(String)
    case invalidSpeechTimelineAnalysis
    case invalidRecognitionBaseline
    case invalidSubtitleTranslationState
    case invalidDocument(String)
    case blobRoleTooLong(String)
    case unsupportedProjectLocation(String)

    var errorDescription: String? {
        switch self {
        case .invalidTimeline(let reason): return "Invalid FINALiER timeline: \(reason)"
        case .invalidSubtitles(let reason): return "Invalid FINALiER subtitles: \(reason)"
        case .invalidSpeechTimelineAnalysis: return "Invalid FINALiER project speech timeline analysis."
        case .invalidRecognitionBaseline: return "Invalid FINALiER project recognition baseline."
        case .invalidSubtitleTranslationState: return "Invalid FINALiER project subtitle translation state."
        case .invalidDocument(let reason): return "Invalid FINALiER project document: \(reason)"
        case .blobRoleTooLong(let path): return "FINALiER project asset path is too long: \(path)"
        case .unsupportedProjectLocation(let path): return "Not a FINALiER project package: \(path)"
        }
    }
}

nonisolated struct FinalierDecodedDocument: Sendable {
    let timeline: FinalierTimelineDocument
    let subtitles: FinalierSubtitlesDocument
    let settings: FinalierSettingsDocument
    let mediaCatalog: TaptionFinalierMediaCatalog
    /// Raw translation envelope bytes (restored into the working set).
    let translationsData: Data
}

nonisolated enum FinalierDocumentMapper {
    typealias Records = AISSProjectTimelineFrameSidecarStore

    /// Builds the five canonical slots for one snapshot. `mediaRefs` maps the
    /// standardized source path of every file clip to its `media.json` id.
    static func makeDocument(
        snapshot: TaptionFinalierSaveSnapshot,
        mediaCatalog: TaptionFinalierMediaCatalog,
        mediaIDByPath: [String: UUID],
        translationsData: Data,
        browserMemo: String?
    ) throws -> TaptionFinalierDocument {
        let fps = FrameClockSync.normalizeFPS(snapshot.fps)
        let rate = FrameTimeQuantizer.rate(for: fps)
        let rational = Records.RationalRate(
            numerator: Int(rate.numerator),
            denominator: Int(rate.denominator)
        )
        let subtitleRecords = FinalierTimelineRecordBuilder
            .subtitleRecords(from: snapshot.subtitles, fps: fps)
            .sorted(by: Records.subtitleOrder)
        let clipRecords = FinalierTimelineRecordBuilder
            .clipRecords(from: snapshot.clips) { clip in
                guard let url = clip.sourceURL else { return nil }
                // File sources reference `media.json`; a non-file source (a Photos
                // identifier URL) is kept verbatim.
                if url.isFileURL, let id = mediaIDByPath[url.standardizedFileURL.path] {
                    return id.uuidString.lowercased()
                }
                return url.absoluteString
            }
            .sorted(by: Records.clipOrder)
        guard Records.validate(subtitleRecords: subtitleRecords) else {
            throw FinalierProjectStoreError.invalidSubtitles("record validation failed")
        }
        guard Records.validate(clipRecords: clipRecords) else {
            throw FinalierProjectStoreError.invalidTimeline("clip record validation failed")
        }
        let totalFrames = max(
            max(snapshot.totalFrames, snapshot.timelineFillerState.totalFrames),
            FrameClockSync.maxUpperFrame(for: snapshot.subtitles, fps: fps)
        )
        let timeline = FinalierTimelineDocument(
            schema: FinalierTimelineDocument.schema,
            fps: rational,
            totalFrames: totalFrames,
            clips: clipRecords,
            fillerState: snapshot.timelineFillerState.isEmpty ? nil : snapshot.timelineFillerState,
            clipLinks: snapshot.clipLinks.isEmpty ? nil : snapshot.clipLinks,
            clipTransitions: snapshot.clipTransitions.isEmpty ? nil : snapshot.clipTransitions,
            clipTransitionDetails: snapshot.clipTransitionDetails.isEmpty
                ? nil
                : snapshot.clipTransitionDetails,
            cutEvidence: snapshot.cutCandidates.candidates.map {
                TaptionFCPXMLProjectAssetState.CutEvidence(
                    frame: $0.frame,
                    kind: $0.kind.rawValue,
                    origin: $0.origin.rawValue
                )
            },
            cutEvidenceTotalFrames: snapshot.cutCandidates.totalFrames,
            markers: snapshot.markers
        )
        let subtitles = FinalierSubtitlesDocument(
            schema: FinalierSubtitlesDocument.schema,
            fps: rational,
            totalFrames: totalFrames,
            records: subtitleRecords
        )
        let userSettings = snapshot.projectUserSettings ?? TaptionProjectUserSettingsAsset(
            subtitleStyle: snapshot.styleSettings,
            editorInterfaceSettings: .factoryDefault,
            videoCanvasDisplaySettings: snapshot.videoCanvasDisplaySettings,
            clipAnalysisPrecisionStep: TaptionFactoryDefaults.current.clipAnalysisPrecisionStep,
            autoCutBoundaryDuringVADEnabled: TaptionFactoryDefaults.current.autoCutBoundaryDuringVADEnabled,
            subtitleAutoSnapToCutEnabled: TaptionFactoryDefaults.current.subtitleAutoSnapToCutEnabled
        )
        let settings = FinalierSettingsDocument(
            schema: FinalierSettingsDocument.schema,
            userSettings: userSettings,
            editEnvironment: snapshot.environment,
            speechRanges: snapshot.speechRanges,
            videoCanvasDisplaySettings: snapshot.videoCanvasDisplaySettings,
            waveformVADSettings: snapshot.waveformVADSettings,
            waveformVADEnabled: snapshot.waveformVADEnabled,
            waveformVADNoiseSuppressionEnabled: snapshot.waveformVADNoiseSuppressionEnabled,
            speechAnalysisProvenances: SpeechAnalysisProvenance.normalized(
                snapshot.speechAnalysisProvenances
            ),
            referenceTracks: snapshot.referenceTracks,
            browserMemo: browserMemo
        )
        return TaptionFinalierDocument(
            timeline: try FinalierJSON.value(timeline),
            subtitles: try FinalierJSON.value(subtitles),
            settings: try FinalierJSON.value(settings),
            translations: try FinalierJSON.value(from: translationsData),
            media: mediaCatalog
        )
    }

    static func decode(_ document: TaptionFinalierDocument) throws -> FinalierDecodedDocument {
        let timeline: FinalierTimelineDocument
        let subtitles: FinalierSubtitlesDocument
        let settings: FinalierSettingsDocument
        do {
            timeline = try FinalierJSON.decode(FinalierTimelineDocument.self, from: document.timeline)
            subtitles = try FinalierJSON.decode(FinalierSubtitlesDocument.self, from: document.subtitles)
            settings = try FinalierJSON.decode(FinalierSettingsDocument.self, from: document.settings)
        } catch {
            throw FinalierProjectStoreError.invalidDocument(String(describing: error))
        }
        guard FinalierTimelineDocument.readableSchemas.contains(timeline.schema),
              subtitles.schema == FinalierSubtitlesDocument.schema,
              settings.schema == FinalierSettingsDocument.schema,
              settings.userSettings.schemaVersion == TaptionProjectUserSettingsAsset.schema else {
            throw FinalierProjectStoreError.invalidDocument("schema")
        }
        guard timeline.fps.numerator > 0, timeline.fps.denominator > 0,
              timeline.fps == subtitles.fps,
              Records.validate(clipRecords: timeline.clips) else {
            throw FinalierProjectStoreError.invalidTimeline("fps or clip records")
        }
        guard Records.validate(subtitleRecords: subtitles.records) else {
            throw FinalierProjectStoreError.invalidSubtitles("records")
        }
        guard NLEClipTransitionDetailsResolver.validatedIndex(
            timeline.clipTransitionDetails ?? [],
            matching: timeline.clipTransitions ?? []
        ) != nil else {
            throw FinalierProjectStoreError.invalidTimeline("transition details")
        }
        let translations = try FinalierJSON.data(from: document.translations)
        return FinalierDecodedDocument(
            timeline: timeline,
            subtitles: subtitles,
            settings: settings,
            mediaCatalog: document.media,
            translationsData: translations
        )
    }

    /// The typed edit state `applyOpenedFCPXMLProject` consumes.
    /// `subtitleTypingEffect` comes from its own generation blob
    /// (`FinalierProjectPaths.subtitleTypingEffectRole`), because the
    /// `settings.json` key set is the format kit's shared contract.
    static func assetState(
        from decoded: FinalierDecodedDocument,
        subtitleTypingEffect: SubtitleTypingEffectSettings = .empty,
        subtitleEmphasis: SubtitleEmphasis = .empty,
        decorDocument: DecorDocument = DecorDocument()
    ) -> TaptionFCPXMLProjectAssetState {
        let timeline = decoded.timeline
        let settings = decoded.settings
        return TaptionFCPXMLProjectAssetState(
            editEnvironment: settings.editEnvironment,
            subtitleStyle: settings.userSettings.subtitleStyle,
            cutEvidence: timeline.cutEvidence,
            cutEvidenceTotalFrames: timeline.cutEvidenceTotalFrames,
            speechRanges: settings.speechRanges,
            videoCanvasDisplaySettings: settings.videoCanvasDisplaySettings,
            waveformVADSettings: settings.waveformVADSettings,
            waveformVADEnabled: settings.waveformVADEnabled,
            waveformVADNoiseSuppressionEnabled: settings.waveformVADNoiseSuppressionEnabled,
            speechAnalysisProvenances: settings.speechAnalysisProvenances ?? [],
            markers: timeline.markers,
            timelineFillerState: timeline.fillerState ?? .empty,
            clipLinks: timeline.clipLinks ?? .init(),
            referenceTracks: settings.referenceTracks,
            clipTransitions: timeline.clipTransitions ?? [],
            clipTransitionDetails: timeline.clipTransitionDetails ?? [],
            subtitleTypingEffect: subtitleTypingEffect,
            subtitleEmphasis: subtitleEmphasis,
            decorDocument: decorDocument
        )
    }
}
