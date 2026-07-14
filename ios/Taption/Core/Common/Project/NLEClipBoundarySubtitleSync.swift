import Foundation

/// Applies a selected clip-boundary edit to only the real subtitle touching
/// that same edge. Unrelated subtitle timing and content stay byte-for-byte
/// unchanged so a clip trim remains a narrow D1-spliceable document edit.
nonisolated enum NLEClipBoundarySubtitleSync {
    nonisolated enum Outcome: Equatable, Sendable {
        case unchanged
        case adjusted(UUID)
        case deleted(UUID)
    }

    nonisolated struct Result: Equatable, Sendable {
        let subtitles: [SubtitleSegment]
        let outcome: Outcome
    }

    nonisolated static func applying(
        previousClip: AISSProjectMappedClip,
        updatedClip: AISSProjectMappedClip,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        subtitles: [SubtitleSegment],
        fps: Double,
        minimumFrameCount: Int = 1,
        boundaryToleranceFrames: Int = 1
    ) -> Result {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let oldBoundary = edge == .leading
            ? previousClip.timelineStartFrame
            : previousClip.timelineEndFrame
        let newBoundary = edge == .leading
            ? updatedClip.timelineStartFrame
            : updatedClip.timelineEndFrame
        guard newBoundary != oldBoundary else {
            return Result(subtitles: subtitles, outcome: .unchanged)
        }

        let tolerance = max(0, boundaryToleranceFrames)
        guard let candidateIndex = subtitles.indices.first(where: { index in
            let subtitle = subtitles[index]
            guard !subtitle.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: subtitle, fps: normalizedFPS)
            let boundary = edge == .leading ? range.lowerBound : range.upperBound
            return abs(boundary - oldBoundary) <= tolerance
                && range.upperBound > previousClip.timelineStartFrame
                && range.lowerBound < previousClip.timelineEndFrame
        }) else {
            return Result(subtitles: subtitles, outcome: .unchanged)
        }

        let candidate = subtitles[candidateIndex]
        let candidateRange = FrameClockSync.segmentFrameRange(for: candidate, fps: normalizedFPS)
        let minimumFrames = max(1, minimumFrameCount)
        let neighborRange = nearestRealNeighborRange(
            around: candidateIndex,
            in: subtitles,
            fps: normalizedFPS
        )
        let adjustedStart: Int
        let adjustedEnd: Int
        switch edge {
        case .leading:
            adjustedStart = max(newBoundary, neighborRange.previousEnd ?? Int.min)
            adjustedEnd = candidateRange.upperBound
        case .trailing:
            adjustedStart = candidateRange.lowerBound
            adjustedEnd = min(newBoundary, neighborRange.nextStart ?? Int.max)
        }

        guard adjustedEnd - adjustedStart >= minimumFrames else {
            var updated = subtitles
            updated.remove(at: candidateIndex)
            return Result(subtitles: updated, outcome: .deleted(candidate.id))
        }
        guard adjustedStart != candidateRange.lowerBound
                || adjustedEnd != candidateRange.upperBound else {
            return Result(subtitles: subtitles, outcome: .unchanged)
        }

        var updated = subtitles
        updated[candidateIndex] = candidate.updatingTiming(
            startFrame: adjustedStart,
            endFrame: adjustedEnd,
            fps: normalizedFPS
        )
        return Result(subtitles: updated, outcome: .adjusted(candidate.id))
    }

    private nonisolated static func nearestRealNeighborRange(
        around index: Int,
        in subtitles: [SubtitleSegment],
        fps: Double
    ) -> (previousEnd: Int?, nextStart: Int?) {
        let previousEnd = subtitles[..<index].reversed().first(where: { !$0.isGap }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps).upperBound
        }
        let nextStart = subtitles[(index + 1)...].first(where: { !$0.isGap }).map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps).lowerBound
        }
        return (previousEnd, nextStart)
    }
}
