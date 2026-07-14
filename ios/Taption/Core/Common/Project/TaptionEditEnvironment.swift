import Foundation

/// App-only edit status persisted alongside a native FCPXML project (the paired
/// `.taption.json` edit-environment file from `native-project-format-migrate-to-fcpxml`).
///
/// FCPXML natively expresses assets/formats, the clip spine (count / in-out /
/// order / **cuts**), lanes, source-fps frame time, editable `title` subtitles,
/// and markers. It does NOT carry Taption-only editor state, and a DTD-valid
/// FCPXML rejects unknown elements — so everything FCPXML can't hold goes here.
///
/// Deliberately absent: **cut positions**. Confirmed cuts live in the FCPXML
/// spine (adjacent clip / clip-gap boundaries); provisional/detector cuts are
/// re-derived on open. Never persist cut positions in this file.
///
/// Every field except the schema version is optional so a project that arrives
/// from Final Cut / LumaFusion (no environment file) or an older/partial file
/// still opens: decode yields nils and the app falls back to defaults, marking
/// edit status as reset. On-disk keys are explicit snake_case (see `CodingKeys`)
/// rather than a key strategy, so acronym fields (NLE / SRT / STT) round-trip
/// losslessly.
nonisolated struct TaptionEditEnvironment: Codable, Equatable, Sendable {
    static let currentSchemaVersion = "TaptionEditEnvironment.v1"

    var schemaVersion: String
    var editor: EditorState?
    var media: MediaIdentity?
    /// STT / external subtitle track provenance (`sttExternalTracks`). Optional so
    /// a missing key decodes to nil, not a failure.
    var sttTracks: [STTTrack]?
    var vad: VADSettings?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case editor
        case media
        case sttTracks = "stt_tracks"
        case vad
    }

    /// Editor UI state: last playhead, selected NLE clip, subtitle storage,
    /// canvas display. All optional for graceful/partial open.
    nonisolated struct EditorState: Codable, Equatable, Sendable {
        var lastPlayheadFrame: Int?
        var selectedNLEClipID: String?
        /// Subtitle storage mode (mirrors `AISSProjectEditorState.subtitleStorage`,
        /// e.g. "external_srt").
        var subtitleStorage: String?
        var subtitleSRTPath: String?
        var subtitleSegmentCount: Int?
        var canvasDisplay: CanvasDisplay?
        var workspace: WorkspaceState? = nil

        enum CodingKeys: String, CodingKey {
            case lastPlayheadFrame = "last_playhead_frame"
            case selectedNLEClipID = "selected_nle_clip_id"
            case subtitleStorage = "subtitle_storage"
            case subtitleSRTPath = "subtitle_srt_path"
            case subtitleSegmentCount = "subtitle_segment_count"
            case canvasDisplay = "canvas_display"
            case workspace
        }
    }

    /// Restorable editor workspace. Raw viewport offset is intentionally
    /// paired with zoom so reopening on the same layout returns to the exact
    /// working surface; render-time clamping keeps other layouts safe.
    nonisolated struct WorkspaceState: Codable, Equatable, Sendable {
        var selectedSubtitleID: String?
        var selectedSubtitleAnchorFrame: Int?
        var subtitleListAnchorID: String?
        var subtitleListAnchorFrame: Int?
        var timelineZoomScale: Double?
        var timelineViewportContentOffsetX: Double?
        var lastEditingTarget: String?

        enum CodingKeys: String, CodingKey {
            case selectedSubtitleID = "selected_subtitle_id"
            case selectedSubtitleAnchorFrame = "selected_subtitle_anchor_frame"
            case subtitleListAnchorID = "subtitle_list_anchor_id"
            case subtitleListAnchorFrame = "subtitle_list_anchor_frame"
            case timelineZoomScale = "timeline_zoom_scale"
            case timelineViewportContentOffsetX = "timeline_viewport_content_offset_x"
            case lastEditingTarget = "last_editing_target"
        }
    }

    /// Flattened mirror of `VideoCanvasDisplaySettings` (presets stored as their
    /// raw string values so this DTO stays independent of the live enums).
    nonisolated struct CanvasDisplay: Codable, Equatable, Sendable {
        var resolutionPreset: String?
        var aspectRatioPreset: String?
        var fitMethod: String?
        var customWidth: Int?
        var customHeight: Int?
        var customAspectWidth: Int?
        var customAspectHeight: Int?

        enum CodingKeys: String, CodingKey {
            case resolutionPreset = "resolution_preset"
            case aspectRatioPreset = "aspect_ratio_preset"
            case fitMethod = "fit_method"
            case customWidth = "custom_width"
            case customHeight = "custom_height"
            case customAspectWidth = "custom_aspect_width"
            case customAspectHeight = "custom_aspect_height"
        }
    }

    /// Photo-library identity so Taption's own reopen restores the exact source.
    /// FCPXML `asset src` only carries a best-effort file URL for third-party
    /// apps; real projects load via `photos_direct` with a `ph://` identifier, so
    /// a file-URL-only reference would fail our own restore.
    nonisolated struct MediaIdentity: Codable, Equatable, Sendable {
        var mediaSource: String?
        var photoLibraryIdentifier: String?
        var securityScopedBookmarkBase64: String?

        enum CodingKeys: String, CodingKey {
            case mediaSource = "media_source"
            case photoLibraryIdentifier = "photo_library_identifier"
            case securityScopedBookmarkBase64 = "security_scoped_bookmark_base64"
        }
    }

    nonisolated struct STTTrack: Codable, Equatable, Sendable {
        var id: String
        var provider: String?
        var signature: String?
    }

    nonisolated struct VADSettings: Codable, Equatable, Sendable {
        var enabled: Bool?
        var threshold: Double?
        var minSilenceSeconds: Double?
        var waveformDownsample: Int?

        enum CodingKeys: String, CodingKey {
            case enabled
            case threshold
            case minSilenceSeconds = "min_silence_seconds"
            case waveformDownsample = "waveform_downsample"
        }
    }

    nonisolated init(
        schemaVersion: String = TaptionEditEnvironment.currentSchemaVersion,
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

    /// A fresh environment (used when no file is present — a project imported
    /// from another NLE opens with reset edit status).
    nonisolated static let empty = TaptionEditEnvironment()

    /// STT tracks with the optional collapsed to an empty array.
    nonisolated var resolvedSTTTracks: [STTTrack] { sttTracks ?? [] }

    // MARK: - Serialization (explicit snake_case keys)

    nonisolated static func decode(from data: Data) throws -> TaptionEditEnvironment {
        try JSONDecoder().decode(TaptionEditEnvironment.self, from: data)
    }

    nonisolated func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}
