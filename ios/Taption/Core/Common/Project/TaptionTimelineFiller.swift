import Foundation
import FinalierProjectFormatKit

nonisolated enum TaptionTimelineFillerEdge: String, Codable, Equatable, Hashable, Sendable {
    case leading
    case trailing
}

/// Canonical source-less black-video/silent-audio range.
///
/// A filler is project timeline truth, not imported media: it has no URL,
/// source-space mapping or transition identity. Stable edge IDs let saves,
/// autosaves and Undo replace an existing range instead of accumulating
/// anonymous gaps.
nonisolated struct TaptionTimelineFillerClip: Codable, Equatable, Sendable, Identifiable {
    static let leadingID = "taption.timeline_filler.leading.v1"
    static let trailingID = "taption.timeline_filler.trailing.v1"

    let id: String
    let edge: TaptionTimelineFillerEdge
    let startFrame: Int
    let endFrame: Int
    let fpsMilliframe: Int
    let canvasWidth: Int
    let canvasHeight: Int

    init(
        edge: TaptionTimelineFillerEdge,
        startFrame: Int,
        endFrame: Int,
        fps: Double,
        canvasWidth: Int,
        canvasHeight: Int
    ) {
        let start = max(0, startFrame)
        self.id = edge == .leading ? Self.leadingID : Self.trailingID
        self.edge = edge
        self.startFrame = start
        self.endFrame = max(start, endFrame)
        self.fpsMilliframe = max(
            1,
            Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        )
        self.canvasWidth = max(1, canvasWidth)
        self.canvasHeight = max(1, canvasHeight)
    }

    var frameCount: Int { endFrame - startFrame }
    var fps: Double { Double(fpsMilliframe) / 1_000 }

    private enum CodingKeys: String, CodingKey {
        case edge
        case startFrame
        case endFrame
        case fpsMilliframe
        case canvasWidth
        case canvasHeight
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let edge = try container.decode(TaptionTimelineFillerEdge.self, forKey: .edge)
        let fpsMilliframe = try container.decode(Int.self, forKey: .fpsMilliframe)
        let startFrame = try container.decode(Int.self, forKey: .startFrame)
        let endFrame = try container.decode(Int.self, forKey: .endFrame)
        let canvasWidth = try container.decode(Int.self, forKey: .canvasWidth)
        let canvasHeight = try container.decode(Int.self, forKey: .canvasHeight)
        guard startFrame >= 0,
              endFrame > startFrame,
              fpsMilliframe > 0,
              canvasWidth > 0,
              canvasHeight > 0 else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Invalid canonical timeline filler geometry"
                )
            )
        }
        self.init(
            edge: edge,
            startFrame: startFrame,
            endFrame: endFrame,
            fps: Double(fpsMilliframe) / 1_000,
            canvasWidth: canvasWidth,
            canvasHeight: canvasHeight
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(edge, forKey: .edge)
        try container.encode(startFrame, forKey: .startFrame)
        try container.encode(endFrame, forKey: .endFrame)
        try container.encode(fpsMilliframe, forKey: .fpsMilliframe)
        try container.encode(canvasWidth, forKey: .canvasWidth)
        try container.encode(canvasHeight, forKey: .canvasHeight)
    }
}

nonisolated struct TaptionTimelineFillerState: Codable, Equatable, Sendable {
    static let empty = TaptionTimelineFillerState(clips: [])

    let clips: [TaptionTimelineFillerClip]

    init(clips: [TaptionTimelineFillerClip]) {
        let valid = clips.filter { $0.frameCount > 0 }
        let leading = valid.last { $0.edge == .leading }
        let trailing = valid.last { $0.edge == .trailing }
        self.clips = [leading, trailing]
            .compactMap { $0 }
            .sorted { lhs, rhs in
                if lhs.startFrame == rhs.startFrame {
                    return lhs.id < rhs.id
                }
                return lhs.startFrame < rhs.startFrame
            }
    }

    var leading: TaptionTimelineFillerClip? {
        clips.first { $0.edge == .leading }
    }

    var trailing: TaptionTimelineFillerClip? {
        clips.first { $0.edge == .trailing }
    }

    var totalFrames: Int {
        clips.map(\.endFrame).max() ?? 0
    }

    var isEmpty: Bool { clips.isEmpty }

    private enum CodingKeys: String, CodingKey {
        case clips
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decoded = try container.decodeIfPresent(
            [TaptionTimelineFillerClip].self,
            forKey: .clips
        ) ?? []
        guard decoded.count <= 2,
              Set(decoded.map(\.edge)).count == decoded.count else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Duplicate canonical timeline filler edge"
                )
            )
        }
        self.init(
            clips: decoded
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(clips, forKey: .clips)
    }
}

nonisolated struct TaptionTimelineFillerExtensionPlan: Equatable, Sendable {
    let state: TaptionTimelineFillerState
    let leadingTranslationFrames: Int
    let trailingExtensionFrames: Int

    var didChangeTimeline: Bool {
        leadingTranslationFrames > 0 || trailingExtensionFrames > 0
    }
}

