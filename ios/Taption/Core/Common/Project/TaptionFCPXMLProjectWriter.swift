import CryptoKit
import Foundation
import TaptionSubtitlePolicy

nonisolated struct TaptionFCPXMLProjectSaveResult: Equatable, Sendable {
    /// `<name>.fcpxml` — the project spine (clips/cuts/titles).
    let projectURL: URL
    /// `<name>.taption.json` — app-only edit-status sidecar.
    let sidecarURL: URL
    /// `<name>.srt` — plain subtitle sidecar referenced by the fcpxml comment.
    let srtSidecarURL: URL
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

    nonisolated static func manifestURL(for fcpxmlURL: URL) -> URL {
        assetsDirectoryURL(for: fcpxmlURL).appendingPathComponent("manifest.json")
    }

    nonisolated func write(
        to fcpxmlURL: URL,
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        clips: [FinalCutProjectExportClip],
        environment: TaptionEditEnvironment,
        styleSettings: SubtitleStyleSettings,
        markers: [AISSProjectMarker] = [],
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty,
        speechRanges: [WaveformSpeechRange] = [],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        waveformVADSettings: WaveformVADSensitivitySettings = .default,
        waveformVADEnabled: Bool = false,
        waveformVADNoiseSuppressionEnabled: Bool = false,
        referenceTracks: [TaptionFCPXMLProjectAssetState.ReferenceTrackState] = [],
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        now: Date = Date()
    ) throws -> TaptionFCPXMLProjectSaveResult {
        let directoryURL = fcpxmlURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let assetsDirectoryURL = Self.assetsDirectoryURL(for: fcpxmlURL)
        try fileManager.createDirectory(at: assetsDirectoryURL, withIntermediateDirectories: true)
        let srtURL = Self.srtSidecarURL(for: fcpxmlURL)
        let sidecar = Self.sidecarURL(for: fcpxmlURL)
        let manifestURL = Self.manifestURL(for: fcpxmlURL)

        // Back up the previous subtitle file (one timestamped `<name>_<time>.srt`,
        // replaced each save) before it is overwritten. Best-effort so a backup
        // failure never blocks the save itself.
        backupPreviousSRTIfPresent(srtURL: srtURL, now: now)

        // SRT uses the normalized style (matches the .aissproj / FCPXML export
        // paths); the fcpxml references this sidecar by name.
        let srtContents = SRTExport.contents(
            for: subtitles,
            speakerColorMode: .plain,
            styleSettings: styleSettings.normalized
        )
        try srtContents.write(to: srtURL, atomically: true, encoding: .utf8)

        // A freshly imported, unedited video has one full-length NLE clip. The
        // multiclip exporter splits a connected title at every clip boundary;
        // using the equivalent single-asset spine here preserves the owner's
        // required one full-duration blank subtitle as exactly one row when the
        // project is reopened. Trimmed or genuinely multiclip projects retain
        // their explicit clip spine.
        let fcpxmlClips: [FinalCutProjectExportClip]
        if subtitles.count == 1,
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
            allowsEmptySubtitles: true
        )
        try xml.write(to: fcpxmlURL, atomically: true, encoding: .utf8)

        let projectState = TaptionFCPXMLProjectAssetState(
            editEnvironment: environment,
            subtitleStyle: styleSettings.normalized,
            cutEvidence: cutCandidates.candidates.map {
                TaptionFCPXMLProjectAssetState.CutEvidence(frame: $0.frame, kind: $0.kind.rawValue)
            },
            cutEvidenceTotalFrames: cutCandidates.totalFrames,
            speechRanges: speechRanges,
            videoCanvasDisplaySettings: videoCanvasDisplaySettings,
            waveformVADSettings: waveformVADSettings,
            waveformVADEnabled: waveformVADEnabled,
            waveformVADNoiseSuppressionEnabled: waveformVADNoiseSuppressionEnabled,
            markers: markers,
            referenceTracks: referenceTracks,
            clips: clips.map {
                TaptionFCPXMLProjectAssetState.ClipState(
                    displayName: $0.displayName,
                    timelineStart: $0.timelineStart,
                    sourceStart: $0.sourceStart,
                    duration: $0.duration,
                    sourceURL: $0.fileURL?.absoluteString
                )
            }
        )
        let projectStateData = try Self.sortedJSONEncoder.encode(projectState)
        try projectStateData.write(to: sidecar, options: .atomic)

        let manifest = TaptionFCPXMLProjectManifest(
            projectFilename: fcpxmlURL.lastPathComponent,
            policyVersion: SubtitleLearningPolicyLibrary.libraryVersion,
            policySHA256: SubtitleLearningPolicyLibrary.sourceSHA256,
            entries: [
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
                )
            ]
        )
        try Self.sortedJSONEncoder.encode(manifest).write(to: manifestURL, options: .atomic)

        return TaptionFCPXMLProjectSaveResult(
            projectURL: fcpxmlURL,
            sidecarURL: sidecar,
            srtSidecarURL: srtURL,
            assetsDirectoryURL: assetsDirectoryURL,
            manifestURL: manifestURL,
            subtitleCount: subtitles.count,
            clipCount: clips.count
        )
    }

    /// Copies the existing `<name>.srt` to a single timestamped backup
    /// `<name>_<yyyy-MM-dd-HHmm>.srt` (local time, to the minute), removing any
    /// earlier backup first so exactly one is kept. No-op on the first save (no
    /// previous file). Backs up the subtitle file only, not the `.fcpxml`.
    private nonisolated func backupPreviousSRTIfPresent(srtURL: URL, now: Date) {
        guard fileManager.fileExists(atPath: srtURL.path) else { return }
        let directory = srtURL.deletingLastPathComponent()
        let stem = srtURL.deletingPathExtension().lastPathComponent
        let backupPrefix = "\(stem)_"

        // Keep only one backup: drop any earlier `<name>_*.srt`.
        if let entries = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for entry in entries
            where entry.pathExtension.lowercased() == "srt"
                && entry.deletingPathExtension().lastPathComponent.hasPrefix(backupPrefix) {
                try? fileManager.removeItem(at: entry)
            }
        }

        let backupURL = directory.appendingPathComponent("\(stem)_\(Self.backupTimestamp(now)).srt")
        try? fileManager.copyItem(at: srtURL, to: backupURL)
    }

    /// `yyyy-MM-dd-HHmm` in the device's local time (minute precision).
    nonisolated static func backupTimestamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%04d-%02d-%02d-%02d%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0
        )
    }

    private nonisolated static var sortedJSONEncoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    private nonisolated static func manifestEntry(
        url: URL,
        relativePath: String,
        role: String
    ) throws -> TaptionFCPXMLProjectManifest.Entry {
        let data = try Data(contentsOf: url)
        return TaptionFCPXMLProjectManifest.Entry(
            relativePath: relativePath,
            role: role,
            sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
            byteSize: data.count
        )
    }
}

