import CoreGraphics
import Foundation
import TaptionProjectFormatKit

nonisolated enum AISSProjectTextTrackRole: String, Equatable, Sendable {
    case editable
    case reference
}

nonisolated struct AISSProjectResolvedTextTrack: Equatable, Sendable {
    let key: String
    let source: String
    let role: AISSProjectTextTrackRole
    let path: String
    let url: URL?
    let format: String
    let segmentCount: Int
    let signature: String
}

nonisolated struct AISSProjectMappedClip: Equatable, Codable, Sendable {
    let id: String
    let timelineTrackID: String
    let timelineTrackType: String
    let timelineTrackOrder: Int
    let order: Int
    let kind: MediaAssetKind
    let sourceURL: URL?
    let displayName: String
    let timelineStartFrame: Int
    let timelineEndFrame: Int
    let timelineStart: TimeInterval
    let timelineEnd: TimeInterval
    let sourceFrameCount: Int
    let sourceDuration: TimeInterval
    let sourceStartFrame: Int
    let sourceEndFrame: Int
    let sourceStart: TimeInterval
    let sourceEnd: TimeInterval
    let sourceMediaFrameCount: Int
    let sourceMediaDuration: TimeInterval
    let fps: Double
    let sourceSize: CGSize?
    /// Per-instance lineage token (KPD-154 #5). Every clip descending from a
    /// single media-add — through split/trim/adjust/join/move/delete/gap-snap —
    /// shares one `sourceInstanceID`; a new media-add (even of the same file)
    /// mints a fresh one, so trimming one instance never cross-places subtitles
    /// onto an independent sibling instance. Split-derived pieces keep sharing
    /// because the derive path copies the token (KPD-117 split contract).
    let sourceInstanceID: String

    nonisolated init(
        id: String,
        timelineTrackID: String = "video_track_0",
        timelineTrackType: String = "video",
        timelineTrackOrder: Int = 0,
        order: Int,
        kind: MediaAssetKind,
        sourceURL: URL?,
        displayName: String,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        timelineStart: TimeInterval,
        timelineEnd: TimeInterval,
        sourceFrameCount: Int,
        sourceDuration: TimeInterval,
        sourceStartFrame: Int = 0,
        sourceEndFrame: Int? = nil,
        sourceStart: TimeInterval? = nil,
        sourceEnd: TimeInterval? = nil,
        sourceMediaFrameCount: Int? = nil,
        sourceMediaDuration: TimeInterval? = nil,
        fps: Double,
        sourceSize: CGSize?,
        sourceInstanceID: String? = nil
    ) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedSourceStartFrame = max(0, sourceStartFrame)
        let resolvedSourceEndFrame = max(
            resolvedSourceStartFrame,
            sourceEndFrame ?? (resolvedSourceStartFrame + max(0, sourceFrameCount))
        )
        let resolvedSourceStart = max(
            0,
            sourceStart ?? FrameClockSync.time(for: resolvedSourceStartFrame, fps: normalizedFPS)
        )
        let resolvedSourceEnd = max(
            resolvedSourceStart,
            sourceEnd ?? (resolvedSourceStart + max(0, sourceDuration))
        )
        let resolvedMediaFrameCount = max(
            resolvedSourceEndFrame,
            sourceMediaFrameCount ?? max(0, sourceFrameCount)
        )
        let resolvedMediaDuration = max(
            resolvedSourceEnd,
            sourceMediaDuration ?? FrameClockSync.time(for: resolvedMediaFrameCount, fps: normalizedFPS)
        )
        self.id = id
        self.timelineTrackID = timelineTrackID
        self.timelineTrackType = timelineTrackType
        self.timelineTrackOrder = timelineTrackOrder
        self.order = order
        self.kind = kind
        self.sourceURL = sourceURL
        self.displayName = displayName
        self.timelineStartFrame = timelineStartFrame
        self.timelineEndFrame = timelineEndFrame
        self.timelineStart = timelineStart
        self.timelineEnd = timelineEnd
        self.sourceFrameCount = sourceFrameCount
        self.sourceDuration = sourceDuration
        self.sourceStartFrame = resolvedSourceStartFrame
        self.sourceEndFrame = resolvedSourceEndFrame
        self.sourceStart = resolvedSourceStart
        self.sourceEnd = resolvedSourceEnd
        self.sourceMediaFrameCount = resolvedMediaFrameCount
        self.sourceMediaDuration = resolvedMediaDuration
        self.fps = fps
        self.sourceSize = sourceSize
        self.sourceInstanceID = sourceInstanceID ?? Self.legacySourceInstanceID(
            kind: kind,
            timelineTrackID: timelineTrackID,
            timelineTrackType: timelineTrackType,
            timelineTrackOrder: timelineTrackOrder,
            sourceURL: sourceURL,
            displayName: displayName,
            sourceMediaFrameCount: resolvedMediaFrameCount,
            fps: fps
        )
    }

    /// One definition of "this clip occupies the video track". `kind` is the
    /// authority for clips this app created; `timelineTrackType` covers imported
    /// projects whose clip kind did not survive the round trip. Every planner,
    /// editor and store that filters the video track asks this rather than
    /// re-spelling the two-term test.
    nonisolated var isVideoTimelineClip: Bool {
        kind == .video || timelineTrackType == "video"
    }

    /// The canonical timeline ordering: ascending start frame, then ascending
    /// end frame, then `id` as the deterministic tiebreak so equal spans never
    /// reorder between runs. This is the strict form passed to `sorted(by:)`;
    /// `Array.sortedByTimelineOrder()` negates it for its already-ordered scan.
    nonisolated static func timelineOrderPrecedes(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        if lhs.timelineStartFrame == rhs.timelineStartFrame {
            if lhs.timelineEndFrame == rhs.timelineEndFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.timelineStartFrame < rhs.timelineStartFrame
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case timelineTrackID
        case timelineTrackType
        case timelineTrackOrder
        case order
        case kind
        case sourceURL
        case displayName
        case timelineStartFrame
        case timelineEndFrame
        case timelineStart
        case timelineEnd
        case sourceFrameCount
        case sourceDuration
        case sourceStartFrame
        case sourceEndFrame
        case sourceStart
        case sourceEnd
        case sourceMediaFrameCount
        case sourceMediaDuration
        case fps
        case sourceSize
        case sourceInstanceID
    }

    /// Custom decode so pre-KPD-154 saved projects (no `sourceInstanceID` key)
    /// migrate soundly: a missing token falls back to a value derived purely
    /// from the source-identity fields, so same-file clips in an OLD project
    /// collapse to one shared lineage — i.e. they keep the pre-change
    /// cross-placement behavior rather than silently splitting into
    /// independent instances on first load. New projects round-trip their real
    /// minted token. Encoding stays synthesized (writes every stored property,
    /// including `sourceInstanceID`).
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let timelineTrackID = try container.decode(String.self, forKey: .timelineTrackID)
        let timelineTrackType = try container.decode(String.self, forKey: .timelineTrackType)
        let timelineTrackOrder = try container.decode(Int.self, forKey: .timelineTrackOrder)
        let kind = try container.decode(MediaAssetKind.self, forKey: .kind)
        let sourceURL = try container.decodeIfPresent(URL.self, forKey: .sourceURL)
        let displayName = try container.decode(String.self, forKey: .displayName)
        let sourceMediaFrameCount = try container.decode(Int.self, forKey: .sourceMediaFrameCount)
        let fps = try container.decode(Double.self, forKey: .fps)
        self.id = id
        self.timelineTrackID = timelineTrackID
        self.timelineTrackType = timelineTrackType
        self.timelineTrackOrder = timelineTrackOrder
        self.order = try container.decode(Int.self, forKey: .order)
        self.kind = kind
        self.sourceURL = sourceURL
        self.displayName = displayName
        self.timelineStartFrame = try container.decode(Int.self, forKey: .timelineStartFrame)
        self.timelineEndFrame = try container.decode(Int.self, forKey: .timelineEndFrame)
        self.timelineStart = try container.decode(TimeInterval.self, forKey: .timelineStart)
        self.timelineEnd = try container.decode(TimeInterval.self, forKey: .timelineEnd)
        self.sourceFrameCount = try container.decode(Int.self, forKey: .sourceFrameCount)
        self.sourceDuration = try container.decode(TimeInterval.self, forKey: .sourceDuration)
        self.sourceStartFrame = try container.decode(Int.self, forKey: .sourceStartFrame)
        self.sourceEndFrame = try container.decode(Int.self, forKey: .sourceEndFrame)
        self.sourceStart = try container.decode(TimeInterval.self, forKey: .sourceStart)
        self.sourceEnd = try container.decode(TimeInterval.self, forKey: .sourceEnd)
        self.sourceMediaFrameCount = sourceMediaFrameCount
        self.sourceMediaDuration = try container.decode(TimeInterval.self, forKey: .sourceMediaDuration)
        self.fps = fps
        self.sourceSize = try container.decodeIfPresent(CGSize.self, forKey: .sourceSize)
        self.sourceInstanceID = try container.decodeIfPresent(String.self, forKey: .sourceInstanceID)
            ?? Self.legacySourceInstanceID(
                kind: kind,
                timelineTrackID: timelineTrackID,
                timelineTrackType: timelineTrackType,
                timelineTrackOrder: timelineTrackOrder,
                sourceURL: sourceURL,
                displayName: displayName,
                sourceMediaFrameCount: sourceMediaFrameCount,
                fps: fps
            )
    }

    /// Deterministic fallback lineage for clips created without an explicit
    /// token (pre-KPD-154 saved projects, `.aiss` docs with no stored token,
    /// and in-memory fixtures). Built from exactly the source-identity fields
    /// `sharesSourceSpace`/`nleClipsShareSpeechRangeSource` compare, so two
    /// clips that pre-change shared a source space produce the identical token
    /// and keep sharing; genuinely different files produce different tokens and
    /// never cross-place. Deterministic (no random/seeded hashing) so it is
    /// stable across launches and decode round-trips.
    nonisolated static func legacySourceInstanceID(
        kind: MediaAssetKind,
        timelineTrackID: String,
        timelineTrackType: String,
        timelineTrackOrder: Int,
        sourceURL: URL?,
        displayName: String,
        sourceMediaFrameCount: Int,
        fps: Double
    ) -> String {
        let identity = [
            kind.rawValue,
            timelineTrackID,
            timelineTrackType,
            String(timelineTrackOrder),
            sourceURL?.absoluteString ?? "",
            displayName,
            String(sourceMediaFrameCount),
            String(FrameClockSync.normalizeFPS(fps))
        ].joined(separator: "\u{1F}")
        return "legacy-instance\u{1F}\(identity)"
    }
}

