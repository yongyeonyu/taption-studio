// Test-only fixture reader for the legacy desktop `.aissproj` JSON. Production
// FINALiER never opens this format (PKG015F504); the graph-snapshot and field
// mapping suites keep their JSON fixtures by mapping them through this reader
// into `AISSProjectMappedFields`.
import Foundation
import FinalierProjectFormatKit
@testable import Taption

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
    let cutBoundaries: [AISSProjectCutBoundary]
    let provisionalCutBoundaries: [AISSProjectCutBoundary]
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    // Additive, backward-compatible: older readers simply ignore the key.
    let markers: [TaptionProjectMarkerRecord]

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
    let tracks: [AISSProjectTimelineTrack]
    let clips: [AISSProjectClip]
}

nonisolated struct AISSProjectTimelineTrack: Equatable, Sendable {
    let id: String
    let type: String
    let order: Int
    let clips: [AISSProjectClip]
}

nonisolated struct AISSProjectClip: Equatable, Sendable {
    let id: String
    let timelineTrackID: String
    let timelineTrackType: String
    let timelineTrackOrder: Int
    let order: Int
    let type: String
    let sourcePath: String
    let timelineStart: TimeInterval
    let timelineEnd: TimeInterval
    let timelineStartFrame: Int
    let timelineEndFrame: Int
    let sourceDuration: TimeInterval
    let sourceStart: TimeInterval
    let sourceEnd: TimeInterval
    let fps: Double
    let width: Int
    let height: Int
    let sourceFrameCount: Int
    let sourceStartFrame: Int
    let sourceEndFrame: Int
    let sourceMediaFrameCount: Int
    let sourceMediaDuration: TimeInterval
    /// Per-instance lineage token (KPD-154 #5). Optional so a legacy `.aiss`
    /// doc with no `source_instance_id` key decodes to `nil`, letting the field
    /// mapper apply the deterministic same-file-collapse fallback.
    let sourceInstanceID: String?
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
    let selectedNLEClipID: String?
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let subtitleStorage: String
    let subtitleSRTPath: String
    let subtitleSegmentCount: Int
    let sttExternalTracks: [String: AISSProjectTextTrack]
    let lastPlayhead: TimeInterval?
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
        let editorStateDictionary = dictionary(root["editor_state"])
        let subtitles = subtitles(
            from: dictionary(root["subtitles"]),
            assetStorage: assetStorage
        )
        let editorState = editorState(from: editorStateDictionary)
        let cutBoundaryPayload = cutBoundaryPayload(
            from: root,
            editorState: editorStateDictionary,
            primaryFPS: timeline.primaryFPS
        )
        let markers = markers(
            from: root,
            editorState: editorStateDictionary,
            primaryFPS: timeline.primaryFPS
        )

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
            editorState: editorState,
            cutBoundaries: cutBoundaryPayload.confirmed,
            provisionalCutBoundaries: cutBoundaryPayload.provisional,
            markers: markers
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
            frameDuration: double(
                video["frame_duration"],
                default: FrameTimeQuantizer.frameDurationSeconds(fps: primaryFPS)
            ),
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
        let tracks = array(timeline["tracks"]).enumerated().map { offset, track in
            timelineTrack(from: dictionary(track), orderFallback: offset, fallbackFPS: primaryFPS)
        }
        let clips = tracks.flatMap(\.clips)
        let totalDuration = double(timeline["total_duration"], default: fallbackVideo.duration)
        let totalFrames = int(timebase["total_frames"], default: fallbackVideo.totalFrames)
        return AISSProjectTimeline(
            totalDuration: totalDuration,
            primaryFPS: primaryFPS,
            totalFrames: totalFrames,
            tracks: tracks,
            clips: clips
        )
    }

    private static func timelineTrack(
        from track: [String: Any],
        orderFallback: Int,
        fallbackFPS: Double
    ) -> AISSProjectTimelineTrack {
        let id = string(track["id"], default: "video_track_\(orderFallback)")
        let type = string(track["type"], default: "video")
        let order = int(track["order"], default: orderFallback)
        let clips = array(track["clips"]).map {
            clip(
                from: dictionary($0),
                fallbackFPS: fallbackFPS,
                trackID: id,
                trackType: type,
                trackOrder: order
            )
        }
        return AISSProjectTimelineTrack(
            id: id,
            type: type,
            order: order,
            clips: clips
        )
    }

    private static func clip(
        from clip: [String: Any],
        fallbackFPS: Double,
        trackID: String,
        trackType: String,
        trackOrder: Int
    ) -> AISSProjectClip {
        let fps = normalizedFPS(double(clip["fps"], default: double(clip["source_frame_rate"], default: fallbackFPS)))
        return AISSProjectClip(
            id: string(clip["id"]),
            timelineTrackID: trackID,
            timelineTrackType: trackType,
            timelineTrackOrder: trackOrder,
            order: int(clip["order"]),
            type: string(clip["type"], default: "video"),
            sourcePath: string(clip["source_path"], default: string(clip["path"])),
            timelineStart: double(clip["timeline_start"]),
            timelineEnd: double(clip["timeline_end"]),
            timelineStartFrame: int(clip["timeline_start_frame"], default: -1),
            timelineEndFrame: int(clip["timeline_end_frame"], default: -1),
            sourceDuration: double(clip["source_duration"], default: double(clip["duration"])),
            sourceStart: double(clip["source_start"], default: double(clip["sourceStart"])),
            sourceEnd: double(clip["source_end"], default: double(clip["sourceEnd"])),
            fps: fps,
            width: int(clip["width"]),
            height: int(clip["height"]),
            sourceFrameCount: int(clip["source_frame_count"], default: int(clip["frame_count"])),
            sourceStartFrame: int(clip["source_start_frame"], default: int(clip["sourceStartFrame"], default: -1)),
            sourceEndFrame: int(clip["source_end_frame"], default: int(clip["sourceEndFrame"], default: -1)),
            sourceMediaFrameCount: int(
                clip["source_media_frame_count"],
                default: int(clip["source_total_frame_count"], default: int(clip["media_frame_count"]))
            ),
            sourceMediaDuration: double(
                clip["source_media_duration"],
                default: double(clip["source_total_duration"], default: double(clip["media_duration"]))
            ),
            sourceInstanceID: string(clip["source_instance_id"]).nilIfEmptyInstanceID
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
        let multiclip = dictionary(editorState["multiclip"])
        let videoCanvas = dictionary(editorState["video_canvas"])
        return AISSProjectEditorState(
            schema: string(editorState["schema"]),
            mode: string(editorState["mode"]),
            mediaFiles: array(editorState["media_files"]).map { string($0) }.filter { !$0.isEmpty },
            selectedNLEClipID: optionalString(multiclip["selected_clip_id"]),
            videoCanvasDisplaySettings: videoCanvas.isEmpty
                ? .default
                : VideoCanvasDisplaySettings(projectManifestDictionary: videoCanvas),
            subtitleStorage: string(subtitles["storage"]),
            subtitleSRTPath: string(subtitles["srt_path"]),
            subtitleSegmentCount: int(subtitles["segment_count"]),
            sttExternalTracks: textTracks(from: dictionary(stt["external_tracks"])),
            lastPlayhead: optionalDouble(workspace["last_playhead"])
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

    private static func cutBoundaryPayload(
        from root: [String: Any],
        editorState: [String: Any],
        primaryFPS: Double
    ) -> (confirmed: [AISSProjectCutBoundary], provisional: [AISSProjectCutBoundary]) {
        let rootAnalysis = dictionary(root["analysis"])
        let editorAnalysis = dictionary(editorState["analysis"])
        let editorMulticlip = dictionary(editorState["multiclip"])
        let confirmedRows = firstArray(
            rootAnalysis["cut_boundaries"],
            editorAnalysis["cut_boundaries"],
            editorMulticlip["cut_boundaries"]
        )
        let provisionalRows = firstArray(
            rootAnalysis["cut_boundary_provisional_boundaries"],
            editorAnalysis["cut_boundary_provisional_boundaries"],
            editorMulticlip["cut_boundary_provisional_boundaries"]
        )
        return (
            confirmed: cutBoundaries(from: confirmedRows, kind: .exact, primaryFPS: primaryFPS),
            provisional: cutBoundaries(from: provisionalRows, kind: .detected, primaryFPS: primaryFPS)
        )
    }

    private static func cutBoundaries(
        from rows: [Any],
        kind: AISSProjectCutBoundaryKind,
        primaryFPS: Double
    ) -> [AISSProjectCutBoundary] {
        var result: [AISSProjectCutBoundary] = []
        var seenFrames: Set<Int> = []
        for rowValue in rows {
            let row = dictionary(rowValue)
            guard !row.isEmpty else { continue }
            let fps = normalizedFPS(
                firstPositiveDouble(
                    double(row["timeline_frame_rate"]),
                    double(row["frame_rate"]),
                    double(row["fps"]),
                    primaryFPS
                )
            )
            let frame = firstPositiveInt(
                int(row["timeline_frame"]),
                int(row["frame"]),
                int(row["start_frame"]),
                int(row["timeline_start_frame"]),
                frame(
                    for: firstPositiveDouble(
                        double(row["timeline_sec"]),
                        double(row["time"]),
                        double(row["start"]),
                        double(row["timeline_start"])
                    ),
                    fps: fps
                )
            )
            guard frame > 0, !seenFrames.contains(frame) else { continue }
            seenFrames.insert(frame)
            let time = firstPositiveDouble(
                double(row["timeline_sec"]),
                double(row["time"]),
                double(row["start"]),
                double(row["timeline_start"]),
                FrameTimeQuantizer.time(for: frame, fps: fps)
            )
            result.append(
                AISSProjectCutBoundary(
                    frame: frame,
                    time: time,
                    fps: fps,
                    kind: kind,
                    source: string(row["source"], default: "visual"),
                    detector: string(row["detector"], default: "opencv-gray-pyramid60"),
                    status: string(row["status"], default: kind == .exact ? "confirmed" : "provisional")
                )
            )
        }
        return result.sorted { lhs, rhs in
            if lhs.frame == rhs.frame {
                return lhs.kind.rawValue < rhs.kind.rawValue
            }
            return lhs.frame < rhs.frame
        }
    }

    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    // Parses `analysis.markers` (falling back to editor_state) the same way
    // cut boundaries are read; missing key yields an empty list.
    private static func markers(
        from root: [String: Any],
        editorState: [String: Any],
        primaryFPS: Double
    ) -> [TaptionProjectMarkerRecord] {
        let rootAnalysis = dictionary(root["analysis"])
        let editorAnalysis = dictionary(editorState["analysis"])
        let rows = firstArray(
            rootAnalysis["markers"],
            editorAnalysis["markers"]
        )
        var result: [TaptionProjectMarkerRecord] = []
        var seenFrames: Set<Int> = []
        for rowValue in rows {
            let row = dictionary(rowValue)
            guard !row.isEmpty else { continue }
            let fps = normalizedFPS(
                firstPositiveDouble(
                    double(row["frame_rate"]),
                    double(row["fps"]),
                    primaryFPS
                )
            )
            let frame = firstPositiveInt(
                int(row["frame"]),
                int(row["timeline_frame"]),
                frame(
                    for: firstPositiveDouble(
                        double(row["time"]),
                        double(row["timeline_sec"])
                    ),
                    fps: fps
                )
            )
            guard frame >= 0, !seenFrames.contains(frame) else { continue }
            seenFrames.insert(frame)
            let time = firstPositiveDouble(
                double(row["time"]),
                double(row["timeline_sec"]),
                FrameTimeQuantizer.time(for: frame, fps: fps)
            )
            let rawID = firstNonEmptyString(row["id"])
            result.append(
                TaptionProjectMarkerRecord(
                    id: rawID.isEmpty ? "marker-\(frame)" : rawID,
                    frame: frame,
                    time: time,
                    fps: fps,
                    label: string(row["label"]),
                    color: string(row["color"], default: TaptionProjectMarkerRecord.defaultColor),
                    kind: string(row["kind"], default: TaptionProjectMarkerRecord.defaultKind),
                    chapterTitle: string(row["chapter_title"])
                )
            )
        }
        return result.sorted { $0.frame < $1.frame }
    }

    private static func dictionary(_ value: Any?) -> [String: Any] {
        value as? [String: Any] ?? [:]
    }

    private static func array(_ value: Any?) -> [Any] {
        value as? [Any] ?? []
    }

    private static func firstArray(_ values: Any?...) -> [Any] {
        for value in values {
            if let array = value as? [Any] {
                return array
            }
        }
        return []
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

    private static func optionalString(_ value: Any?) -> String? {
        let candidate = string(value).trimmingCharacters(in: .whitespacesAndNewlines)
        return candidate.isEmpty ? nil : candidate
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

    private static func firstPositiveDouble(_ values: Double...) -> Double {
        values.first(where: { $0 > 0 }) ?? 0
    }

    private static func firstPositiveInt(_ values: Int...) -> Int {
        values.first(where: { $0 > 0 }) ?? 0
    }

    private static func frame(for time: TimeInterval, fps: Double) -> Int {
        guard time > 0 else { return 0 }
        return FrameTimeQuantizer.frame(for: time, fps: fps, mode: .nearest)
    }

    private static func normalizedFPS(_ fps: Double) -> Double {
        FrameTimeQuantizer.normalizeFPS(fps)
    }
}

private extension String {
    /// A blank `source_instance_id` (missing key → `string(...)` returns "")
    /// reads as "no stored lineage", so the field mapper applies the legacy
    /// deterministic fallback rather than treating "" as a real token.
    nonisolated var nilIfEmptyInstanceID: String? {
        isEmpty ? nil : self
    }
}

// MARK: - Field mapper (fixture -> AISSProjectMappedFields)

extension AISSProjectDocument {
    nonisolated func mappedFields() -> AISSProjectMappedFields {
        AISSProjectFieldMapper.map(self)
    }
}

private nonisolated enum AISSProjectFieldMapper {
    static func map(_ document: AISSProjectDocument) -> AISSProjectMappedFields {
        let fps = primaryFPS(in: document)
        let rawDuration = firstPositive(
            document.timeline.totalDuration,
            document.timeline.clips.map(\.timelineEnd).max() ?? 0,
            document.video.duration
        )
        let totalFrames = firstPositiveInt(
            document.timeline.totalFrames,
            document.video.totalFrames,
            document.timeline.clips.map(\.timelineEndFrame).max() ?? 0,
            frame(for: rawDuration, fps: fps)
        )
        let totalDuration = rawDuration > 0 ? rawDuration : time(for: totalFrames, fps: fps)
        let mappedClips = document.timeline.clips.enumerated().map { offset, clip in
            mappedClip(clip, orderFallback: offset, document: document, projectFPS: fps)
        }
        let photoLibraryVideoIdentifier = photoLibraryIdentifier(for: document)
        let primaryMediaURL = resolvedPrimaryMediaURL(
            for: document,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier
        )
        let mediaAsset = mediaAsset(for: document, primaryMediaURL: primaryMediaURL)
        let playheadFrame = clamped(
            frame(for: document.editorState.lastPlayhead ?? 0, fps: fps),
            lower: 0,
            upper: max(0, totalFrames)
        )

        return AISSProjectMappedFields(
            sourceURL: document.sourceURL,
            title: title(for: document),
            storageSchema: document.storageSchema,
            mode: document.mode,
            primaryFPS: fps,
            frameDuration: FrameTimeQuantizer.frameDurationSeconds(fps: fps),
            totalFrames: totalFrames,
            totalDuration: totalDuration,
            mediaAsset: mediaAsset,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier,
            clips: mappedClips,
            selectedNLEClipID: selectedNLEClipID(in: document, mappedClips: mappedClips),
            videoCanvasDisplaySettings: document.editorState.videoCanvasDisplaySettings,
            cutBoundaries: sortedCutBoundaries(document.cutBoundaries + document.provisionalCutBoundaries),
            markers: document.markers.sorted { $0.frame < $1.frame },
            timelineState: TimelineState(
                playheadTime: time(for: playheadFrame, fps: fps),
                visibleStartTime: 0,
                visibleDuration: totalDuration,
                zoomScale: 1,
                selectedSegmentIDs: []
            ),
            subtitleStorage: subtitleStorage(for: document),
            subtitleSRTPath: subtitleSRTPath(for: document),
            subtitleSegmentCount: subtitleSegmentCount(for: document),
            assetBaseURL: document.assetStorage.flatMap { resolvedURL(for: $0.baseDir, document: document) },
            editableFinalTrack: editableFinalTrack(for: document),
            referenceTextTracks: referenceTextTracks(for: document),
            editorMediaURLs: document.editorState.mediaFiles.compactMap { resolvedURL(for: $0, document: document) },
            lastPlayheadFrame: playheadFrame
        )
    }

    private static func mappedClip(
        _ clip: AISSProjectClip,
        orderFallback: Int,
        document: AISSProjectDocument,
        projectFPS: Double
    ) -> AISSProjectMappedClip {
        let fps = normalizedFPS(clip.fps, fallback: projectFPS)
        let startFrame = clip.timelineStartFrame >= 0
            ? clip.timelineStartFrame
            : frame(for: clip.timelineStart, fps: projectFPS)
        let derivedEndFrame = frame(for: clip.timelineEnd, fps: projectFPS)
        let rawEndFrame = clip.timelineEndFrame > startFrame ? clip.timelineEndFrame : derivedEndFrame
        let endFrame = max(startFrame + 1, rawEndFrame)
        let sourceStartFrame = clip.sourceStartFrame >= 0
            ? clip.sourceStartFrame
            : max(0, frame(for: clip.sourceStart, fps: fps))
        let frameCountFromExplicitRange = clip.sourceEndFrame > sourceStartFrame
            ? clip.sourceEndFrame - sourceStartFrame
            : 0
        let sourceFrameCount = clip.sourceFrameCount > 0
            ? clip.sourceFrameCount
            : max(frameCountFromExplicitRange, max(0, frame(for: clip.sourceDuration, fps: fps)))
        let sourceDuration = clip.sourceDuration > 0
            ? clip.sourceDuration
            : time(for: sourceFrameCount, fps: fps)
        let sourceEndFrame = clip.sourceEndFrame > sourceStartFrame
            ? clip.sourceEndFrame
            : sourceStartFrame + sourceFrameCount
        let sourceStart = clip.sourceStart > 0
            ? clip.sourceStart
            : time(for: sourceStartFrame, fps: fps)
        let sourceEnd = clip.sourceEnd > sourceStart
            ? clip.sourceEnd
            : sourceStart + sourceDuration
        let sourceMediaFrameCount = clip.sourceMediaFrameCount > 0
            ? clip.sourceMediaFrameCount
            : max(sourceEndFrame, sourceFrameCount)
        let sourceMediaDuration = clip.sourceMediaDuration > 0
            ? clip.sourceMediaDuration
            : max(sourceEnd, time(for: sourceMediaFrameCount, fps: fps))
        let url = resolvedURL(for: clip.sourcePath, document: document)

        return AISSProjectMappedClip(
            id: clip.id.isEmpty ? "clip_\(orderFallback + 1)" : clip.id,
            timelineTrackID: clip.timelineTrackID.isEmpty ? "video_track_0" : clip.timelineTrackID,
            timelineTrackType: clip.timelineTrackType.isEmpty ? "video" : clip.timelineTrackType,
            timelineTrackOrder: clip.timelineTrackOrder,
            order: clip.order > 0 ? clip.order : orderFallback,
            kind: mediaKind(from: clip.type),
            sourceURL: url,
            displayName: displayName(for: url, fallbackPath: clip.sourcePath),
            timelineStartFrame: startFrame,
            timelineEndFrame: endFrame,
            timelineStart: time(for: startFrame, fps: projectFPS),
            timelineEnd: time(for: endFrame, fps: projectFPS),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: sourceDuration,
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceStart: sourceStart,
            sourceEnd: sourceEnd,
            sourceMediaFrameCount: sourceMediaFrameCount,
            sourceMediaDuration: sourceMediaDuration,
            fps: fps,
            sourceSize: sourceSize(width: clip.width, height: clip.height),
            sourceInstanceID: clip.sourceInstanceID
        )
    }

    private static func sortedCutBoundaries(_ boundaries: [AISSProjectCutBoundary]) -> [AISSProjectCutBoundary] {
        guard boundaries.count > 1 else { return boundaries }
        return boundaries.sorted { lhs, rhs in
            if lhs.frame == rhs.frame {
                return lhs.kind == .exact && rhs.kind != .exact
            }
            return lhs.frame < rhs.frame
        }
    }

    private static func selectedNLEClipID(
        in document: AISSProjectDocument,
        mappedClips: [AISSProjectMappedClip]
    ) -> String? {
        guard let selectedID = document.editorState.selectedNLEClipID,
              mappedClips.contains(where: { $0.id == selectedID }) else {
            return nil
        }
        return selectedID
    }

    private static func editableFinalTrack(for document: AISSProjectDocument) -> AISSProjectResolvedTextTrack? {
        document.editableFinalTrack.map {
            resolvedTextTrack(key: $0.key, track: $0, role: .editable, document: document)
        }
    }

    private static func referenceTextTracks(for document: AISSProjectDocument) -> [AISSProjectResolvedTextTrack] {
        let editablePath = document.editableFinalTrack?.path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let candidates = Array(document.subtitles.externalTracks) + Array(document.editorState.sttExternalTracks)
        var seen: Set<String> = []
        var tracks: [AISSProjectResolvedTextTrack] = []

        for (key, track) in candidates.sorted(by: compareTextTracks) {
            guard !isEditableFinalTrack(key: key, track: track, editablePath: editablePath) else { continue }
            let identity = textTrackIdentity(key: key, track: track)
            guard !seen.contains(identity) else { continue }
            seen.insert(identity)
            tracks.append(resolvedTextTrack(key: key, track: track, role: .reference, document: document))
        }
        return tracks
    }

    private static func resolvedTextTrack(
        key: String,
        track: AISSProjectTextTrack,
        role: AISSProjectTextTrackRole,
        document: AISSProjectDocument
    ) -> AISSProjectResolvedTextTrack {
        AISSProjectResolvedTextTrack(
            key: track.key.isEmpty ? key : track.key,
            source: track.source.isEmpty ? key : track.source,
            role: role,
            path: track.path,
            url: resolvedURL(for: track.path, document: document),
            format: track.format.isEmpty ? "srt" : track.format,
            segmentCount: track.segmentCount,
            signature: track.signature
        )
    }

    private static func mediaAsset(
        for document: AISSProjectDocument,
        primaryMediaURL: URL?
    ) -> MediaAsset? {
        guard let url = primaryMediaURL else { return nil }
        return MediaAsset(
            kind: mediaKind(from: document.video.mediaKind),
            url: url,
            displayName: displayName(
                for: url,
                fallbackPath: document.video.displayName.nilIfEmpty ?? document.video.primaryPath
            ),
            duration: document.video.duration > 0 ? document.video.duration : nil,
            sourceSize: sourceSize(width: document.video.width, height: document.video.height)
        )
    }

    private static func resolvedPrimaryMediaURL(
        for document: AISSProjectDocument,
        photoLibraryVideoIdentifier: String?
    ) -> URL? {
        if let photoLibraryVideoIdentifier,
           let url = photoLibraryURL(for: photoLibraryVideoIdentifier) {
            return url
        }
        if let url = resolvedURL(for: document.video.primaryPath, document: document) {
            return url
        }
        if let firstPath = document.timeline.clips.first?.sourcePath {
            return resolvedURL(for: firstPath, document: document)
        }
        return document.editorState.mediaFiles.compactMap { resolvedURL(for: $0, document: document) }.first
    }

    private static func photoLibraryIdentifier(for document: AISSProjectDocument) -> String? {
        let explicitSource = document.video.mediaSource
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let explicitID = document.video.photoLibraryIdentifier
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        if explicitSource == "photo_library", let explicitID {
            return explicitID
        }
        if let explicitID {
            return explicitID
        }
        if let url = resolvedURL(for: document.video.primaryPath, document: document),
           url.scheme?.lowercased() == "ph" {
            return photoLibraryIdentifier(from: url)
        }
        return nil
    }

    private static func photoLibraryURL(for identifier: String) -> URL? {
        // DEX-184: encode the identifier into the URL *path* (`ph:///…`, empty
        // authority) so iOS host case-folding cannot corrupt the case-sensitive
        // uppercase UUID; `.alphanumerics` keeps the whole id as one path token.
        let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? identifier
        return URL(string: "ph:///\(encoded)")
    }

    private static func photoLibraryIdentifier(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "ph" else { return nil }
        let prefix = "ph://"
        var raw = url.absoluteString.hasPrefix(prefix)
            ? String(url.absoluteString.dropFirst(prefix.count))
            : "\(url.host ?? "")\(url.path)"
        if raw.hasPrefix("/") { raw.removeFirst() }   // ph:/// path separator, not part of the id
        let decoded = raw.removingPercentEncoding ?? raw
        return decoded.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    private static func resolvedURL(for path: String, document: AISSProjectDocument) -> URL? {
        document.resolvedURL(for: path.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func title(for document: AISSProjectDocument) -> String {
        if !document.projectName.isEmpty {
            return document.projectName
        }
        return document.sourceURL?.deletingPathExtension().lastPathComponent ?? ""
    }

    private static func subtitleStorage(for document: AISSProjectDocument) -> String {
        if !document.subtitles.storage.isEmpty {
            return document.subtitles.storage
        }
        return document.editorState.subtitleStorage
    }

    private static func subtitleSRTPath(for document: AISSProjectDocument) -> String {
        if !document.subtitles.srtPath.isEmpty {
            return document.subtitles.srtPath
        }
        return document.editorState.subtitleSRTPath
    }

    private static func subtitleSegmentCount(for document: AISSProjectDocument) -> Int {
        if document.subtitles.segmentCount > 0 {
            return document.subtitles.segmentCount
        }
        return document.editorState.subtitleSegmentCount
    }

    private static func primaryFPS(in document: AISSProjectDocument) -> Double {
        if let clipFPS = document.timeline.clips.map(\.fps).first(where: { $0 > 0 }) {
            return normalizedFPS(clipFPS)
        }
        if document.timeline.primaryFPS > 0 {
            return normalizedFPS(document.timeline.primaryFPS)
        }
        if document.video.primaryFPS > 0 {
            return normalizedFPS(document.video.primaryFPS)
        }
        if let assetFPS = document.assetStorage?.primaryFPS, assetFPS > 0 {
            return normalizedFPS(assetFPS)
        }
        return 30
    }

    private static func mediaKind(from raw: String) -> MediaAssetKind {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "video", "movie":
            return .video
        case "audio", "m4a", "wav", "mp3":
            return .audio
        case "subtitle", "srt":
            return .subtitle
        default:
            return .unknown
        }
    }

    private static func sourceSize(width: Int, height: Int) -> CGSize? {
        guard width > 0, height > 0 else { return nil }
        return CGSize(width: width, height: height)
    }

    private static func displayName(for url: URL?, fallbackPath: String) -> String {
        let fallbackName = URL(fileURLWithPath: fallbackPath).lastPathComponent
        if url?.scheme?.lowercased() == "ph", !fallbackName.isEmpty {
            return fallbackName
        }
        if let url, !url.lastPathComponent.isEmpty {
            return url.lastPathComponent
        }
        return fallbackName
    }

    private static func isEditableFinalTrack(
        key: String,
        track: AISSProjectTextTrack,
        editablePath: String?
    ) -> Bool {
        let loweredKey = key.lowercased()
        let loweredTrackKey = track.key.lowercased()
        let loweredSource = track.source.lowercased()
        let loweredPath = track.path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return loweredKey == "final"
            || loweredTrackKey == "final"
            || loweredSource == "final"
            || (!loweredPath.isEmpty && loweredPath == editablePath)
    }

    private nonisolated static func compareTextTracks(
        _ lhs: (key: String, value: AISSProjectTextTrack),
        _ rhs: (key: String, value: AISSProjectTextTrack)
    ) -> Bool {
        let leftRank = textTrackRank(key: lhs.key, track: lhs.value)
        let rightRank = textTrackRank(key: rhs.key, track: rhs.value)
        if leftRank != rightRank {
            return leftRank < rightRank
        }
        return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
    }

    private nonisolated static func textTrackRank(key: String, track: AISSProjectTextTrack) -> Int {
        let source = (track.source.isEmpty ? key : track.source).uppercased()
        if source.contains("STT1") { return 10 }
        if source.contains("STT2") { return 20 }
        if source.contains("FINAL") { return 0 }
        return 100
    }

    private static func textTrackIdentity(key: String, track: AISSProjectTextTrack) -> String {
        let path = track.path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !path.isEmpty {
            return "path:\(path)"
        }
        let source = track.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "source:\(source.isEmpty ? key.lowercased() : source)"
    }

    private static func firstPositive(_ values: TimeInterval...) -> TimeInterval {
        values.first(where: { $0 > 0 }) ?? 0
    }

    private static func firstPositiveInt(_ values: Int...) -> Int {
        values.first(where: { $0 > 0 }) ?? 0
    }

    private static func frame(for time: TimeInterval, fps: Double) -> Int {
        guard time.isFinite, time > 0 else { return 0 }
        return FrameTimeQuantizer.frame(for: time, fps: fps, mode: .nearest)
    }

    private static func time(for frame: Int, fps: Double) -> TimeInterval {
        guard frame > 0 else { return 0 }
        return FrameTimeQuantizer.time(for: frame, fps: fps)
    }

    private static func normalizedFPS(_ fps: Double, fallback: Double = 30) -> Double {
        FrameTimeQuantizer.normalizeFPS(fps > 0 ? fps : fallback)
    }

    private static func clamped(_ value: Int, lower: Int, upper: Int) -> Int {
        min(max(value, lower), upper)
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
