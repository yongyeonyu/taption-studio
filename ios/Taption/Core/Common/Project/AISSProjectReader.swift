import Foundation

nonisolated enum AISSProjectReaderError: Error, Equatable {
    case invalidJSON
    case rootIsNotObject
}

nonisolated struct AISSProjectDocument: Equatable, Sendable {
    let sourceURL: URL?
    let app: String
    let version: String
    let phase: String
    let projectName: String
    let storageSchema: String
    let mode: String
    let video: AISSProjectVideoHeader
    let timeline: AISSProjectTimeline
    let subtitles: AISSProjectSubtitles
    let assetStorage: AISSProjectAssetStorage?
    let editorState: AISSProjectEditorState

    nonisolated var usesExternalSubtitleStorage: Bool {
        subtitles.storage == "external_srt" || assetStorage?.mode == "external_srt"
    }

    nonisolated var editableFinalTrack: AISSProjectTextTrack? {
        if let final = subtitles.externalTracks["final"] {
            return final
        }
        if let final = assetStorage?.tracks["final"] {
            return final
        }
        let path = subtitles.srtPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { return nil }
        return AISSProjectTextTrack(
            key: "final",
            path: path,
            format: "srt",
            source: "FINAL",
            segmentCount: subtitles.segmentCount,
            signature: subtitles.segmentSignature
        )
    }

    nonisolated func resolvedURL(for projectRelativePath: String) -> URL? {
        let trimmed = projectRelativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.lowercased().hasPrefix("ph://") {
            return URL(string: trimmed)
        }
        if trimmed.hasPrefix("/") {
            return URL(fileURLWithPath: trimmed)
        }
        guard let sourceURL else { return nil }
        return sourceURL.deletingLastPathComponent().appendingPathComponent(trimmed)
    }
}

nonisolated struct AISSProjectVideoHeader: Equatable, Sendable {
    let primaryPath: String
    let mediaSource: String
    let photoLibraryIdentifier: String
    let displayName: String
    let mediaKind: String
    let duration: TimeInterval
    let primaryFPS: Double
    let frameDuration: TimeInterval
    let totalFrames: Int
    let width: Int
    let height: Int
    let resolution: String
    let clipCount: Int
}

nonisolated struct AISSProjectTimeline: Equatable, Sendable {
    let totalDuration: TimeInterval
    let primaryFPS: Double
    let totalFrames: Int
    let clips: [AISSProjectClip]
}

nonisolated struct AISSProjectClip: Equatable, Sendable {
    let id: String
    let order: Int
    let type: String
    let sourcePath: String
    let timelineStart: TimeInterval
    let timelineEnd: TimeInterval
    let timelineStartFrame: Int
    let timelineEndFrame: Int
    let sourceDuration: TimeInterval
    let fps: Double
    let width: Int
    let height: Int
    let sourceFrameCount: Int
}

nonisolated struct AISSProjectSubtitles: Equatable, Sendable {
    let srtPath: String
    let storage: String
    let segmentCount: Int
    let segmentSignature: String
    let externalTracks: [String: AISSProjectTextTrack]
}

nonisolated struct AISSProjectAssetStorage: Equatable, Sendable {
    let mode: String
    let baseDir: String
    let primaryFPS: Double
    let tracks: [String: AISSProjectTextTrack]
}

nonisolated struct AISSProjectTextTrack: Equatable, Sendable {
    let key: String
    let path: String
    let format: String
    let source: String
    let segmentCount: Int
    let signature: String
}

nonisolated struct AISSProjectEditorState: Equatable, Sendable {
    let schema: String
    let mode: String
    let mediaFiles: [String]
    let subtitleStorage: String
    let subtitleSRTPath: String
    let subtitleSegmentCount: Int
    let sttExternalTracks: [String: AISSProjectTextTrack]
    let lastPlayhead: TimeInterval?
    let lastEditedSegment: AISSProjectLastEditedSegment?
    let waveformSpeechRegions: AISSProjectWaveformSpeechRegionCache?
}