nonisolated enum TaptionTimelineFillerPlanner {
    static func translating(
        clips: [AISSProjectMappedClip],
        by frameDelta: Int,
        timelineFPS: Double
    ) -> [AISSProjectMappedClip] {
        guard frameDelta != 0 else { return clips }
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        return clips.map { clip in
            let startFrame = clip.timelineStartFrame + frameDelta
            let endFrame = clip.timelineEndFrame + frameDelta
            return AISSProjectMappedClip(
                id: clip.id,
                timelineTrackID: clip.timelineTrackID,
                timelineTrackType: clip.timelineTrackType,
                timelineTrackOrder: clip.timelineTrackOrder,
                order: clip.order,
                kind: clip.kind,
                sourceURL: clip.sourceURL,
                displayName: clip.displayName,
                timelineStartFrame: startFrame,
                timelineEndFrame: endFrame,
                timelineStart: FrameClockSync.time(for: startFrame, fps: fps),
                timelineEnd: FrameClockSync.time(for: endFrame, fps: fps),
                sourceFrameCount: clip.sourceFrameCount,
                sourceDuration: clip.sourceDuration,
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: clip.sourceEndFrame,
                sourceStart: clip.sourceStart,
                sourceEnd: clip.sourceEnd,
                sourceMediaFrameCount: clip.sourceMediaFrameCount,
                sourceMediaDuration: clip.sourceMediaDuration,
                fps: clip.fps,
                sourceSize: clip.sourceSize,
                sourceInstanceID: clip.sourceInstanceID,
                isDeleted: clip.isDeleted
            )
        }
    }

    static func translating(
        cutBoundaries: [AISSProjectCutBoundary],
        by frameDelta: Int,
        timelineFPS: Double
    ) -> [AISSProjectCutBoundary] {
        guard frameDelta != 0 else { return cutBoundaries }
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        return cutBoundaries.map { boundary in
            let frame = max(0, boundary.frame + frameDelta)
            return AISSProjectCutBoundary(
                frame: frame,
                time: FrameClockSync.time(for: frame, fps: fps),
                fps: fps,
                kind: boundary.kind,
                source: boundary.source,
                detector: boundary.detector,
                status: boundary.status
            )
        }
    }

    static func translating(
        markers: [TaptionProjectMarkerRecord],
        by frameDelta: Int,
        timelineFPS: Double
    ) -> [TaptionProjectMarkerRecord] {
        guard frameDelta != 0 else { return markers }
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        return markers.map { marker in
            let frame = max(0, marker.frame + frameDelta)
            return TaptionProjectMarkerRecord(
                id: marker.id,
                frame: frame,
                time: FrameClockSync.time(for: frame, fps: fps),
                fps: fps,
                label: marker.label,
                color: marker.color,
                kind: marker.kind,
                chapterTitle: marker.chapterTitle
            )
        }
    }

    static func translating(
        speechRanges: [WaveformSpeechRange],
        by frameDelta: Int,
        timelineFPS: Double
    ) -> [WaveformSpeechRange] {
        guard frameDelta != 0 else { return speechRanges }
        let seconds = FrameClockSync.time(
            for: frameDelta,
            fps: FrameClockSync.normalizeFPS(timelineFPS)
        )
        return speechRanges.map { range in
            WaveformSpeechRange(
                start: range.start + seconds,
                end: range.end + seconds
            )
        }
    }

    /// Resolves the exact filler state required by one signed subtitle move.
    /// The caller applies `leadingTranslationFrames` exactly once to every
    /// timeline-anchored value, including the requested subtitle result.
    static func extensionPlan(
        existing: TaptionTimelineFillerState,
        currentTimelineEndFrame: Int,
        requestedMinimumSubtitleStartFrame: Int,
        requestedMaximumSubtitleEndFrame: Int,
        fps: Double,
        canvasWidth: Int,
        canvasHeight: Int
    ) -> TaptionTimelineFillerExtensionPlan {
        let currentEnd = max(
            0,
            currentTimelineEndFrame,
            existing.totalFrames
        )
        let leadingTranslation = max(0, -requestedMinimumSubtitleStartFrame)
        let translatedCurrentEnd = currentEnd + leadingTranslation
        let translatedRequestedEnd = max(0, requestedMaximumSubtitleEndFrame)
            + leadingTranslation
        let trailingExtension = max(
            0,
            translatedRequestedEnd - translatedCurrentEnd
        )

        let leading: TaptionTimelineFillerClip? = {
            let existingFrames = existing.leading?.frameCount ?? 0
            let frameCount = existingFrames + leadingTranslation
            guard frameCount > 0 else { return nil }
            return TaptionTimelineFillerClip(
                edge: .leading,
                startFrame: 0,
                endFrame: frameCount,
                fps: fps,
                canvasWidth: canvasWidth,
                canvasHeight: canvasHeight
            )
        }()

        let trailing: TaptionTimelineFillerClip? = {
            if let existingTrailing = existing.trailing {
                return TaptionTimelineFillerClip(
                    edge: .trailing,
                    startFrame: existingTrailing.startFrame + leadingTranslation,
                    endFrame: existingTrailing.endFrame
                        + leadingTranslation
                        + trailingExtension,
                    fps: fps,
                    canvasWidth: canvasWidth,
                    canvasHeight: canvasHeight
                )
            }
            guard trailingExtension > 0 else { return nil }
            return TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: translatedCurrentEnd,
                endFrame: translatedCurrentEnd + trailingExtension,
                fps: fps,
                canvasWidth: canvasWidth,
                canvasHeight: canvasHeight
            )
        }()

        return TaptionTimelineFillerExtensionPlan(
            state: TaptionTimelineFillerState(
                clips: [leading, trailing].compactMap { $0 }
            ),
            leadingTranslationFrames: leadingTranslation,
            trailingExtensionFrames: trailingExtension
        )
    }
}
