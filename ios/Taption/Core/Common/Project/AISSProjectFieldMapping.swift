import CoreGraphics
import Foundation
import FinalierProjectFormatKit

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
    /// What this key MEANS: a clip the user deleted that the project keeps. On a
    /// full timeline it still occupies its frames, so a delete would be
    /// reversible and both apps could show the same film. Absent from older
    /// files, where a deleted clip simply did not exist.
    ///
    /// What is shipped: the key, the v1 read-as-false default, the mapped clip,
    /// a publish→open round trip that keeps the flag with its full-timeline
    /// frames (`FinalierDeletedClipModelTests`), the engine's `markDeleted` and
    /// `restore` commands, and `NLETimelineDisplay`, which closes the holes for
    /// drawing. What is NOT shipped: the editor's delete still removes the clip
    /// and closes the gap, so the app never produces a record with this set and
    /// every projection is currently the identity (`FEAT-027`). Until that
    /// changes this flag is carried and round-tripped, never produced — do not
    /// read the comment above as current behaviour.
    let isDeleted: Bool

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
        sourceInstanceID: String? = nil,
        isDeleted: Bool = false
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
        self.isDeleted = isDeleted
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
        case isDeleted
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
        // Saved before the field existed means nothing was deleted, which is what
        // `false` says.
        self.isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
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

// MARK: - Legacy document values still used by the live timeline/subtitle path

nonisolated enum AISSProjectCutBoundaryKind: String, Codable, Equatable, Sendable {
    case exact = "cut_exact"
    case detected = "cut_detected"
}

nonisolated struct AISSProjectCutBoundary: Codable, Equatable, Sendable {
    let frame: Int
    let time: TimeInterval
    let fps: Double
    let kind: AISSProjectCutBoundaryKind
    let source: String
    let detector: String
    let status: String
}

nonisolated struct AISSProjectReferenceTrackSnapshot: Equatable, Sendable {
    let track: AISSProjectResolvedTextTrack
    let trackURL: URL?
    let rawContent: String?
    let subtitles: [SubtitleSegment]
    let readFailureDescription: String?

    nonisolated var source: String {
        track.source
    }

    nonisolated var isReadable: Bool {
        rawContent != nil
    }

    nonisolated var preservedSegmentCount: Int {
        rawContent == nil ? track.segmentCount : subtitles.count
    }
}