extension Array where Element == AISSProjectMappedClip {
    /// Clips in `AISSProjectMappedClip.timelineOrderPrecedes` order. Timeline
    /// arrays are normally already ordered, so the ordered case is proven with a
    /// linear scan and the array is returned untouched — only genuinely
    /// out-of-order input pays for a sort.
    nonisolated func sortedByTimelineOrder() -> [AISSProjectMappedClip] {
        let isAlreadyOrdered = indices.dropFirst().allSatisfy { index in
            !AISSProjectMappedClip.timelineOrderPrecedes(self[index], self[index - 1])
        }
        guard !isAlreadyOrdered else { return self }
        return sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
    }
}

nonisolated struct AISSProjectMappedFields: Equatable, Sendable {
    let sourceURL: URL?
    let title: String
    let storageSchema: String
    let mode: String
    let primaryFPS: Double
    let frameDuration: TimeInterval
    let totalFrames: Int
    let totalDuration: TimeInterval
    let mediaAsset: MediaAsset?
    let photoLibraryVideoIdentifier: String?
    let clips: [AISSProjectMappedClip]
    let selectedNLEClipID: String?
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let cutBoundaries: [AISSProjectCutBoundary]
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    let markers: [TaptionProjectMarkerRecord]
    let timelineState: TimelineState
    let subtitleStorage: String
    let subtitleSRTPath: String
    let subtitleSegmentCount: Int
    let assetBaseURL: URL?
    let editableFinalTrack: AISSProjectResolvedTextTrack?
    let referenceTextTracks: [AISSProjectResolvedTextTrack]
    let editorMediaURLs: [URL]
    let lastPlayheadFrame: Int

    nonisolated var subtitleProjectShell: SubtitleProject {
        SubtitleProject(
            title: title,
            mediaAsset: mediaAsset,
            subtitles: [],
            timelineState: timelineState
        )
    }
}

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
