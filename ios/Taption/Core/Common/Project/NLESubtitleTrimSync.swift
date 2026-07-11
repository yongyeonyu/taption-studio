import Foundation

/// Bridges the live subtitle/clip models to the pure `NLESubtitleClipSync`
/// source-frame math so a clip trim / ripple edit re-derives every subtitle's
/// timeline position from the **source content it covers** (item#3
/// `clip-trim-editing-and-subtitle-clip-relative-sync`).
///
/// `SubtitleSegment` is timeline-time-anchored, so each subtitle's source-frame
/// range is recovered from the clip that contained it in `previousClips`, then
/// re-placed across `updatedClips`:
/// - a subtitle trimmed out of every clip is dropped;
/// - a straddling subtitle is clipped to the clip boundary;
/// - a subtitle spanning a cut splits into one segment per clip.
///
/// Gap rows and subtitles not owned by any previous clip (e.g. sitting in a gap)
/// are left untouched — they are timeline structure, not source-anchored content.
nonisolated enum NLESubtitleTrimSync {
    nonisolated static func recomputedSubtitles(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)

        var recomputed: [SubtitleSegment] = []
        var changed = false
        for subtitle in subtitles {
            let startFrame = FrameClockSync.frame(for: subtitle.start, fps: normalizedFPS)
            let owningPrevious = subtitle.isGap ? nil : previousClips.first {
                $0.timelineStartFrame <= startFrame && startFrame < $0.timelineEndFrame
            }
            guard let previous = owningPrevious else {
                // Gap row, or not inside any clip → unaffected by the trim.
                recomputed.append(subtitle)
                continue
            }
            changed = true

            // Timeline → source through the clip that owned the subtitle (1:1 at
            // normal speed), giving the source range the words belong to.
            let endFrame = FrameClockSync.frame(for: subtitle.end, fps: normalizedFPS)
            let sourceStart = previous.sourceStartFrame + (startFrame - previous.timelineStartFrame)
            let sourceEnd = sourceStart + max(1, endFrame - startFrame)
            let anchor = NLESubtitleClipSync.SubtitleAnchor(
                id: subtitle.id.uuidString,
                sourceStartFrame: sourceStart,
                sourceEndFrameExclusive: sourceEnd
            )

            // Source frame numbers are only comparable between clips cut from the
            // same media; placing across unrelated clips duplicates subtitles
            // whose numeric source ranges happen to collide (e.g. two files both
            // starting at frame 0).
            let placements = NLESubtitleClipSync.placements(
                for: anchor,
                across: updatedClips
                    .filter { Self.sharesSourceSpace($0, previous) }
                    .map(Self.syncClip)
            )
            for placement in placements {
                // Preserve the id for the common one-clip case; a split-at-cut
                // gets fresh ids so Identifiable stays unique.
                let segmentID = placements.count == 1 ? subtitle.id : UUID()
                recomputed.append(
                    SubtitleSegment(
                        id: segmentID,
                        index: subtitle.index,
                        start: FrameClockSync.time(for: placement.timelineStartFrame, fps: normalizedFPS),
                        end: FrameClockSync.time(for: placement.timelineStartFrame + placement.durationFrame, fps: normalizedFPS),
                        text: subtitle.text,
                        speaker: subtitle.speaker,
                        speakerLineAssignments: subtitle.speakerLineAssignments,
                        isGap: subtitle.isGap,
                        source: subtitle.source
                    )
                )
            }
        }

        guard changed else { return subtitles }

        // Re-order by timeline and renumber sequentially (drops leave no holes).
        return recomputed
            .sorted { $0.start < $1.start }
            .enumerated()
            .map { index, segment in
                SubtitleSegment(
                    id: segment.id,
                    index: index + 1,
                    start: segment.start,
                    end: segment.end,
                    text: segment.text,
                    speaker: segment.speaker,
                    speakerLineAssignments: segment.speakerLineAssignments,
                    isGap: segment.isGap,
                    source: segment.source
                )
            }
    }

    private nonisolated static func syncClip(_ clip: AISSProjectMappedClip) -> NLESubtitleClipSync.Clip {
        NLESubtitleClipSync.Clip(
            id: clip.id,
            timelineStartFrame: clip.timelineStartFrame,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrameExclusive: clip.sourceEndFrame
        )
    }

    /// Mirrors `nleClipsShareSpeechRangeSource` (the shipped speech-range remap
    /// contract) but adds per-instance lineage (`sourceInstanceID`, KPD-154 #5):
    /// the same file added twice as two independent clips no longer cross-places
    /// (the file-identity fields match, but the minted lineage differs), while
    /// split-derived pieces still share because the derive path copies the
    /// lineage. The id match covers the trimmed clip itself, whose compared
    /// fields the planner preserves across trim/split/gap-snap. The file-identity
    /// checks are kept alongside the lineage check as defence in depth so a
    /// token collision can never cross-place across genuinely different files.
    private nonisolated static func sharesSourceSpace(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        lhs.id == rhs.id || (
            lhs.sourceInstanceID == rhs.sourceInstanceID &&
                lhs.kind == rhs.kind &&
                lhs.timelineTrackID == rhs.timelineTrackID &&
                lhs.timelineTrackType == rhs.timelineTrackType &&
                lhs.timelineTrackOrder == rhs.timelineTrackOrder &&
                lhs.sourceURL == rhs.sourceURL &&
                lhs.displayName == rhs.displayName &&
                lhs.sourceMediaFrameCount == rhs.sourceMediaFrameCount &&
                FrameClockSync.normalizeFPS(lhs.fps) == FrameClockSync.normalizeFPS(rhs.fps)
        )
    }
}
