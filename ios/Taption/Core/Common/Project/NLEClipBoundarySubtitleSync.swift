import Foundation

/// Applies a selected clip-boundary trim to the real subtitles that cross the
/// retracted edge. Owner-confirmed semantics (2026-07-15, Phase 5 I2):
///
/// * **Lengthen** (the clip grew on the moved edge) — every subtitle is left
///   byte-for-byte unchanged. The grown span is intentionally subtitle-free
///   ("늘림=자막 불변, 늘어난 구간 무자막"); the clip edge no longer drags the
///   adjacent caption with it.
/// * **Shorten** (the clip retracted on the moved edge) — every real subtitle
///   overlapping the removed span is trimmed back to the new clip boundary; any
///   caption that falls entirely outside the surviving clip span is deleted
///   ("줄임=걸친 자막 경계까지 트림, 완전히 벗어나면 삭제").
///
/// Both edges are handled symmetrically. The transform is pure so the caller can
/// apply it immediately, register a single undo step, and surface a status
/// message with no confirmation popup.
nonisolated enum NLEClipBoundarySubtitleSync {
    nonisolated struct Result: Equatable, Sendable {
        let subtitles: [SubtitleSegment]
        /// Real subtitles whose timing was clamped back to the new boundary.
        let trimmedIDs: [UUID]
        /// Real subtitles removed because they fell entirely outside the clip.
        let deletedIDs: [UUID]

        var didChange: Bool { !trimmedIDs.isEmpty || !deletedIDs.isEmpty }
    }

    nonisolated static func applying(
        previousClip: AISSProjectMappedClip,
        updatedClip: AISSProjectMappedClip,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        subtitles: [SubtitleSegment],
        fps: Double,
        minimumFrameCount: Int = 1
    ) -> Result {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let minimumFrames = max(1, minimumFrameCount)
        let oldStart = previousClip.timelineStartFrame
        let oldEnd = previousClip.timelineEndFrame
        let newStart = updatedClip.timelineStartFrame
        let newEnd = updatedClip.timelineEndFrame

        // The removed span exists only for a shorten on the moved edge. A
        // lengthen (or an unchanged edge) leaves every subtitle untouched.
        let removedLowerBound: Int
        let removedUpperBound: Int
        let survivingBoundary: Int
        switch edge {
        case .leading:
            guard newStart > oldStart else {
                return Result(subtitles: subtitles, trimmedIDs: [], deletedIDs: [])
            }
            removedLowerBound = oldStart
            removedUpperBound = newStart
            survivingBoundary = newStart
        case .trailing:
            guard newEnd < oldEnd else {
                return Result(subtitles: subtitles, trimmedIDs: [], deletedIDs: [])
            }
            removedLowerBound = newEnd
            removedUpperBound = oldEnd
            survivingBoundary = newEnd
        }

        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(subtitles.count)
        var trimmedIDs: [UUID] = []
        var deletedIDs: [UUID] = []
        for subtitle in subtitles {
            guard !subtitle.isGap else {
                updated.append(subtitle)
                continue
            }
            let range = FrameClockSync.segmentFrameRange(for: subtitle, fps: normalizedFPS)
            // A caption crosses the retracted edge when it overlaps the removed
            // span. Captions fully on the surviving side (or beyond the clip on
            // the far side of the removed span) stay identical.
            guard range.lowerBound < removedUpperBound,
                  range.upperBound > removedLowerBound else {
                updated.append(subtitle)
                continue
            }
            let adjustedStart: Int
            let adjustedEnd: Int
            switch edge {
            case .leading:
                adjustedStart = max(range.lowerBound, survivingBoundary)
                adjustedEnd = range.upperBound
            case .trailing:
                adjustedStart = range.lowerBound
                adjustedEnd = min(range.upperBound, survivingBoundary)
            }
            if adjustedEnd - adjustedStart >= minimumFrames {
                updated.append(
                    subtitle.updatingTiming(
                        startFrame: adjustedStart,
                        endFrame: adjustedEnd,
                        fps: normalizedFPS
                    )
                )
                trimmedIDs.append(subtitle.id)
            } else {
                deletedIDs.append(subtitle.id)
            }
        }

        // Only a structural change (deletion) needs display-cue renumbering;
        // pure trims preserve every row's persistent index, keeping the commit
        // as narrow as the single-edge sync it replaces.
        let resolved = deletedIDs.isEmpty ? updated : SubtitleTimelineRows.renumber(updated)
        return Result(subtitles: resolved, trimmedIDs: trimmedIDs, deletedIDs: deletedIDs)
    }
}
