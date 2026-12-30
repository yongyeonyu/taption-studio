import Foundation
import TaptionCoreEngine
import FinalierDecorKit
import FinalierProjectFormatKit

/// Project-scoped user settings that travel inside `settings.json` of a
/// `.finalier` generation. Only the current schema opens; there is no legacy
/// settings migration (owner decision 2026-10-15).
nonisolated struct TaptionProjectUserSettingsAsset: Codable, Equatable, Sendable {
    static let schema = "taption.project_user_settings.v3"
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
        // `.finalier` has no legacy project settings: only the current schema opens.
        guard try container.decode(String.self, forKey: .schemaVersion) == Self.schema else {
            throw DecodingError.dataCorruptedError(
                forKey: .schemaVersion,
                in: container,
                debugDescription: "Unsupported project settings schema"
            )
        }
        self.init(
            subtitleStyle: try container.decode(SubtitleStyleSettings.self, forKey: .subtitleStyle),
            editorInterfaceSettings: try container.decode(
                EditorInterfaceSettings.self,
                forKey: .editorInterfaceSettings
            ),
            videoCanvasDisplaySettings: try container.decode(
                VideoCanvasDisplaySettings.self,
                forKey: .videoCanvasDisplaySettings
            ),
            clipAnalysisPrecisionStep: try container.decode(Int.self, forKey: .clipAnalysisPrecisionStep),
            autoCutBoundaryDuringVADEnabled: try container.decode(
                Bool.self,
                forKey: .autoCutBoundaryDuringVADEnabled
            ),
            subtitleAutoSnapToCutEnabled: try container.decode(
                Bool.self,
                forKey: .subtitleAutoSnapToCutEnabled
            ),
            // Optional silence-cut keys decode to their documented defaults when
            // absent; a present key with a wrong type is still rejected.
            silenceCutSplitEnabled: try container.decodeIfPresent(
                Bool.self,
                forKey: .silenceCutSplitEnabled
            ) ?? false,
            silenceCutAutoDeleteEnabled: try container.decodeIfPresent(
                Bool.self,
                forKey: .silenceCutAutoDeleteEnabled
            ) ?? false,
            silenceCutMinimumSeconds: try container.decodeIfPresent(
                Double.self,
                forKey: .silenceCutMinimumSeconds
            ) ?? SilenceCutFramePolicy.defaultMinimumSilenceSeconds,
            silenceCutSpeechGuardSeconds: try container.decodeIfPresent(
                Double.self,
                forKey: .silenceCutSpeechGuardSeconds
            ) ?? SilenceCutFramePolicy.defaultSpeechGuardSeconds,
            autoCaptionAlignsCutsAndGapsOnStart: try container.decode(
                Bool.self,
                forKey: .autoCaptionAlignsCutsAndGapsOnStart
            ),
            trackpadDetailSearchRate: try container.decode(Double.self, forKey: .trackpadDetailSearchRate),
            speakerDiarizationEngineID: try container.decode(String.self, forKey: .speakerDiarizationEngineID)
        )
    }
}

/// In-memory edit state assembled from the `.finalier` timeline and settings
/// documents. It is the typed input of `applyOpenedFCPXMLProject`; it is never
/// persisted directly (the generation documents are the persistence shape).
nonisolated struct TaptionFCPXMLProjectAssetState: Equatable, Sendable {
    struct CutEvidence: Codable, Equatable, Sendable {
        let frame: Int
        let kind: String
        let origin: String?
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

    let editEnvironment: TaptionEditEnvironment
    let subtitleStyle: SubtitleStyleSettings
    let cutEvidence: [CutEvidence]
    let cutEvidenceTotalFrames: Int
    let speechRanges: [WaveformSpeechRange]
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let waveformVADSettings: WaveformVADSensitivitySettings
    let waveformVADEnabled: Bool
    let waveformVADNoiseSuppressionEnabled: Bool
    /// Entries contain no media path or recognized text.
    let speechAnalysisProvenances: [SpeechAnalysisProvenance]?
    /// User-created timeline markers, including their memo text.
    let markers: [TaptionProjectMarkerRecord]?
    let timelineFillerState: TaptionTimelineFillerState
    let clipLinks: NLEClipLinks
    let referenceTracks: [ReferenceTrackState]
    let clipTransitions: [NLEClipTransition]
    let clipTransitionDetails: [NLEClipTransitionDetails]
    let subtitleTypingEffect: SubtitleTypingEffectSettings
    let subtitleEmphasis: SubtitleEmphasis
    /// TXTDCR1205: text stickers and decoration of the opened project.
    let decorDocument: DecorDocument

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
        clipLinks: NLEClipLinks = .init(),
        referenceTracks: [ReferenceTrackState],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        subtitleTypingEffect: SubtitleTypingEffectSettings = .empty,
        subtitleEmphasis: SubtitleEmphasis = .empty,
        decorDocument: DecorDocument = DecorDocument()
    ) {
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
        self.timelineFillerState = timelineFillerState
        self.clipLinks = clipLinks
        self.referenceTracks = referenceTracks
        self.clipTransitions = clipTransitions
        self.clipTransitionDetails = clipTransitionDetails
        self.subtitleTypingEffect = subtitleTypingEffect
        self.subtitleEmphasis = subtitleEmphasis
        self.decorDocument = decorDocument
    }
}