nonisolated struct TaptionFCPXMLProjectAssetState: Codable, Equatable, Sendable {
    static let schema = "taption.fcpxml_project_state.v1"

    struct CutEvidence: Codable, Equatable, Sendable {
        let frame: Int
        let kind: String
    }

    struct ClipState: Codable, Equatable, Sendable {
        let displayName: String
        let timelineStart: TimeInterval
        let sourceStart: TimeInterval
        let duration: TimeInterval
        let sourceURL: String?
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
    /// User-created timeline markers, including their memo text. Optional on
    /// decode so projects written before marker persistence remain valid.
    let markers: [AISSProjectMarker]?
    let referenceTracks: [ReferenceTrackState]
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
        markers: [AISSProjectMarker],
        referenceTracks: [ReferenceTrackState],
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
        self.markers = markers
        self.referenceTracks = referenceTracks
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
        case markers = "timeline_markers"
        case referenceTracks = "reference_subtitle_tracks"
        case clips = "project_graph_clips"
    }
}

nonisolated struct TaptionFCPXMLProjectManifest: Codable, Equatable, Sendable {
    static let schema = "taption.fcpxml_project_assets.v1"

    struct Entry: Codable, Equatable, Sendable {
        let relativePath: String
        let role: String
        let sha256: String
        let byteSize: Int

        enum CodingKeys: String, CodingKey {
            case relativePath = "relative_path"
            case role
            case sha256
            case byteSize = "byte_size"
        }
    }

    let schemaVersion: String
    let projectFilename: String
    let canonicalAuthority: String
    let policyVersion: String
    let policySHA256: String
    let entries: [Entry]

    init(
        projectFilename: String,
        policyVersion: String,
        policySHA256: String,
        entries: [Entry]
    ) {
        self.schemaVersion = Self.schema
        self.projectFilename = projectFilename
        self.canonicalAuthority = "fcpxml"
        self.policyVersion = policyVersion
        self.policySHA256 = policySHA256
        self.entries = entries
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case projectFilename = "project_filename"
        case canonicalAuthority = "canonical_authority"
        case policyVersion = "lora_policy_version"
        case policySHA256 = "lora_policy_sha256"
        case entries
    }
}

enum TaptionFCPXMLProjectAssetsError: LocalizedError {
    case invalidManifest
    case invalidAssetPath(String)
    case assetHashMismatch(String)
    case invalidProjectState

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
            TaptionFCPXMLProjectManifest.self,
            from: Data(contentsOf: manifestURL)
        )
        guard manifest.schemaVersion == TaptionFCPXMLProjectManifest.schema,
              manifest.canonicalAuthority == "fcpxml",
              manifest.projectFilename == fcpxmlURL.lastPathComponent else {
            throw TaptionFCPXMLProjectAssetsError.invalidManifest
        }

        let assetsDirectory = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
            .standardizedFileURL
        for entry in manifest.entries {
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
            let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard data.count == entry.byteSize, hash == entry.sha256 else {
                throw TaptionFCPXMLProjectAssetsError.assetHashMismatch(entry.relativePath)
            }
        }

        let stateURL = TaptionFCPXMLProjectWriter.sidecarURL(for: fcpxmlURL)
        let state = try JSONDecoder().decode(
            TaptionFCPXMLProjectAssetState.self,
            from: Data(contentsOf: stateURL)
        )
        guard state.schemaVersion == TaptionFCPXMLProjectAssetState.schema,
              state.canonicalAuthority == "fcpxml_clip_spine_and_titles" else {
            throw TaptionFCPXMLProjectAssetsError.invalidProjectState
        }
        return state
    }
}
