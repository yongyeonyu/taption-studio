import Foundation

/// Bridges the live subtitle/clip models to the pure `NLESubtitleClipSync`
/// source-frame math so a clip trim / ripple edit re-derives every subtitle's
/// timeline position from the **source content it covers** (item#3
/// `clip-trim-editing-and-subtitle-clip-relative-sync`).
///
/// `SubtitleSegment` is timeline-time-anchored, so each subtitle's source-frame
/// range is recovered from every clip portion it intersected in
/// `previousClips`, then re-placed across `updatedClips`:
/// - a subtitle trimmed out of every clip is dropped;
/// - a straddling subtitle is clipped to the clip boundary;
/// - a subtitle spanning a cut splits into one segment per clip, including a
///   boundary between different source files.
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
        let frameRate = FrameTimeQuantizer.rate(for: fps)
        let frameRateNumerator = Double(frameRate.numerator)
        let frameRateDenominator = Double(frameRate.denominator)
        @inline(__always)
        func frame(for time: TimeInterval) -> Int {
            guard time.isFinite, time > 0 else { return 0 }
            return Int(
                (time * frameRateNumerator / frameRateDenominator)
                    .rounded(.toNearestOrAwayFromZero)
            )
        }
        @inline(__always)
        func time(for frame: Int) -> TimeInterval {
            guard frame > 0 else { return 0 }
            return Double(frame) * frameRateDenominator / frameRateNumerator
        }
        let previousTimelineIndex = TimelineClipIntervalIndex(clips: previousClips)
        let hasMatchingClipCount = previousClips.count == updatedClips.count
        let hasStableClipOrder =
            hasMatchingClipCount
            && zip(previousClips, updatedClips).allSatisfy {
                $0.0.id == $0.1.id
            }
        let hasClipOrderChange = hasMatchingClipCount && !hasStableClipOrder
        var isPureClipReorder = false
        if hasClipOrderChange {
            let previousByID = Dictionary(
                uniqueKeysWithValues: previousClips.map { ($0.id, $0) }
            )
            let isPureReorder = updatedClips.allSatisfy { updated in
                guard let previous = previousByID[updated.id] else { return false }
                return previous.sourceStartFrame == updated.sourceStartFrame
                    && previous.sourceEndFrame == updated.sourceEndFrame
                    && previous.sourceInstanceID == updated.sourceInstanceID
                    && previous.sourceURL == updated.sourceURL
            }
            if isPureReorder {
                isPureClipReorder = true
            }
        }
        // A trim keeps the clip IDs in the same order and only changes source /
        // timeline bounds. A pure reorder keeps each clip's source bounds. Both
        // cases can place subtitle slices directly by ID, avoiding construction
        // of the richer source-space interval index for all 300 clips on every
        // edit commit.
        let directUpdatedClipByID: [String: AISSProjectMappedClip]? =
            hasStableClipOrder || isPureClipReorder
                ? Dictionary(uniqueKeysWithValues: updatedClips.map { ($0.id, $0) })
                : nil
        let fallbackSourceIndex: SourceClipIntervalIndex? =
            directUpdatedClipByID == nil
                ? SourceClipIntervalIndex(
                    previousClips: previousClips,
                    updatedClips: updatedClips
                )
                : nil

        var recomputed: [SubtitleSegment] = []
        recomputed.reserveCapacity(subtitles.count)
        var changed = false
        for subtitle in subtitles {
            let startFrame = frame(for: subtitle.start)
            let endFrame = max(
                startFrame + 1,
                frame(for: subtitle.end)
            )
            let previousOverlaps = previousTimelineIndex.overlapping(
                startFrame: startFrame,
                endFrame: endFrame
            )
            guard !subtitle.isGap,
                  previousOverlaps.contains(where: {
                      $0.timelineStartFrame <= startFrame && startFrame < $0.timelineEndFrame
                  }) else {
                // Gap row, or not inside any clip → unaffected by the trim.
                recomputed.append(subtitle)
                continue
            }
            changed = true

            // Split the subtitle at every previous clip boundary first. Each
            // slice then owns an unambiguous source space, so a caption crossing
            // from file A to file B follows both clips after a reorder without
            // comparing or merging unrelated source-frame numbers.
            let placementStartIndex = recomputed.count
            for previous in previousOverlaps {
                let overlapStartFrame = max(startFrame, previous.timelineStartFrame)
                let overlapEndFrame = min(endFrame, previous.timelineEndFrame)
                guard overlapEndFrame > overlapStartFrame else { continue }
                let sourceStart = previous.sourceStartFrame
                    + (overlapStartFrame - previous.timelineStartFrame)
                let sourceEnd = sourceStart + (overlapEndFrame - overlapStartFrame)

                // Inline the tiny source-range intersection instead of
                // allocating an anchor, filtered clip array and placement array
                // for each of 1,000 rows. The math is identical to
                // `NLESubtitleClipSync.placements`.
                if let updated = directUpdatedClipByID?[previous.id] {
                    let visibleStart = max(sourceStart, updated.sourceStartFrame)
                    let visibleEnd = min(sourceEnd, updated.sourceEndFrame)
                    if visibleStart < visibleEnd {
                        let timelineStart = updated.timelineStartFrame
                            + (visibleStart - updated.sourceStartFrame)
                        recomputed.append(
                            SubtitleSegment(
                                id: subtitle.id,
                                index: subtitle.index,
                                start: time(for: timelineStart),
                                end: time(for: timelineStart + (visibleEnd - visibleStart)),
                                text: subtitle.text,
                                speaker: subtitle.speaker,
                                speakerLineAssignments: subtitle.speakerLineAssignments,
                                isGap: subtitle.isGap,
                                source: subtitle.source
                            )
                        )
                    }
                } else {
                    fallbackSourceIndex?.forEachOverlapping(
                        sourceStartFrame: sourceStart,
                        sourceEndFrame: sourceEnd,
                        owner: previous
                    ) { updated in
                        let visibleStart = max(sourceStart, updated.sourceStartFrame)
                        let visibleEnd = min(sourceEnd, updated.sourceEndFrame)
                        guard visibleStart < visibleEnd else { return }
                        let timelineStart = updated.timelineStartFrame
                            + (visibleStart - updated.sourceStartFrame)
                        recomputed.append(
                            SubtitleSegment(
                                id: subtitle.id,
                                index: subtitle.index,
                                start: time(for: timelineStart),
                                end: time(for: timelineStart + (visibleEnd - visibleStart)),
                                text: subtitle.text,
                                speaker: subtitle.speaker,
                                speakerLineAssignments: subtitle.speakerLineAssignments,
                                isGap: subtitle.isGap,
                                source: subtitle.source
                            )
                        )
                    }
                }
            }
            let placementCount = recomputed.count - placementStartIndex
            if placementCount > 1 {
                for index in placementStartIndex..<recomputed.count {
                    let segment = recomputed[index]
                    recomputed[index] = SubtitleSegment(
                        id: UUID(),
                        index: segment.index,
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
        }

        guard changed else { return subtitles }

        // Trim/cut/join normally emit rows in final timeline order already.
        // Avoid an unconditional O(n log n) sort over the 1,000-caption commit;
        // clip reorder still falls back to the exact existing sort whenever the
        // direct placement order is no longer monotonic.
        let isAlreadyTimelineOrdered = recomputed.indices.dropFirst().allSatisfy { index in
            recomputed[index - 1].start <= recomputed[index].start
        }
        if !isAlreadyTimelineOrdered {
            recomputed.sort { $0.start < $1.start }
        }
        for index in recomputed.indices where recomputed[index].index != index + 1 {
            recomputed[index] = recomputed[index].updatingIndex(index + 1)
        }
        return recomputed
    }

    /// The clip lane is ordered once per commit instead of filtering and
    /// sorting all clips for every subtitle row.
    private struct TimelineClipIntervalIndex {
        let clips: [AISSProjectMappedClip]

        init(clips: [AISSProjectMappedClip]) {
            let isAlreadyOrdered = clips.indices.dropFirst().allSatisfy { index in
                let previous = clips[index - 1]
                let current = clips[index]
                return previous.timelineStartFrame < current.timelineStartFrame
                    || (
                        previous.timelineStartFrame == current.timelineStartFrame
                            && previous.timelineEndFrame <= current.timelineEndFrame
                    )
            }
            self.clips = isAlreadyOrdered
                ? clips
                : clips.sorted {
                    $0.timelineStartFrame == $1.timelineStartFrame
                        ? $0.timelineEndFrame < $1.timelineEndFrame
                        : $0.timelineStartFrame < $1.timelineStartFrame
                }
        }

        func overlapping(startFrame: Int, endFrame: Int) -> ArraySlice<AISSProjectMappedClip> {
            let upperBound = firstIndexWithTimelineStart(atLeast: endFrame)
            guard upperBound > 0 else { return clips[0..<0] }
            var lowerBound = upperBound
            while lowerBound > 0, clips[lowerBound - 1].timelineEndFrame > startFrame {
                lowerBound -= 1
            }
            return clips[lowerBound..<upperBound]
        }

        private func firstIndexWithTimelineStart(atLeast frame: Int) -> Int {
            var lowerBound = 0
            var upperBound = clips.count
            while lowerBound < upperBound {
                let middle = lowerBound + (upperBound - lowerBound) / 2
                if clips[middle].timelineStartFrame < frame {
                    lowerBound = middle + 1
                } else {
                    upperBound = middle
                }
            }
            return lowerBound
        }
    }

    /// Same-source descendants are grouped once and source-range queried with a
    /// binary-search prefix. A 300-clip / 1,000-caption trim no longer performs
    /// a 300-element source filter for every caption slice.
    private struct SourceClipIntervalIndex {
        private let intervalsByOwnerID: [String: SourceClipIntervals]

        init(
            previousClips: [AISSProjectMappedClip],
            updatedClips: [AISSProjectMappedClip]
        ) {
            var grouped: [SourceSpaceKey: [AISSProjectMappedClip]] = [:]
            var byID: [String: AISSProjectMappedClip] = [:]
            var normalizedFPSByBits: [UInt64: Double] = [:]
            grouped.reserveCapacity(updatedClips.count)
            byID.reserveCapacity(updatedClips.count)
            normalizedFPSByBits.reserveCapacity(4)
            func sourceKey(_ clip: AISSProjectMappedClip) -> SourceSpaceKey {
                let bits = clip.fps.bitPattern
                let normalizedFPS: Double
                if let cached = normalizedFPSByBits[bits] {
                    normalizedFPS = cached
                } else {
                    normalizedFPS = FrameClockSync.normalizeFPS(clip.fps)
                    normalizedFPSByBits[bits] = normalizedFPS
                }
                return SourceSpaceKey(clip, normalizedFPS: normalizedFPS)
            }
            for clip in updatedClips {
                grouped[sourceKey(clip), default: []].append(clip)
                byID[clip.id] = clip
            }
            for key in Array(grouped.keys) {
                grouped[key]?.sort {
                    $0.sourceStartFrame == $1.sourceStartFrame
                        ? $0.sourceEndFrame < $1.sourceEndFrame
                    : $0.sourceStartFrame < $1.sourceStartFrame
                }
            }
            var groupedIntervals: [SourceSpaceKey: SourceClipIntervals] = [:]
            groupedIntervals.reserveCapacity(grouped.count)
            for (key, clips) in grouped {
                groupedIntervals[key] = SourceClipIntervals(clips: clips)
            }
            var byOwnerID: [String: SourceClipIntervals] = [:]
            byOwnerID.reserveCapacity(previousClips.count)
            for owner in previousClips {
                let key = sourceKey(owner)
                var intervals = groupedIntervals[key] ?? SourceClipIntervals(clips: [])
                if let sameID = byID[owner.id],
                   !intervals.clipIDs.contains(sameID.id),
                   NLESubtitleTrimSync.sharesSourceSpace(sameID, owner) {
                    var candidates = intervals.clips
                    candidates.append(sameID)
                    candidates.sort {
                        $0.sourceStartFrame == $1.sourceStartFrame
                            ? $0.sourceEndFrame < $1.sourceEndFrame
                            : $0.sourceStartFrame < $1.sourceStartFrame
                    }
                    intervals = SourceClipIntervals(clips: candidates)
                }
                byOwnerID[owner.id] = intervals
            }
            intervalsByOwnerID = byOwnerID
        }

        func forEachOverlapping(
            sourceStartFrame: Int,
            sourceEndFrame: Int,
            owner: AISSProjectMappedClip,
            _ body: (AISSProjectMappedClip) -> Void
        ) {
            guard let intervals = intervalsByOwnerID[owner.id] else { return }
            let sourceClips = intervals.clips
            var lowerBound = 0
            var upperBound = sourceClips.count
            while lowerBound < upperBound {
                let middle = lowerBound + (upperBound - lowerBound) / 2
                if sourceClips[middle].sourceStartFrame < sourceEndFrame {
                    lowerBound = middle + 1
                } else {
                    upperBound = middle
                }
            }
            let overlapUpperBound = lowerBound
            lowerBound = 0
            upperBound = overlapUpperBound
            while lowerBound < upperBound {
                let middle = lowerBound + (upperBound - lowerBound) / 2
                if intervals.prefixMaxSourceEndFrame[middle] <= sourceStartFrame {
                    lowerBound = middle + 1
                } else {
                    upperBound = middle
                }
            }
            for clip in sourceClips[lowerBound..<overlapUpperBound]
            where sourceStartFrame < clip.sourceEndFrame {
                body(clip)
            }
        }
    }

    private struct SourceClipIntervals {
        let clips: [AISSProjectMappedClip]
        let prefixMaxSourceEndFrame: [Int]
        let clipIDs: Set<String>

        init(clips: [AISSProjectMappedClip]) {
            self.clips = clips
            var prefix: [Int] = []
            prefix.reserveCapacity(clips.count)
            var maximumEndFrame = Int.min
            var ids = Set<String>()
            ids.reserveCapacity(clips.count)
            for clip in clips {
                maximumEndFrame = max(maximumEndFrame, clip.sourceEndFrame)
                prefix.append(maximumEndFrame)
                ids.insert(clip.id)
            }
            prefixMaxSourceEndFrame = prefix
            clipIDs = ids
        }
    }

    private struct SourceSpaceKey: Hashable {
        let sourceInstanceID: String
        let kind: String
        let timelineTrackID: String
        let timelineTrackType: String
        let timelineTrackOrder: Int
        let sourceURL: URL?
        let displayName: String
        let sourceMediaFrameCount: Int
        let normalizedFPS: Double

        init(_ clip: AISSProjectMappedClip, normalizedFPS: Double) {
            sourceInstanceID = clip.sourceInstanceID
            kind = clip.kind.rawValue
            timelineTrackID = clip.timelineTrackID
            timelineTrackType = clip.timelineTrackType
            timelineTrackOrder = clip.timelineTrackOrder
            sourceURL = clip.sourceURL
            displayName = clip.displayName
            sourceMediaFrameCount = clip.sourceMediaFrameCount
            self.normalizedFPS = normalizedFPS
        }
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
