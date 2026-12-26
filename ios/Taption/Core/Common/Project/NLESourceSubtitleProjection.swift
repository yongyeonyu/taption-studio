import CryptoKit
import Foundation

/// Pure source → timeline caption projection: the caption twin of
/// `NLEWaveformDerivedAssembly`.
///
/// The clip in/out list is the only truth about the edit. Everything the user
/// sees on the subtitle lane is *derived* here, in one pass, from raw
/// source-domain captions (`NLESourceSubtitleDomain`) plus the user's revision
/// overlay (`NLESourceSubtitleOverlay`). No decode, no I/O, no seconds — pure
/// integer frame arithmetic over arrays already resident in memory.
///
/// The intersection rule is the one `NLESubtitleClipSync` already established:
/// a caption is anchored to the *words* it covers, i.e. a source-frame range, so
/// its timeline position is the intersection of that range with each clip's
/// source range, offset onto the clip's timeline position. Three owner-visible
/// behaviours fall directly out of it:
/// - **트림**: a straddling caption shortens to the clip edge; a fully-trimmed-out
///   caption disappears without being deleted from the raw layer.
/// - **늘림**: extending a clip back into media the timeline never showed brings
///   that media's raw caption back into view, because it was never destroyed.
/// - **이동/재정렬**: a clip carries its captions with it; nothing holds an
///   absolute timeline position.
///
/// Frame contract: all mapping is integer. When source and timeline share a
/// frame rate — the single-video-track norm — the map is a pure integer offset.
/// When they differ, the map is exact rational `Int64` arithmetic over
/// `FrameTimeQuantizer.rate(for:)`, never a seconds round trip. Seconds are
/// produced exactly once, by `subtitleSegments(for:)`, at the presentation edge.
nonisolated enum NLESourceSubtitleProjection {
    /// One caption placed on the timeline, with the source slice it came from.
    nonisolated struct ProjectedSubtitle: Equatable, Sendable {
        /// Stable presentation identity (see `projectedID(sourceEntryID:ordinal:)`).
        let id: UUID
        /// The raw/overlay caption this was derived from.
        let sourceEntryID: UUID
        let sourceKey: String
        /// Clips this caption is visible through, timeline-ordered. More than one
        /// only when contiguous placements were coalesced across a cut.
        let clipIDs: [String]
        /// The visible slice in SOURCE frames — the write-back anchor for edits.
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        /// The visible slice in TIMELINE frames, half-open.
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let text: String
        let speaker: String?
        let speakerLineAssignments: [String?]?
        let speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]?
        /// The recognizer label carried through from the source entry, emitted
        /// as `SubtitleSegment.source` at the presentation edge.
        let recognitionSource: String?
        let provenance: NLESourceSubtitleProvenance

        init(
            id: UUID,
            sourceEntryID: UUID,
            sourceKey: String,
            clipIDs: [String],
            sourceStartFrame: Int,
            sourceEndFrame: Int,
            timelineStartFrame: Int,
            timelineEndFrame: Int,
            text: String,
            speaker: String?,
            speakerLineAssignments: [String?]?,
            speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]? = nil,
            recognitionSource: String?,
            provenance: NLESourceSubtitleProvenance
        ) {
            self.id = id
            self.sourceEntryID = sourceEntryID
            self.sourceKey = sourceKey
            self.clipIDs = clipIDs
            self.sourceStartFrame = sourceStartFrame
            self.sourceEndFrame = sourceEndFrame
            self.timelineStartFrame = timelineStartFrame
            self.timelineEndFrame = timelineEndFrame
            self.text = text
            self.speaker = speaker
            self.speakerLineAssignments = speakerLineAssignments
            self.speakerAvatarLinePerformances = speakerAvatarLinePerformances
            self.recognitionSource = recognitionSource
            self.provenance = provenance
        }

        var timelineFrameRange: Range<Int> { timelineStartFrame..<timelineEndFrame }
        var sourceFrameRange: Range<Int> { sourceStartFrame..<sourceEndFrame }

        func updatingText(
            _ text: String,
            speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]?
        ) -> ProjectedSubtitle {
            ProjectedSubtitle(
                id: id,
                sourceEntryID: sourceEntryID,
                sourceKey: sourceKey,
                clipIDs: clipIDs,
                sourceStartFrame: sourceStartFrame,
                sourceEndFrame: sourceEndFrame,
                timelineStartFrame: timelineStartFrame,
                timelineEndFrame: timelineEndFrame,
                text: text,
                speaker: speaker,
                speakerLineAssignments: speakerLineAssignments,
                speakerAvatarLinePerformances: speakerAvatarLinePerformances,
                recognitionSource: recognitionSource,
                provenance: provenance == .inserted ? .inserted : .revised
            )
        }
    }

    /// What automatic recognition still owes for one source.
    ///
    /// Implements the owner's "소스 전체 + 백그라운드" decision: `visibleRanges`
    /// is what the current cut actually shows and has not been transcribed —
    /// recognize this first so the editor fills in where the user is looking.
    /// `remainderRanges` is the rest of the source, transcribed afterwards in the
    /// background so a later extend/re-trim already has its captions.
    nonisolated struct PendingRecognition: Equatable, Sendable {
        let sourceKey: String
        let sourceFPS: Double
        let mediaFrameCount: Int
        let visibleRanges: [Range<Int>]
        let remainderRanges: [Range<Int>]

        var isEmpty: Bool { visibleRanges.isEmpty && remainderRanges.isEmpty }

        var visibleFrameCount: Int { visibleRanges.reduce(0) { $0 + $1.count } }

        var remainderFrameCount: Int { remainderRanges.reduce(0) { $0 + $1.count } }
    }

    nonisolated struct Projection: Equatable, Sendable {
        /// Timeline-ordered, non-empty spans.
        let subtitles: [ProjectedSubtitle]
        let timelineFPS: Double
        let timelineEndFrame: Int
        /// Sources referenced by the timeline, in first-use order.
        let sourceKeys: [String]
        /// Recognition backlog per source, in `sourceKeys` order.
        let pendingRecognition: [PendingRecognition]

        func replacingSubtitle(
            at index: Int,
            with updated: ProjectedSubtitle
        ) -> Projection {
            var nextSubtitles = subtitles
            nextSubtitles[index] = updated
            return Projection(
                subtitles: nextSubtitles,
                timelineFPS: timelineFPS,
                timelineEndFrame: timelineEndFrame,
                sourceKeys: sourceKeys,
                pendingRecognition: pendingRecognition
            )
        }
    }

    nonisolated enum Outcome: Equatable, Sendable {
        case projected(Projection)
        case unavailable(reason: String)
    }

    // MARK: - Frame mapping

    /// Maps a SOURCE frame to its TIMELINE frame through one clip.
    ///
    /// Equal rates take the integer-offset path, which is exact by construction.
    /// Mixed rates use rational `Int64` arithmetic with round-half-up, matching
    /// `FrameTimeQuantizer`'s `.nearest` rule, so a 30 fps source on a 60 fps
    /// timeline lands on a deterministic frame instead of drifting through a
    /// `Double` seconds hop.
    static func timelineFrame(
        forSourceFrame sourceFrame: Int,
        clip: AISSProjectMappedClip,
        timelineRate: FrameTimeRate
    ) -> Int {
        let sourceRate = FrameTimeQuantizer.rate(for: clip.fps)
        let sourceOffset = sourceFrame - clip.sourceStartFrame
        guard sourceRate != timelineRate else {
            return clip.timelineStartFrame + sourceOffset
        }
        let numerator = Int64(sourceOffset)
            * Int64(timelineRate.numerator)
            * Int64(sourceRate.denominator)
        let denominator = Int64(timelineRate.denominator) * Int64(sourceRate.numerator)
        guard denominator > 0 else {
            return clip.timelineStartFrame + sourceOffset
        }
        return clip.timelineStartFrame + Int(roundedHalfUp(numerator: numerator, denominator: denominator))
    }

    private static func roundedHalfUp(numerator: Int64, denominator: Int64) -> Int64 {
        guard denominator != 0 else { return 0 }
        let negative = (numerator < 0) != (denominator < 0)
        let absoluteNumerator = numerator.magnitude
        let absoluteDenominator = denominator.magnitude
        let quotient = absoluteNumerator / absoluteDenominator
        let remainder = absoluteNumerator % absoluteDenominator
        let threshold = (absoluteDenominator / 2) + (absoluteDenominator % 2)
        let rounded = quotient + (remainder >= threshold ? 1 : 0)
        let clamped = Int64(clamping: rounded)
        return negative ? -clamped : clamped
    }

    /// Deterministic presentation identity for a projected caption.
    ///
    /// Ordinal 0 — the first placement of a caption in timeline order — reuses
    /// the raw entry's own UUID, so an unsplit caption keeps one identity for its
    /// whole life. Later placements (a caption cut in two by a clip boundary)
    /// derive a stable UUID from the entry id and the ordinal, so selection,
    /// focus and undo survive re-projection: moving a clip changes frames, not
    /// ordinals, and therefore changes no identity at all.
    static func projectedID(sourceEntryID: UUID, ordinal: Int) -> UUID {
        guard ordinal > 0 else { return sourceEntryID }
        var hasher = SHA256()
        hasher.update(data: Data(sourceEntryID.uuidString.utf8))
        hasher.update(data: Data("|placement|\(ordinal)".utf8))
        var bytes = Array(hasher.finalize().prefix(16))
        // RFC 4122 version 5 / variant bits, so the value is a well-formed UUID.
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    // MARK: - Projection

    /// Composes the timeline caption track from raw source captions, the user's
    /// revision overlay and the clip in/out list.
    ///
    /// Fail-closed like the waveform assembly: an unprovable topology returns
    /// `.unavailable` with a reason rather than a plausible-looking track. A
    /// source with **no** domain yet is not a failure — it contributes no
    /// captions and its whole visible range is reported in `pendingRecognition`,
    /// which is the normal state right after a project is created.
    static func project(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        sourceKeyByClipID: [String: String],
        domains: [String: NLESourceSubtitleDomain],
        overlays: [String: NLESourceSubtitleOverlay] = [:],
        coalescesContiguousPlacements: Bool = true
    ) -> Outcome {
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        guard normalizedTimelineFPS > 0 else {
            return .unavailable(reason: "invalid_timeline_fps")
        }
        let timelineRate = FrameTimeQuantizer.rate(for: normalizedTimelineFPS)

        let videoClips = clips
            .filter { $0.isVideoTimelineClip && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard !videoClips.isEmpty else {
            return .unavailable(reason: "no_video_clips")
        }
        let trackKeys = Set(
            videoClips.map { "\($0.timelineTrackType)|\($0.timelineTrackOrder)|\($0.timelineTrackID)" }
        )
        guard trackKeys.count == 1 else {
            return .unavailable(reason: "multi_track_timeline")
        }

        var previousTimelineEnd = 0
        for clip in videoClips {
            guard let key = sourceKeyByClipID[clip.id], !key.isEmpty else {
                return .unavailable(reason: "source_identity_missing")
            }
            guard clip.sourceEndFrame > clip.sourceStartFrame else {
                return .unavailable(reason: "empty_source_range")
            }
            guard clip.timelineStartFrame >= previousTimelineEnd else {
                return .unavailable(reason: "overlapping_clips")
            }
            previousTimelineEnd = clip.timelineEndFrame
            // A retimed clip resamples its media; a caption sliced onto it would
            // be placed at the wrong words. Allow one timeline frame of
            // bookkeeping difference and reject anything beyond it, exactly like
            // the waveform run planner.
            let projectedSpan = timelineFrame(
                forSourceFrame: clip.sourceEndFrame,
                clip: clip,
                timelineRate: timelineRate
            ) - clip.timelineStartFrame
            let timelineSpan = clip.timelineEndFrame - clip.timelineStartFrame
            guard abs(projectedSpan - timelineSpan) <= 1 else {
                return .unavailable(reason: "time_scaled_clip")
            }
        }

        var sourceKeys: [String] = []
        var clipsBySourceKey: [String: [AISSProjectMappedClip]] = [:]
        for clip in videoClips {
            guard let key = sourceKeyByClipID[clip.id] else { continue }
            if clipsBySourceKey[key] == nil {
                sourceKeys.append(key)
            }
            clipsBySourceKey[key, default: []].append(clip)
        }

        var placements: [ProjectedSubtitle] = []
        var pending: [PendingRecognition] = []
        for key in sourceKeys {
            let sourceClips = clipsBySourceKey[key] ?? []
            let domain = domains[key]
            let overlay = overlays[key] ?? .empty
            let resolved = NLESourceSubtitleResolver.resolve(domain: domain, overlay: overlay)
            let index = ResolvedIndex(resolved)

            var ordinalByEntryID: [UUID: Int] = [:]
            for clip in sourceClips {
                let clipSourceRange = clip.sourceStartFrame..<clip.sourceEndFrame
                for candidate in index.entries(overlapping: clipSourceRange) {
                    guard let visible = candidate.entry.clamped(to: clipSourceRange) else { continue }
                    let rawStart = timelineFrame(
                        forSourceFrame: visible.startFrame,
                        clip: clip,
                        timelineRate: timelineRate
                    )
                    let rawEnd = timelineFrame(
                        forSourceFrame: visible.endFrame,
                        clip: clip,
                        timelineRate: timelineRate
                    )
                    let start = min(max(rawStart, clip.timelineStartFrame), clip.timelineEndFrame - 1)
                    let end = min(max(rawEnd, start + 1), clip.timelineEndFrame)
                    guard end > start else { continue }
                    let ordinal = ordinalByEntryID[visible.id, default: 0]
                    ordinalByEntryID[visible.id] = ordinal + 1
                    placements.append(
                        ProjectedSubtitle(
                            id: projectedID(sourceEntryID: visible.id, ordinal: ordinal),
                            sourceEntryID: visible.id,
                            sourceKey: key,
                            clipIDs: [clip.id],
                            sourceStartFrame: visible.startFrame,
                            sourceEndFrame: visible.endFrame,
                            timelineStartFrame: start,
                            timelineEndFrame: end,
                            text: visible.text,
                            speaker: visible.speaker,
                            speakerLineAssignments: visible.speakerLineAssignments,
                            speakerAvatarLinePerformances: visible.speakerAvatarLinePerformances,
                            recognitionSource: visible.recognitionSource,
                            provenance: candidate.provenance
                        )
                    )
                }
            }

            pending.append(
                pendingRecognition(
                    sourceKey: key,
                    clips: sourceClips,
                    domain: domain
                )
            )
        }

        placements.sort(by: placementOrder)
        let composed = coalescesContiguousPlacements ? coalesced(placements) : placements
        let timelineEndFrame = videoClips.map(\.timelineEndFrame).max() ?? 0
        return .projected(
            Projection(
                subtitles: composed,
                timelineFPS: normalizedTimelineFPS,
                timelineEndFrame: timelineEndFrame,
                sourceKeys: sourceKeys,
                pendingRecognition: pending
            )
        )
    }

    /// Timeline order: (start, end, sourceEntryID) — total and deterministic.
    static let placementOrder: (ProjectedSubtitle, ProjectedSubtitle) -> Bool = { lhs, rhs in
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.timelineEndFrame != rhs.timelineEndFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.sourceEntryID.uuidString < rhs.sourceEntryID.uuidString
    }

    /// Rejoins one caption that a cut split across two clips which are still
    /// contiguous in BOTH domains — the same coalescing rule
    /// `NLEMultisourceCompositionBuilder.audioRuns` applies to audio, so the
    /// caption lane and the waveform lane agree about where a seam is invisible.
    /// A real cut (source discontinuity) leaves the two pieces separate.
    ///
    /// Grouped by caption rather than by array adjacency: another caption may
    /// legitimately start on the exact frame where a split piece resumes, and
    /// adjacency alone would then miss the join.
    static func coalesced(_ placements: [ProjectedSubtitle]) -> [ProjectedSubtitle] {
        var groupOrder: [String] = []
        var groups: [String: [ProjectedSubtitle]] = [:]
        for placement in placements {
            let key = "\(placement.sourceKey)|\(placement.sourceEntryID.uuidString)"
            if groups[key] == nil {
                groupOrder.append(key)
            }
            groups[key, default: []].append(placement)
        }
        var result: [ProjectedSubtitle] = []
        result.reserveCapacity(placements.count)
        for key in groupOrder {
            let group = (groups[key] ?? []).sorted { $0.timelineStartFrame < $1.timelineStartFrame }
            for placement in group {
                guard let previous = result.last,
                      previous.sourceEntryID == placement.sourceEntryID,
                      previous.sourceKey == placement.sourceKey,
                      previous.timelineEndFrame == placement.timelineStartFrame,
                      previous.sourceEndFrame == placement.sourceStartFrame else {
                    result.append(placement)
                    continue
                }
                result[result.count - 1] = ProjectedSubtitle(
                    id: previous.id,
                    sourceEntryID: previous.sourceEntryID,
                    sourceKey: previous.sourceKey,
                    clipIDs: previous.clipIDs + placement.clipIDs,
                    sourceStartFrame: previous.sourceStartFrame,
                    sourceEndFrame: placement.sourceEndFrame,
                    timelineStartFrame: previous.timelineStartFrame,
                    timelineEndFrame: placement.timelineEndFrame,
                    text: previous.text,
                    speaker: previous.speaker,
                    speakerLineAssignments: previous.speakerLineAssignments,
                    speakerAvatarLinePerformances: previous.speakerAvatarLinePerformances,
                    recognitionSource: previous.recognitionSource,
                    provenance: previous.provenance
                )
            }
        }
        return result.sorted(by: placementOrder)
    }

    /// Visible-first recognition backlog for one source.
    static func pendingRecognition(
        sourceKey: String,
        clips: [AISSProjectMappedClip],
        domain: NLESourceSubtitleDomain?
    ) -> PendingRecognition {
        let mediaFrameCount = max(
            domain?.mediaFrameCount ?? 0,
            clips.map(\.sourceMediaFrameCount).max() ?? 0
        )
        let sourceFPS = FrameClockSync.normalizeFPS(domain?.fps ?? clips.first?.fps ?? FrameClockSync.defaultFPS)
        guard mediaFrameCount > 0 else {
            return PendingRecognition(
                sourceKey: sourceKey,
                sourceFPS: sourceFPS,
                mediaFrameCount: 0,
                visibleRanges: [],
                remainderRanges: []
            )
        }
        let visible = NLESourceSubtitleDomain.merged(
            clips.map { min($0.sourceStartFrame, mediaFrameCount)..<min($0.sourceEndFrame, mediaFrameCount) },
            limit: mediaFrameCount
        )
        let recognized = domain?.recognizedRanges ?? []
        let visiblePending = NLESourceSubtitleDomain.subtracting(visible, recognized)
        let remainderPending = NLESourceSubtitleDomain.subtracting(
            NLESourceSubtitleDomain.subtracting([0..<mediaFrameCount], visible),
            recognized
        )
        return PendingRecognition(
            sourceKey: sourceKey,
            sourceFPS: sourceFPS,
            mediaFrameCount: mediaFrameCount,
            visibleRanges: visiblePending,
            remainderRanges: remainderPending
        )
    }

    // MARK: - Presentation bridge

    /// Converts the projection into the editor's presentation model.
    ///
    /// This is the ONLY place frames become seconds, and it is one multiply per
    /// boundary from the exact rational timeline rate — no accumulation, no
    /// round trip. `index` is the 1-based timeline position the existing UI
    /// expects.
    static func subtitleSegments(for projection: Projection) -> [SubtitleSegment] {
        let rate = FrameTimeQuantizer.rate(for: projection.timelineFPS)
        return projection.subtitles.enumerated().map { offset, subtitle in
            SubtitleSegment(
                id: subtitle.id,
                index: offset + 1,
                start: FrameTimeQuantizer.time(for: subtitle.timelineStartFrame, rate: rate),
                end: FrameTimeQuantizer.time(for: subtitle.timelineEndFrame, rate: rate),
                text: subtitle.text,
                speaker: subtitle.speaker,
                speakerLineAssignments: subtitle.speakerLineAssignments,
                speakerAvatarLinePerformances: subtitle.speakerAvatarLinePerformances,
                isGap: false,
                // The recognizer label from source truth. Hardcoding `nil` here
                // is what erased every recognition's engine label on the first
                // reprojection after Auto Caption (664 Apple lane:
                // apple_source_subtitle_count=0 over 4 real recognized rows).
                source: subtitle.recognitionSource
            )
        }
    }

    // MARK: - Resolved entry index

    /// Sorted-array + prefix-max overlap index over one source's resolved
    /// captions — the same structure `FrameClockSegmentIndex` uses, so a project
    /// with 1,000 captions and 300 clips answers every clip in
    /// `O(log n + hits)` instead of rescanning the document per clip.
    nonisolated struct ResolvedIndex: Equatable, Sendable {
        private let entries: [NLEResolvedSourceSubtitle]
        private let prefixMaxEndFrame: [Int]

        init(_ resolved: [NLEResolvedSourceSubtitle]) {
            let sorted = resolved.sorted { NLESourceSubtitleEntry.entryOrder($0.entry, $1.entry) }
            var prefix: [Int] = []
            prefix.reserveCapacity(sorted.count)
            var maxEnd = Int.min
            for entry in sorted {
                maxEnd = max(maxEnd, entry.endFrame)
                prefix.append(maxEnd)
            }
            entries = sorted
            prefixMaxEndFrame = prefix
        }

        var isEmpty: Bool { entries.isEmpty }

        var count: Int { entries.count }

        /// Every resolved caption overlapping `range`, in canonical order.
        func entries(overlapping range: Range<Int>) -> [NLEResolvedSourceSubtitle] {
            guard !entries.isEmpty, !range.isEmpty else { return [] }
            var index = firstIndex(withStartFrameAtOrAfter: range.upperBound) - 1
            var hits: [NLEResolvedSourceSubtitle] = []
            while index >= 0 {
                if prefixMaxEndFrame[index] <= range.lowerBound { break }
                let entry = entries[index]
                if entry.endFrame > range.lowerBound {
                    hits.append(entry)
                }
                index -= 1
            }
            return Array(hits.reversed())
        }

        private func firstIndex(withStartFrameAtOrAfter frame: Int) -> Int {
            var low = 0
            var high = entries.count
            while low < high {
                let mid = (low + high) >> 1
                if entries[mid].startFrame < frame {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            return low
        }
    }
}
