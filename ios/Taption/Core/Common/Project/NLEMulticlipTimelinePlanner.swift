import CoreGraphics
import Foundation

nonisolated enum NLEMulticlipTimelinePlanner {
    nonisolated struct MediaDraft: Equatable, Sendable {
        let sourceURL: URL?
        let displayName: String
        let duration: TimeInterval
        let fps: Double
        let sourceSize: CGSize?
        let kind: MediaAssetKind

        nonisolated init(
            sourceURL: URL?,
            displayName: String,
            duration: TimeInterval,
            fps: Double,
            sourceSize: CGSize? = nil,
            kind: MediaAssetKind = .video
        ) {
            self.sourceURL = sourceURL
            self.displayName = displayName
            self.duration = duration
            self.fps = fps
            self.sourceSize = sourceSize
            self.kind = kind
        }
    }

    nonisolated enum ClipNavigationDirection: Equatable, Sendable {
        case previous
        case next
    }

    nonisolated struct ClipFocusTarget: Equatable, Sendable {
        let clipID: String
        let frame: Int
        let time: TimeInterval
    }

    nonisolated static func appendedClips(
        after existingClips: [AISSProjectMappedClip],
        mediaDrafts: [MediaDraft],
        timelineFPS: Double,
        timelineTrackID: String = "video_track_0",
        timelineTrackType: String = "video",
        timelineTrackOrder: Int = 0
    ) -> [AISSProjectMappedClip] {
        guard !mediaDrafts.isEmpty else { return [] }
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        var cursorFrame = appendStartFrame(
            existingClips: existingClips,
            timelineTrackID: timelineTrackID,
            timelineTrackType: timelineTrackType,
            timelineTrackOrder: timelineTrackOrder
        )
        let firstOrder = (existingClips.map(\.order).max() ?? -1) + 1

        return mediaDrafts.enumerated().map { index, draft in
            let sourceFPS = FrameClockSync.normalizeFPS(draft.fps)
            let duration = max(0, draft.duration.isFinite ? draft.duration : 0)
            let timelineFrameCount = max(1, FrameClockSync.frameCount(duration: duration, fps: normalizedTimelineFPS))
            let sourceFrameCount = max(1, FrameClockSync.frameCount(duration: duration, fps: sourceFPS))
            let startFrame = cursorFrame
            let endFrame = startFrame + timelineFrameCount
            cursorFrame = endFrame
            let order = firstOrder + index
            return AISSProjectMappedClip(
                id: stableClipID(order: order, draft: draft),
                timelineTrackID: timelineTrackID,
                timelineTrackType: timelineTrackType,
                timelineTrackOrder: timelineTrackOrder,
                order: order,
                kind: draft.kind,
                sourceURL: draft.sourceURL,
                displayName: draft.displayName,
                timelineStartFrame: startFrame,
                timelineEndFrame: endFrame,
                timelineStart: FrameClockSync.time(for: startFrame, fps: normalizedTimelineFPS),
                timelineEnd: FrameClockSync.time(for: endFrame, fps: normalizedTimelineFPS),
                sourceFrameCount: sourceFrameCount,
                sourceDuration: duration,
                fps: sourceFPS,
                sourceSize: draft.sourceSize
            )
        }
    }

    nonisolated static func appending(
        mediaDrafts: [MediaDraft],
        to existingClips: [AISSProjectMappedClip],
        timelineFPS: Double,
        timelineTrackID: String = "video_track_0",
        timelineTrackType: String = "video",
        timelineTrackOrder: Int = 0
    ) -> [AISSProjectMappedClip] {
        existingClips + appendedClips(
            after: existingClips,
            mediaDrafts: mediaDrafts,
            timelineFPS: timelineFPS,
            timelineTrackID: timelineTrackID,
            timelineTrackType: timelineTrackType,
            timelineTrackOrder: timelineTrackOrder
        )
    }

    nonisolated static func focusTarget(
        for clipID: String,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> ClipFocusTarget? {
        guard let clip = clips.first(where: { $0.id == clipID }) else { return nil }
        let normalizedFPS = FrameClockSync.normalizeFPS(timelineFPS)
        return ClipFocusTarget(
            clipID: clip.id,
            frame: clip.timelineStartFrame,
            time: FrameClockSync.time(for: clip.timelineStartFrame, fps: normalizedFPS)
        )
    }

    nonisolated static func navigationTargetClipID(
        from clipID: String,
        direction: ClipNavigationDirection,
        in clips: [AISSProjectMappedClip]
    ) -> String? {
        guard let current = clips.first(where: { $0.id == clipID }) else { return nil }
        let ordered = orderedClips(onSameTrackAs: current, in: clips)
        guard let index = ordered.firstIndex(where: { $0.id == clipID }) else { return nil }
        switch direction {
        case .previous:
            return ordered[max(0, index - 1)].id
        case .next:
            return ordered[min(ordered.count - 1, index + 1)].id
        }
    }

    private nonisolated static func appendStartFrame(
        existingClips: [AISSProjectMappedClip],
        timelineTrackID: String,
        timelineTrackType: String,
        timelineTrackOrder: Int
    ) -> Int {
        let targetTrackClips = existingClips.filter {
            $0.timelineTrackID == timelineTrackID &&
                $0.timelineTrackType == timelineTrackType &&
                $0.timelineTrackOrder == timelineTrackOrder
        }
        return (targetTrackClips.isEmpty ? existingClips : targetTrackClips)
            .map(\.timelineEndFrame)
            .max() ?? 0
    }

    private nonisolated static func orderedClips(
        onSameTrackAs current: AISSProjectMappedClip,
        in clips: [AISSProjectMappedClip]
    ) -> [AISSProjectMappedClip] {
        clips
            .filter {
                $0.timelineTrackID == current.timelineTrackID &&
                    $0.timelineTrackType == current.timelineTrackType &&
                    $0.timelineTrackOrder == current.timelineTrackOrder
            }
            .sorted { lhs, rhs in
                if lhs.timelineStartFrame == rhs.timelineStartFrame {
                    if lhs.timelineEndFrame == rhs.timelineEndFrame {
                        return lhs.id < rhs.id
                    }
                    return lhs.timelineEndFrame < rhs.timelineEndFrame
                }
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
    }

    private nonisolated static func stableClipID(order: Int, draft: MediaDraft) -> String {
        let source = draft.sourceURL?.deletingPathExtension().lastPathComponent ??
            (draft.displayName as NSString).deletingPathExtension
        let slug = source
            .lowercased()
            .map { character -> Character in
                character.isASCII && (character.isLetter || character.isNumber) ? character : "_"
            }
            .reduce(into: "") { partial, character in
                if character != "_" || partial.last != "_" {
                    partial.append(character)
                }
            }
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let safeSlug = slug.isEmpty ? "media" : String(slug.prefix(32))
        return "clip_\(order)_\(safeSlug)"
    }
}
