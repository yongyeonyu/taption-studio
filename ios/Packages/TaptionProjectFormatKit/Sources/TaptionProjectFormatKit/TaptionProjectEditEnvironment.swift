import Foundation

public nonisolated struct TaptionProjectEditEnvironment: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = "TaptionEditEnvironment.v1"

    public var schemaVersion: String
    public var editor: EditorState?
    public var media: MediaIdentity?
    public var sttTracks: [STTTrack]?
    public var vad: VADSettings?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case editor
        case media
        case sttTracks = "stt_tracks"
        case vad
    }

    public nonisolated struct EditorState: Codable, Equatable, Sendable {
        public var lastPlayheadFrame: Int?
        public var selectedNLEClipID: String?
        public var subtitleStorage: String?
        public var subtitleSRTPath: String?
        public var subtitleSegmentCount: Int?
        public var canvasDisplay: CanvasDisplay?
        public var workspace: WorkspaceState?

        enum CodingKeys: String, CodingKey {
            case lastPlayheadFrame = "last_playhead_frame"
            case selectedNLEClipID = "selected_nle_clip_id"
            case subtitleStorage = "subtitle_storage"
            case subtitleSRTPath = "subtitle_srt_path"
            case subtitleSegmentCount = "subtitle_segment_count"
            case canvasDisplay = "canvas_display"
            case workspace
        }

        public init(
            lastPlayheadFrame: Int? = nil,
            selectedNLEClipID: String? = nil,
            subtitleStorage: String? = nil,
            subtitleSRTPath: String? = nil,
            subtitleSegmentCount: Int? = nil,
            canvasDisplay: CanvasDisplay? = nil,
            workspace: WorkspaceState? = nil
        ) {
            self.lastPlayheadFrame = lastPlayheadFrame
            self.selectedNLEClipID = selectedNLEClipID
            self.subtitleStorage = subtitleStorage
            self.subtitleSRTPath = subtitleSRTPath
            self.subtitleSegmentCount = subtitleSegmentCount
            self.canvasDisplay = canvasDisplay
            self.workspace = workspace
        }
    }

    public nonisolated struct WorkspaceState: Codable, Equatable, Sendable {
        public var selectedSubtitleID: String?
        public var selectedSubtitleAnchorFrame: Int?
        public var subtitleListAnchorID: String?
        public var subtitleListAnchorFrame: Int?
        public var timelineZoomScale: Double?
        public var timelineViewportContentOffsetX: Double?
        public var lastEditingTarget: String?

        enum CodingKeys: String, CodingKey {
            case selectedSubtitleID = "selected_subtitle_id"
            case selectedSubtitleAnchorFrame = "selected_subtitle_anchor_frame"
            case subtitleListAnchorID = "subtitle_list_anchor_id"
            case subtitleListAnchorFrame = "subtitle_list_anchor_frame"
            case timelineZoomScale = "timeline_zoom_scale"
            case timelineViewportContentOffsetX = "timeline_viewport_content_offset_x"
            case lastEditingTarget = "last_editing_target"
        }

        public init(
            selectedSubtitleID: String? = nil,
            selectedSubtitleAnchorFrame: Int? = nil,
            subtitleListAnchorID: String? = nil,
            subtitleListAnchorFrame: Int? = nil,
            timelineZoomScale: Double? = nil,
            timelineViewportContentOffsetX: Double? = nil,
            lastEditingTarget: String? = nil
        ) {
            self.selectedSubtitleID = selectedSubtitleID
            self.selectedSubtitleAnchorFrame = selectedSubtitleAnchorFrame
            self.subtitleListAnchorID = subtitleListAnchorID
            self.subtitleListAnchorFrame = subtitleListAnchorFrame
            self.timelineZoomScale = timelineZoomScale
            self.timelineViewportContentOffsetX = timelineViewportContentOffsetX
            self.lastEditingTarget = lastEditingTarget
        }
    }

    public nonisolated struct CanvasDisplay: Codable, Equatable, Sendable {
        public var resolutionPreset: String?
        public var aspectRatioPreset: String?
        public var fitMethod: String?
        public var customWidth: Int?
        public var customHeight: Int?
        public var customAspectWidth: Int?
        public var customAspectHeight: Int?

        enum CodingKeys: String, CodingKey {
            case resolutionPreset = "resolution_preset"
            case aspectRatioPreset = "aspect_ratio_preset"
            case fitMethod = "fit_method"
            case customWidth = "custom_width"
            case customHeight = "custom_height"
            case customAspectWidth = "custom_aspect_width"
            case customAspectHeight = "custom_aspect_height"
        }

        public init(
            resolutionPreset: String? = nil,
            aspectRatioPreset: String? = nil,
            fitMethod: String? = nil,
            customWidth: Int? = nil,
            customHeight: Int? = nil,
            customAspectWidth: Int? = nil,
            customAspectHeight: Int? = nil
        ) {
            self.resolutionPreset = resolutionPreset
            self.aspectRatioPreset = aspectRatioPreset
            self.fitMethod = fitMethod
            self.customWidth = customWidth
            self.customHeight = customHeight
            self.customAspectWidth = customAspectWidth
            self.customAspectHeight = customAspectHeight
        }
    }

    public nonisolated struct MediaIdentity: Codable, Equatable, Sendable {
        public var mediaSource: String?
        public var photoLibraryIdentifier: String?
        public var accessBookmarkBase64: String?

        enum CodingKeys: String, CodingKey {
            case mediaSource = "media_source"
            case photoLibraryIdentifier = "photo_library_identifier"
            case accessBookmarkBase64 = "security_scoped_bookmark_base64"
        }

        public init(
            mediaSource: String? = nil,
            photoLibraryIdentifier: String? = nil,
            accessBookmarkBase64: String? = nil
        ) {
            self.mediaSource = mediaSource
            self.photoLibraryIdentifier = photoLibraryIdentifier
            self.accessBookmarkBase64 = accessBookmarkBase64
        }
    }

    public nonisolated struct STTTrack: Codable, Equatable, Sendable {
        public var id: String
        public var provider: String?
        public var signature: String?

        public init(id: String, provider: String? = nil, signature: String? = nil) {
            self.id = id
            self.provider = provider
            self.signature = signature
        }
    }

    public nonisolated struct VADSettings: Codable, Equatable, Sendable {
        public var enabled: Bool?
        public var threshold: Double?
        public var minSilenceSeconds: Double?
        public var waveformDownsample: Int?

        enum CodingKeys: String, CodingKey {
            case enabled
            case threshold
            case minSilenceSeconds = "min_silence_seconds"
            case waveformDownsample = "waveform_downsample"
        }

        public init(
            enabled: Bool? = nil,
            threshold: Double? = nil,
            minSilenceSeconds: Double? = nil,
            waveformDownsample: Int? = nil
        ) {
            self.enabled = enabled
            self.threshold = threshold
            self.minSilenceSeconds = minSilenceSeconds
            self.waveformDownsample = waveformDownsample
        }
    }

    public nonisolated init(
        schemaVersion: String = TaptionProjectEditEnvironment.currentSchemaVersion,
        editor: EditorState? = nil,
        media: MediaIdentity? = nil,
        sttTracks: [STTTrack]? = nil,
        vad: VADSettings? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.editor = editor
        self.media = media
        self.sttTracks = sttTracks
        self.vad = vad
    }

    public nonisolated static let empty = TaptionProjectEditEnvironment()

    public nonisolated var resolvedSTTTracks: [STTTrack] { sttTracks ?? [] }

    public nonisolated static func decode(from data: Data) throws -> TaptionProjectEditEnvironment {
        try JSONDecoder().decode(TaptionProjectEditEnvironment.self, from: data)
    }

    public nonisolated func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}