nonisolated struct AISSProjectLastEditedSegment: Equatable, Sendable {
    let segmentID: String
    let cueIndex: Int?
    let startFrame: Int?
    let endFrame: Int?
    let startTime: TimeInterval?
    let endTime: TimeInterval?
    let playheadFrame: Int?
    let textHash: String
}

nonisolated struct AISSProjectWaveformSpeechRegionCache: Equatable, Sendable {
    static let schema = "taption.waveform.speech_regions.v1"

    let schema: String
    let ranges: [WaveformSpeechRange]
    let duration: TimeInterval
    let fps: Double
    let detectorLabel: String
    let detectorSource: String
}

nonisolated enum AISSProjectReader {
    static func load(from url: URL) throws -> AISSProjectDocument {
        let data = try Data(contentsOf: url)
        return try read(data: data, sourceURL: url)
    }

    static func read(data: Data, sourceURL: URL? = nil) throws -> AISSProjectDocument {
        let raw: Any
        do {
            raw = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw AISSProjectReaderError.invalidJSON
        }
        guard let root = raw as? [String: Any] else {
            throw AISSProjectReaderError.rootIsNotObject
        }
        return read(root: root, sourceURL: sourceURL)
    }

    private static func read(root: [String: Any], sourceURL: URL?) -> AISSProjectDocument {
        let video = videoHeader(from: dictionary(root["video"]))
        let timeline = timeline(from: dictionary(root["timeline"]), fallbackVideo: video)
        let assetStorage = assetStorage(from: dictionary(root["asset_storage"]))
        let subtitles = subtitles(
            from: dictionary(root["subtitles"]),
            assetStorage: assetStorage
        )
        let editorState = editorState(from: dictionary(root["editor_state"]))

        return AISSProjectDocument(
            sourceURL: sourceURL,
            app: string(root["app"]),
            version: string(root["version"]),
            phase: string(root["phase"]),
            projectName: string(root["project_name"]),
            storageSchema: string(root["storage_schema"]),
            mode: string(root["mode"]),
            video: video,
            timeline: timeline,
            subtitles: subtitles,
            assetStorage: assetStorage,
            editorState: editorState
        )
    }

    private static func videoHeader(from video: [String: Any]) -> AISSProjectVideoHeader {
        let primaryFPS = normalizedFPS(double(video["primary_fps"], default: 30))
        return AISSProjectVideoHeader(
            primaryPath: string(video["primary_path"]),
            mediaSource: string(video["media_source"]),
            photoLibraryIdentifier: firstNonEmptyString(
                video["photo_library_identifier"],
                video["local_identifier"],
                dictionary(video["photo_library"])["local_identifier"],
                dictionary(video["photo_library"])["identifier"]
            ),
            displayName: firstNonEmptyString(
                video["display_name"],
                dictionary(video["photo_library"])["display_name"],
                dictionary(video["photo_library"])["filename"]
            ),
            mediaKind: string(video["media_kind"], default: "video"),
            duration: double(video["duration_sec"]),
            primaryFPS: primaryFPS,
            frameDuration: double(video["frame_duration"], default: 1 / primaryFPS),
            totalFrames: int(video["total_frames"]),
            width: int(video["width"]),
            height: int(video["height"]),
            resolution: string(video["resolution"]),
            clipCount: int(video["clip_count"])
        )
    }

    private static func timeline(
        from timeline: [String: Any],
        fallbackVideo: AISSProjectVideoHeader
    ) -> AISSProjectTimeline {
        let timebase = dictionary(timeline["timebase"])
        let primaryFPS = normalizedFPS(double(timebase["primary_fps"], default: fallbackVideo.primaryFPS))
        let tracks = array(timeline["tracks"])
        let firstTrack = dictionary(tracks.first)
        let clips = array(firstTrack["clips"]).map { clip(from: dictionary($0), fallbackFPS: primaryFPS) }
        let totalDuration = double(timeline["total_duration"], default: fallbackVideo.duration)
        let totalFrames = int(timebase["total_frames"], default: fallbackVideo.totalFrames)
        return AISSProjectTimeline(
            totalDuration: totalDuration,
            primaryFPS: primaryFPS,
            totalFrames: totalFrames,
            clips: clips
        )
    }

    private static func clip(from clip: [String: Any], fallbackFPS: Double) -> AISSProjectClip {
        let fps = normalizedFPS(double(clip["fps"], default: double(clip["source_frame_rate"], default: fallbackFPS)))
        return AISSProjectClip(
            id: string(clip["id"]),
            order: int(clip["order"]),
            type: string(clip["type"], default: "video"),
            sourcePath: string(clip["source_path"], default: string(clip["path"])),
            timelineStart: double(clip["timeline_start"]),
            timelineEnd: double(clip["timeline_end"]),
            timelineStartFrame: int(clip["timeline_start_frame"]),
            timelineEndFrame: int(clip["timeline_end_frame"]),
            sourceDuration: double(clip["source_duration"], default: double(clip["duration"])),
            fps: fps,
            width: int(clip["width"]),
            height: int(clip["height"]),
            sourceFrameCount: int(clip["source_frame_count"], default: int(clip["frame_count"]))
        )
    }

    private static func subtitles(
        from subtitles: [String: Any],
        assetStorage: AISSProjectAssetStorage?
    ) -> AISSProjectSubtitles {
        let externalTracks = textTracks(from: dictionary(subtitles["external_tracks"]))
        let mergedTracks = assetStorage.map { $0.tracks.merging(externalTracks) { _, new in new } } ?? externalTracks
        return AISSProjectSubtitles(
            srtPath: string(subtitles["srt_path"]),
            storage: string(subtitles["storage"]),
            segmentCount: int(subtitles["segment_count"]),
            segmentSignature: string(subtitles["segment_signature"]),
            externalTracks: mergedTracks
        )
    }

    private static func assetStorage(from assetStorage: [String: Any]) -> AISSProjectAssetStorage? {
        guard !assetStorage.isEmpty else { return nil }
        let timebase = dictionary(assetStorage["timebase"])
        return AISSProjectAssetStorage(
            mode: string(assetStorage["mode"]),
            baseDir: string(assetStorage["base_dir"]),
            primaryFPS: normalizedFPS(double(timebase["primary_fps"], default: 30)),
            tracks: textTracks(from: dictionary(assetStorage["tracks"]))
        )
    }

    private static func editorState(from editorState: [String: Any]) -> AISSProjectEditorState {
        let subtitles = dictionary(editorState["subtitles"])
        let stt = dictionary(editorState["stt"])
        let workspace = dictionary(editorState["workspace"])
        return AISSProjectEditorState(
            schema: string(editorState["schema"]),
            mode: string(editorState["mode"]),
            mediaFiles: array(editorState["media_files"]).map { string($0) }.filter { !$0.isEmpty },
            subtitleStorage: string(subtitles["storage"]),
            subtitleSRTPath: string(subtitles["srt_path"]),
            subtitleSegmentCount: int(subtitles["segment_count"]),
            sttExternalTracks: textTracks(from: dictionary(stt["external_tracks"])),
            lastPlayhead: optionalDouble(workspace["last_playhead"]),
            lastEditedSegment: lastEditedSegment(from: workspace),
            waveformSpeechRegions: waveformSpeechRegions(from: workspace)
        )
    }

    private static func lastEditedSegment(from workspace: [String: Any]) -> AISSProjectLastEditedSegment? {
        let raw = dictionary(workspace["last_edited_segment"]).isEmpty
            ? dictionary(workspace["last_edited_marker"])
            : dictionary(workspace["last_edited_segment"])
        guard !raw.isEmpty else { return nil }
        return AISSProjectLastEditedSegment(
            segmentID: firstNonEmptyString(raw["segment_id"], raw["id"]),
            cueIndex: optionalInt(raw["cue_index"]),
            startFrame: optionalInt(raw["start_frame"]),
            endFrame: optionalInt(raw["end_frame"]),
            startTime: optionalDouble(raw["start_time"]),
            endTime: optionalDouble(raw["end_time"]),
            playheadFrame: optionalInt(raw["playhead_frame"]),
            textHash: firstNonEmptyString(raw["text_hash"], raw["content_hash"])
        )
    }

    private static func waveformSpeechRegions(from workspace: [String: Any]) -> AISSProjectWaveformSpeechRegionCache? {
        let raw = dictionary(workspace["waveform_speech_regions"]).isEmpty
            ? dictionary(workspace["vad_speech_regions"])
            : dictionary(workspace["waveform_speech_regions"])
        guard !raw.isEmpty else { return nil }
        let ranges = array(raw["ranges"]).compactMap { value -> WaveformSpeechRange? in
            let range = dictionary(value)
            guard let start = optionalDouble(range["start"]),
                  let end = optionalDouble(range["end"]),
                  start.isFinite,
                  end.isFinite else {
                return nil
            }
            return WaveformSpeechRange(start: max(0, start), end: max(0, end))
        }
        return AISSProjectWaveformSpeechRegionCache(
            schema: string(raw["schema"], default: AISSProjectWaveformSpeechRegionCache.schema),
            ranges: ranges,
            duration: max(0, double(raw["duration_sec"], default: double(raw["duration"]))),
            fps: normalizedFPS(double(raw["fps"], default: double(raw["primary_fps"], default: 30))),
            detectorLabel: firstNonEmptyString(raw["detector_label"], raw["detector"]),
            detectorSource: firstNonEmptyString(raw["detector_source"], raw["source"])
        )
    }

    private static func textTracks(from tracks: [String: Any]) -> [String: AISSProjectTextTrack] {
        var result: [String: AISSProjectTextTrack] = [:]
        for (key, value) in tracks {
            let track = dictionary(value)
            result[key] = AISSProjectTextTrack(
                key: string(track["key"], default: key),
                path: string(track["path"]),
                format: string(track["format"], default: "srt"),
                source: string(track["source"]),
                segmentCount: int(track["segment_count"], default: int(track["count"])),
                signature: string(track["signature"], default: string(track["segment_signature"]))
            )
        }
        return result
    }

    private static func dictionary(_ value: Any?) -> [String: Any] {
        value as? [String: Any] ?? [:]
    }

    private static func array(_ value: Any?) -> [Any] {
        value as? [Any] ?? []
    }

    private static func string(_ value: Any?, default defaultValue: String = "") -> String {
        if let value = value as? String {
            return value
        }
        if let value = value as? NSNumber {
            return value.stringValue
        }
        return defaultValue
    }

    private static func firstNonEmptyString(_ values: Any?...) -> String {
        for value in values {
            let candidate = string(value).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                return candidate
            }
        }
        return ""
    }

    private static func double(_ value: Any?, default defaultValue: Double = 0) -> Double {
        if let value = value as? Double {
            return value
        }
        if let value = value as? Int {
            return Double(value)
        }
        if let value = value as? NSNumber {
            return value.doubleValue
        }
        if let value = value as? String, let parsed = Double(value) {
            return parsed
        }
        return defaultValue
    }

    private static func optionalDouble(_ value: Any?) -> Double? {
        if let value = value as? Double {
            return value
        }
        if let value = value as? Int {
            return Double(value)
        }
        if let value = value as? NSNumber {
            return value.doubleValue
        }
        if let value = value as? String {
            return Double(value)
        }
        return nil
    }

    private static func optionalInt(_ value: Any?) -> Int? {
        if let value = value as? Int {
            return value
        }
        if let value = value as? NSNumber {
            return value.intValue
        }
        if let value = value as? String, let parsed = Double(value) {
            return Int(parsed.rounded())
        }
        return nil
    }

    private static func int(_ value: Any?, default defaultValue: Int = 0) -> Int {
        if let value = value as? Int {
            return value
        }
        if let value = value as? NSNumber {
            return value.intValue
        }
        if let value = value as? String, let parsed = Double(value) {
            return Int(parsed.rounded())
        }
        return defaultValue
    }

    private static func normalizedFPS(_ fps: Double) -> Double {
        fps > 0 ? fps : 30
    }
}
