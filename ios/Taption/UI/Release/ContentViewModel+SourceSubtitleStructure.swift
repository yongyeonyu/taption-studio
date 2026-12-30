import Foundation

// MARK: - Source subtitle structure (소스 도메인 자막 2단계: 표시 전환 + 편집 write-back)
//
// Owner decision (2026-07-25): under the new structure real captions project
// from raw source captions + the user's revision overlay + the clip in/out
// list. Explicit silence rows are presentation state, not source-caption truth:
// direct silence editing keeps them beside the projection in `subtitles`, and
// the timeline-frame sidecar persists them for a save/reopen. Every real-caption
// edit is translated into source-frame overlay revisions through
// `NLESourceSubtitleStore.updateOverlay`, and clip edits change captions through
// re-projection while retaining explicit silence. Legacy projects take none of
// these paths: every hook is behind `usesSourceSubtitleStructure`, which is
// `false` unless the new-structure marker (stubbed until phase-2A lands the
// manifest field) says otherwise.
extension ContentViewModel {
    /// Single gate for the new structure: the runtime flag the phase-2A marker
    /// work sets from `AISSProjectSourceSubtitleStructureMarker` (a create-time
    /// fact of the project bundle; every legacy project fails closed to false).
    var usesSourceSubtitleStructure: Bool {
        projectSourceSubtitleStructureEnabled
    }

    /// The timeline frame grid the projection maps onto: the NLE primary rate
    /// when a clip list exists, otherwise the direct source's own rate.
    var sourceSubtitleTimelineFPS: Double {
        let hasVideoClips = nleTimelineClips.contains(where: \.isVideoTimelineClip)
        return FrameClockSync.normalizeFPS(
            hasVideoClips ? nleTimelinePrimaryFPS : videoState.normalizedFPS
        )
    }

    static let sourceSubtitleDirectClipID = "source_subtitle_direct"

    /// The clip topology the projection composes over. A project that has not
    /// cut yet has no NLE clips, so the whole media is represented as one
    /// synthetic full-span clip — the caption twin of the waveform layer's
    /// direct single-source case.
    func sourceSubtitleProjectionClips() -> [AISSProjectMappedClip] {
        if nleTimelineClips.contains(where: \.isVideoTimelineClip) {
            return nleTimelineClips
        }
        let totalFrames = videoState.totalFrames
        guard totalFrames > 0 else { return [] }
        let fps = videoState.normalizedFPS
        return [
            AISSProjectMappedClip(
                id: Self.sourceSubtitleDirectClipID,
                order: 0,
                kind: .video,
                sourceURL: selectedVideoURL,
                displayName: videoState.sourceName,
                timelineStartFrame: 0,
                timelineEndFrame: totalFrames,
                timelineStart: 0,
                timelineEnd: FrameClockSync.time(for: totalFrames, fps: fps),
                sourceFrameCount: totalFrames,
                sourceDuration: FrameClockSync.time(for: totalFrames, fps: fps),
                sourceStartFrame: 0,
                sourceEndFrame: totalFrames,
                sourceMediaFrameCount: totalFrames,
                fps: fps,
                sourceSize: videoState.resolution == .zero ? nil : videoState.resolution
            )
        ]
    }

    /// Canonical media identity per clip, shared with the waveform source peak
    /// store so one media identity addresses one waveform domain and one
    /// caption domain. The synthetic direct clip resolves through the selected
    /// video, exactly like the waveform direct-source path.
    func sourceSubtitleKeyByClipID(for clips: [AISSProjectMappedClip]) -> [String: String] {
        if let override = sourceSubtitleKeyByClipIDOverride {
            return override
        }
        var keys = nleWaveformSourceKeyByClipID(for: clips).mapValues {
            resolvedSourceSubtitleKey($0)
        }
        if keys[Self.sourceSubtitleDirectClipID] == nil,
           clips.contains(where: { $0.id == Self.sourceSubtitleDirectClipID }),
           let directKey = nleWaveformSourceKeyForSelectedVideo() {
            keys[Self.sourceSubtitleDirectClipID] = resolvedSourceSubtitleKey(directKey)
        }
        return keys
    }

    func resolvedSourceSubtitleKey(_ key: String) -> String {
        AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(
            key, among: Set(nleSourceSubtitleStore.domains.keys)
        ) ?? key
    }

    // MARK: - Projection (표시 전환)

    /// Re-derives the real captions in the displayed lane from source truth.
    /// This is the ONE place the new structure produces real-caption rows;
    /// explicit silence rows are retained from presentation state. The downstream
    /// (`FrameClockSegmentIndex`, `TimelineCache`, editor rows, SRT/FCPXML
    /// export) consumes the same `[SubtitleSegment]` shape it always has.
    ///
    /// Fail-safe rules:
    /// - legacy projects (`gate off`) never enter;
    /// - an unprovable topology keeps the current array and logs the reason;
    /// - a store with no content at all for the timeline's sources refuses to
    ///   wipe a non-empty document (project open before the domains hydrate).
    @discardableResult
    func reprojectSourceSubtitles(
        reason: String,
        preservingGapSegments explicitGapSegments: [SubtitleSegment]? = nil
    ) -> Bool {
        guard usesSourceSubtitleStructure else { return false }
        let clips = sourceSubtitleProjectionClips()
        guard !clips.isEmpty else {
            logSourceSubtitleProjectionSkipped(reason: reason, detail: "no_clips")
            return false
        }
        let keyByClipID = sourceSubtitleKeyByClipID(for: clips)
        let outcome = NLESourceSubtitleProjection.project(
            clips: clips,
            timelineFPS: sourceSubtitleTimelineFPS,
            sourceKeyByClipID: keyByClipID,
            domains: nleSourceSubtitleStore.domains,
            overlays: nleSourceSubtitleStore.overlays
        )
        guard case .projected(let projection) = outcome else {
            if case .unavailable(let unavailableReason) = outcome {
                logSourceSubtitleProjectionSkipped(reason: reason, detail: unavailableReason)
            }
            return false
        }
        let hasSourceContent = projection.sourceKeys.contains { key in
            nleSourceSubtitleStore.domains[key] != nil
                || !(nleSourceSubtitleStore.overlays[key]?.isEmpty ?? true)
        }
        guard hasSourceContent || subtitles.filter({ !$0.isGap }).isEmpty else {
            // Undo or project hydration can restore timeline-only captions.
            // An older projection must not keep those rows on the write-back path.
            clearSourceSubtitleProjectionState()
            logSourceSubtitleProjectionSkipped(reason: reason, detail: "no_source_content")
            return false
        }
        // Projection owns timeline order and frame-exact timing, but an edit
        // must not renumber every untouched caption. Besides rewriting project
        // metadata, that old normalization widened a two-row reorder into a
        // 1,290-row cache invalidation on the physical iPad. Existing IDs keep
        // their persistent indexes; brand-new source rows receive the next
        // monotonic values. Exporters derive contiguous cue numbers from array
        // order at write time.
        let persistedGaps = explicitGapSegments ?? subtitles.filter(\.isGap)
        let ordered = preservingSubtitlePersistentIndices(
            NLESourceSubtitleProjection.subtitleSegments(for: projection)
                + persistedGaps,
            basedOn: subtitles
        )
        let projected = clipLinks.pins.isEmpty ? ordered : clipLinks.applyingPins(ordered, in: clipLinkLayout)
        if subtitles != projected {
            subtitles = projected
        }
        installAuthoritativeSourceSubtitleProjection(projection)
        logAutomation(
            "source_subtitle_projection_applied",
            fields: [
                "reason": .string(reason),
                "subtitle_count": .int(projected.count),
                "source_count": .int(projection.sourceKeys.count),
                "timeline_end_frame": .int(projection.timelineEndFrame),
                "status": .string("ok")
            ]
        )
        return true
    }

    func clearSourceSubtitleProjectionState() {
        latestSourceSubtitleProjection = nil
        sourceSubtitleProjectionAuthoritativeRevision = nil
        sourceSubtitleProjectionIndexByID = [:]
        sourceSubtitleProjectionCountBySourceEntryID = [:]
    }

    func installAuthoritativeSourceSubtitleProjection(
        _ projection: NLESourceSubtitleProjection.Projection
    ) {
        var indexByID: [UUID: Int] = [:]
        var countBySourceEntryID: [UUID: Int] = [:]
        indexByID.reserveCapacity(projection.subtitles.count)
        countBySourceEntryID.reserveCapacity(projection.subtitles.count)
        for (index, placement) in projection.subtitles.enumerated() {
            indexByID[placement.id] = index
            countBySourceEntryID[placement.sourceEntryID, default: 0] += 1
        }
        latestSourceSubtitleProjection = projection
        sourceSubtitleProjectionIndexByID = indexByID
        sourceSubtitleProjectionCountBySourceEntryID = countBySourceEntryID
        sourceSubtitleProjectionAuthoritativeRevision = subtitleSourceRevision
    }

    /// `O(1)` + `O(log R)` write-back for a single-row text edit when the
    /// resident projection is authoritative at `preEditSubtitleSourceRevision`
    /// and the edited `sourceEntryID` has exactly one projected placement.
    /// Returns `nil` to fail open to the full write-back path for any other case.
    func applySingleRowTextEditSourceSubtitleWriteBackIfPossible(
        previousRow: SubtitleSegment,
        updatedRow: SubtitleSegment,
        preEditSubtitleSourceRevision: Int
    ) -> SourceSubtitleWriteBackResult? {
        guard usesSourceSubtitleStructure,
              let projection = latestSourceSubtitleProjection,
              sourceSubtitleProjectionAuthoritativeRevision == preEditSubtitleSourceRevision,
              !previousRow.isGap,
              !updatedRow.isGap,
              previousRow.id == updatedRow.id,
              previousRow.start == updatedRow.start,
              previousRow.end == updatedRow.end,
              previousRow.speaker == updatedRow.speaker,
              previousRow.speakerLineAssignments == updatedRow.speakerLineAssignments,
              previousRow.source == updatedRow.source,
              let projIdx = sourceSubtitleProjectionIndexByID[previousRow.id],
              projection.subtitles.indices.contains(projIdx) else {
            return nil
        }
        let placement = projection.subtitles[projIdx]
        guard placement.id == previousRow.id,
              sourceSubtitleProjectionCountBySourceEntryID[placement.sourceEntryID] == 1,
              placement.text == previousRow.text,
              placement.speaker == previousRow.speaker else {
            return nil
        }

        let key = placement.sourceKey
        let beforeOverlays = normalizedSourceSubtitleOverlays
        let entry = nleSourceSubtitleStore.resolvedEntry(
            for: key,
            entryID: placement.sourceEntryID
        ) ?? NLESourceSubtitleEntry(
            id: placement.sourceEntryID,
            startFrame: placement.sourceStartFrame,
            endFrame: placement.sourceEndFrame,
            text: placement.text,
            speaker: placement.speaker,
            speakerLineAssignments: placement.speakerLineAssignments,
            speakerAvatarLinePerformances: placement.speakerAvatarLinePerformances,
            origin: .userInserted,
            recognitionSource: placement.recognitionSource
        )
        let revised = NLESourceSubtitleEntry(
            id: entry.id,
            startFrame: entry.startFrame,
            endFrame: entry.endFrame,
            text: updatedRow.text,
            speaker: updatedRow.speaker,
            speakerLineAssignments: updatedRow.speakerLineAssignments,
            speakerAvatarLinePerformances: updatedRow.speakerAvatarLinePerformances,
            origin: entry.origin,
            recognitionSource: entry.recognitionSource
        )
        var afterOverlays = beforeOverlays
        if revised != entry {
            let changed = nleSourceSubtitleStore.updateOverlayEntryInPlace(
                for: key,
                revisedEntry: revised
            )
            if changed {
                let updatedOverlay = nleSourceSubtitleStore.overlay(for: key)
                if updatedOverlay.isEmpty {
                    afterOverlays.removeValue(forKey: key)
                } else {
                    afterOverlays[key] = updatedOverlay
                }
            }
        }
        let updatedPlacement = placement.updatingText(
            updatedRow.text,
            speakerAvatarLinePerformances: updatedRow.speakerAvatarLinePerformances
        )
        latestSourceSubtitleProjection = projection.replacingSubtitle(
            at: projIdx,
            with: updatedPlacement
        )
        sourceSubtitleProjectionAuthoritativeRevision = subtitleSourceRevision
        let overlayCommit = beforeOverlays != afterOverlays
            ? SourceSubtitleOverlayCommit(
                beforeOverlays: beforeOverlays,
                afterOverlays: afterOverlays
            )
            : nil
        return SourceSubtitleWriteBackResult(
            overlayCommit: overlayCommit,
            projectionApplied: true
        )
    }

    private func logSourceSubtitleProjectionSkipped(reason: String, detail: String) {
        logAutomation(
            "source_subtitle_projection_skipped",
            fields: [
                "reason": .string(reason),
                "detail": .string(detail),
                "status": .string("skipped")
            ]
        )
    }

    // MARK: - Frame mapping (timeline → source)

    /// Exact inverse of `NLESourceSubtitleProjection.timelineFrame`: equal rates
    /// are a pure integer offset; mixed rates are rational `Int64` arithmetic
    /// with round-half-up. Seconds never appear.
    nonisolated static func sourceFrame(
        forTimelineFrame timelineFrame: Int,
        clip: AISSProjectMappedClip,
        timelineRate: FrameTimeRate
    ) -> Int {
        let sourceRate = FrameTimeQuantizer.rate(for: clip.fps)
        let timelineOffset = timelineFrame - clip.timelineStartFrame
        guard sourceRate != timelineRate else {
            return clip.sourceStartFrame + timelineOffset
        }
        let numerator = Int64(timelineOffset)
            * Int64(sourceRate.numerator)
            * Int64(timelineRate.denominator)
        let denominator = Int64(sourceRate.denominator) * Int64(timelineRate.numerator)
        guard denominator > 0 else {
            return clip.sourceStartFrame + timelineOffset
        }
        return clip.sourceStartFrame
            + Int(Self.sourceSubtitleRoundedHalfUp(numerator: numerator, denominator: denominator))
    }

    private nonisolated static func sourceSubtitleRoundedHalfUp(
        numerator: Int64,
        denominator: Int64
    ) -> Int64 {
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

    /// One timeline frame anchored into source space through the clip that
    /// shows it. `isEndBoundary` selects the half-open convention: a caption
    /// end equal to a clip's end frame still belongs to that clip.
    func sourceSubtitleAnchor(
        forTimelineFrame frame: Int,
        isEndBoundary: Bool,
        clips: [AISSProjectMappedClip],
        keyByClipID: [String: String],
        timelineRate: FrameTimeRate
    ) -> (key: String, frame: Int)? {
        let probeFrame = isEndBoundary ? frame - 1 : frame
        let containing = clips.first { clip in
            clip.isVideoTimelineClip
                && clip.timelineStartFrame <= probeFrame
                && probeFrame < clip.timelineEndFrame
        }
        guard let clip = containing, let key = keyByClipID[clip.id] else { return nil }
        return (
            key,
            Self.sourceFrame(forTimelineFrame: frame, clip: clip, timelineRate: timelineRate)
        )
    }

    /// A whole timeline range anchored into ONE source range. Falls back to the
    /// starting clip's visible portion when the range straddles clips of
    /// different sources, and returns nil only when no clip shows the range at
    /// all (a caption sitting in a timeline gap has no source anchor).
    func sourceSubtitleSpan(
        forTimelineStartFrame startFrame: Int,
        endFrame: Int,
        clips: [AISSProjectMappedClip],
        keyByClipID: [String: String],
        timelineRate: FrameTimeRate
    ) -> (key: String, range: Range<Int>)? {
        let videoClips = clips
            .filter { $0.isVideoTimelineClip && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard endFrame > startFrame else { return nil }
        // The clip owning the start: the one containing it, else the first clip
        // that begins inside the range (start sits in a gap before a clip).
        let startClip = videoClips.first {
            $0.timelineStartFrame <= startFrame && startFrame < $0.timelineEndFrame
        } ?? videoClips.first {
            startFrame < $0.timelineStartFrame && $0.timelineStartFrame < endFrame
        }
        guard let startClip, let startKey = keyByClipID[startClip.id] else { return nil }
        let clampedStart = max(startFrame, startClip.timelineStartFrame)
        let endClip = videoClips.last {
            $0.timelineStartFrame < endFrame && endFrame <= $0.timelineEndFrame
        }
        let sourceStart = Self.sourceFrame(
            forTimelineFrame: clampedStart,
            clip: startClip,
            timelineRate: timelineRate
        )
        if let endClip,
           keyByClipID[endClip.id] == startKey {
            let sourceEnd = Self.sourceFrame(
                forTimelineFrame: endFrame,
                clip: endClip,
                timelineRate: timelineRate
            )
            if sourceEnd > sourceStart {
                return (startKey, sourceStart..<sourceEnd)
            }
        }
        // Straddles a source change (or a trailing gap): clamp to the start
        // clip's own visible portion.
        let clampedEnd = min(endFrame, startClip.timelineEndFrame)
        let sourceEnd = Self.sourceFrame(
            forTimelineFrame: clampedEnd,
            clip: startClip,
            timelineRate: timelineRate
        )
        guard sourceEnd > sourceStart else { return nil }
        return (startKey, sourceStart..<sourceEnd)
    }

    // MARK: - Edit write-back (편집 → 오버레이 리비전)

    struct SourceSubtitleOverlayCommit {
        let beforeOverlays: [String: NLESourceSubtitleOverlay]
        let afterOverlays: [String: NLESourceSubtitleOverlay]
    }

    struct SourceSubtitleWriteBackResult {
        let overlayCommit: SourceSubtitleOverlayCommit?
        let projectionApplied: Bool
    }

    /// Overlay table snapshot with empty overlays dropped. The store keeps an
    /// empty overlay object under a key after an undo cleared its revisions;
    /// history snapshots and their equality checks must not distinguish that
    /// from a key that never existed, or undo comparisons and change detection
    /// would see phantom diffs.
    var normalizedSourceSubtitleOverlays: [String: NLESourceSubtitleOverlay] {
        nleSourceSubtitleStore.overlays.filter { !$0.value.isEmpty }
    }

    /// Translates one committed timeline edit (`before` → current `subtitles`)
    /// into source-frame overlay revisions, applies them through the store's
    /// single write seam, and re-derives the displayed array from projection.
    ///
    /// The diff is total over the funnel every edit surface already uses
    /// (`registerSubtitleEdit`): text edit and speaker changes become `.edited`
    /// revisions preserving the raw frames; timing changes move only the
    /// boundary the user moved (an entry's hidden extent beyond a clip edge is
    /// preserved); deletions become `.removed` revisions (or drop the
    /// insertion outright); new rows — split halves, manual adds, silence
    /// conversions — become overlay `insertions` anchored in source frames.
    /// Gap rows are timeline presentation, never source-caption truth, and are
    /// ignored by overlay translation. Explicit gaps in `after` are handed back
    /// to projection so the frame sidecar can persist direct silence edits.
    func applySourceSubtitleWriteBackIfNeeded(
        before: [SubtitleSegment],
        after explicitAfter: [SubtitleSegment]? = nil,
        reprojectsAfterWriteBack: Bool = true
    ) -> SourceSubtitleWriteBackResult? {
        guard usesSourceSubtitleStructure else { return nil }
        guard let projection = latestSourceSubtitleProjection else {
            logAutomation(
                "source_subtitle_write_back_skipped",
                fields: [
                    "detail": .string("projection_not_activated"),
                    "status": .string("skipped")
                ]
            )
            return nil
        }
        let after = explicitAfter ?? subtitles
        guard before != after else {
            return SourceSubtitleWriteBackResult(
                overlayCommit: nil,
                projectionApplied: true
            )
        }

        // A projection is allowed to translate an edit only when it still
        // represents the document the user actually edited. A project can
        // legitimately carry an older source-domain projection while its
        // canonical subtitle array has since been replaced (for example by an
        // imported SRT). Treating every row missing from that stale projection
        // as a fresh source insertion lets the following reprojection replace
        // the whole document with only the edited row.
        let beforeReal = before.filter { !$0.isGap }
        let projectedBefore = NLESourceSubtitleProjection.subtitleSegments(
            for: projection
        )
        let projectionIsAuthoritative = beforeReal.count == projectedBefore.count
            && zip(beforeReal, projectedBefore).allSatisfy { current, projected in
                current.id == projected.id
                    && FrameClockSync.segmentFrameRange(
                        for: current,
                        fps: sourceSubtitleTimelineFPS
                    ) == FrameClockSync.segmentFrameRange(
                        for: projected,
                        fps: sourceSubtitleTimelineFPS
                    )
                    && current.text == projected.text
                    && current.speaker == projected.speaker
                    && current.speakerLineAssignments == projected.speakerLineAssignments
                    && current.speakerAvatarLinePerformances
                        == projected.speakerAvatarLinePerformances
                    && current.source == projected.source
            }
        guard projectionIsAuthoritative else {
            logAutomation(
                "source_subtitle_write_back_skipped",
                fields: [
                    "detail": .string("projection_not_authoritative_for_current_document"),
                    "document_subtitle_count": .int(beforeReal.count),
                    "projection_subtitle_count": .int(projection.subtitles.count),
                    "status": .string("skipped")
                ]
            )
            return nil
        }

        let clips = sourceSubtitleProjectionClips()
        let keyByClipID = sourceSubtitleKeyByClipID(for: clips)
        let fps = sourceSubtitleTimelineFPS
        let timelineRate = FrameTimeQuantizer.rate(for: fps)
        let projectionByID = Dictionary(
            projection.subtitles.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        let beforeOverlays = normalizedSourceSubtitleOverlays
        let afterReal = after.filter { !$0.isGap }
        let beforeByID = Dictionary(
            beforeReal.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let afterByID = Dictionary(
            afterReal.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var unanchoredSegmentCount = 0

        func recordInsertion(_ segment: SubtitleSegment) {
            let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
            )
            guard let span = sourceSubtitleSpan(
                forTimelineStartFrame: startFrame,
                endFrame: endFrame,
                clips: clips,
                keyByClipID: keyByClipID,
                timelineRate: timelineRate
            ) else {
                unanchoredSegmentCount += 1
                return
            }
            let entry = NLESourceSubtitleEntry(
                id: segment.id,
                startFrame: span.range.lowerBound,
                endFrame: span.range.upperBound,
                text: segment.text,
                speaker: segment.speaker,
                speakerLineAssignments: segment.speakerLineAssignments,
                speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                origin: .userInserted,
                // A row can reach the insert path still carrying a recognizer
                // label (a recognized row re-anchored onto another source);
                // keep it rather than blanking the engine column.
                recognitionSource: segment.source
            )
            nleSourceSubtitleStore.updateOverlay(for: span.key) {
                $0.applyingInsertion(entry)
            }
        }

        func recordRemoval(_ segment: SubtitleSegment) {
            guard let placement = projectionByID[segment.id] else {
                unanchoredSegmentCount += 1
                return
            }
            nleSourceSubtitleStore.updateOverlay(for: placement.sourceKey) {
                $0.applyingRemoval(entryID: placement.sourceEntryID)
            }
        }

        func resolvedEntry(
            for placement: NLESourceSubtitleProjection.ProjectedSubtitle
        ) -> NLESourceSubtitleEntry {
            nleSourceSubtitleStore.resolved(for: placement.sourceKey)
                .first(where: { $0.id == placement.sourceEntryID })?
                .entry
                ?? NLESourceSubtitleEntry(
                    id: placement.sourceEntryID,
                    startFrame: placement.sourceStartFrame,
                    endFrame: placement.sourceEndFrame,
                    text: placement.text,
                    speaker: placement.speaker,
                    speakerLineAssignments: placement.speakerLineAssignments,
                    speakerAvatarLinePerformances: placement.speakerAvatarLinePerformances,
                    origin: .userInserted,
                    recognitionSource: placement.recognitionSource
                )
        }

        func recordEdit(from old: SubtitleSegment, to new: SubtitleSegment) {
            guard let placement = projectionByID[old.id] else {
                // Unknown to the projection (should not happen for a displayed
                // row) — anchor it fresh so the edit is not lost.
                recordInsertion(new)
                return
            }
            let key = placement.sourceKey
            let entry = resolvedEntry(for: placement)
            let oldStart = FrameClockSync.frame(for: old.start, fps: fps, mode: .nearest)
            let oldEnd = max(oldStart + 1, FrameClockSync.frame(for: old.end, fps: fps, mode: .nearest))
            let newStart = FrameClockSync.frame(for: new.start, fps: fps, mode: .nearest)
            let newEnd = max(newStart + 1, FrameClockSync.frame(for: new.end, fps: fps, mode: .nearest))

            var revisedStart = entry.startFrame
            var revisedEnd = entry.endFrame
            var leftSource = false
            if newStart != oldStart {
                if let anchor = sourceSubtitleAnchor(
                    forTimelineFrame: newStart,
                    isEndBoundary: false,
                    clips: clips,
                    keyByClipID: keyByClipID,
                    timelineRate: timelineRate
                ), anchor.key == key {
                    revisedStart = anchor.frame
                } else {
                    leftSource = true
                }
            }
            if newEnd != oldEnd {
                if let anchor = sourceSubtitleAnchor(
                    forTimelineFrame: newEnd,
                    isEndBoundary: true,
                    clips: clips,
                    keyByClipID: keyByClipID,
                    timelineRate: timelineRate
                ), anchor.key == key {
                    revisedEnd = anchor.frame
                } else {
                    leftSource = true
                }
            }
            if leftSource || revisedEnd <= revisedStart {
                // The caption was dragged onto a different source (or into a
                // gap): remove it from its old source and re-anchor it fresh.
                recordRemoval(old)
                recordInsertion(new)
                return
            }
            let revised = NLESourceSubtitleEntry(
                id: entry.id,
                startFrame: revisedStart,
                endFrame: revisedEnd,
                text: new.text,
                speaker: new.speaker,
                speakerLineAssignments: new.speakerLineAssignments,
                speakerAvatarLinePerformances: new.speakerAvatarLinePerformances,
                origin: entry.origin,
                // A user edit changes the TEXT, not which engine produced the
                // row, so the engine label survives editing.
                recognitionSource: entry.recognitionSource
            )
            guard revised != entry else { return }
            nleSourceSubtitleStore.updateOverlay(for: key) {
                $0.applyingEdit(revised)
            }
        }

        for segment in beforeReal where afterByID[segment.id] == nil {
            recordRemoval(segment)
        }
        for segment in afterReal {
            if let old = beforeByID[segment.id] {
                if old != segment {
                    recordEdit(from: old, to: segment)
                }
            } else {
                recordInsertion(segment)
            }
        }

        let projectionApplied = reprojectsAfterWriteBack
            ? reprojectSourceSubtitles(
                reason: "subtitle_edit_write_back",
                preservingGapSegments: after.filter(\.isGap)
            )
            : false
        let afterOverlays = normalizedSourceSubtitleOverlays
        if unanchoredSegmentCount > 0 {
            logAutomation(
                "source_subtitle_write_back_unanchored",
                fields: [
                    "unanchored_segment_count": .int(unanchoredSegmentCount),
                    "status": .string("partial")
                ]
            )
        }
        let overlayCommit = beforeOverlays != afterOverlays
            ? SourceSubtitleOverlayCommit(
                beforeOverlays: beforeOverlays,
                afterOverlays: afterOverlays
            )
            : nil
        return SourceSubtitleWriteBackResult(
            overlayCommit: overlayCommit,
            projectionApplied: projectionApplied
        )
    }

    /// Clip Analysis changes clip topology and subtitle timing in one undoable
    /// batch. Record the timing intent into source overlays before the normal
    /// clip-edit commit reprojects captions; otherwise that reprojection restores
    /// the pre-snap source frames and silently erases the visible auto snap.
    @discardableResult
    func recordSourceSubtitleClipAnalysisAutoSnap(
        before: [SubtitleSegment],
        after: [SubtitleSegment]
    ) -> Bool {
        guard usesSourceSubtitleStructure, before != after else { return false }
        guard let writeBack = applySourceSubtitleWriteBackIfNeeded(
            before: before,
            after: after,
            reprojectsAfterWriteBack: false
        ), let overlayCommit = writeBack.overlayCommit else {
            return false
        }
        if pendingSourceSubtitleOverlaysBeforeClipEdit == nil {
            pendingSourceSubtitleOverlaysBeforeClipEdit = overlayCommit.beforeOverlays
        }
        logAutomation(
            "clip_analysis_source_subtitle_auto_snap_recorded",
            fields: [
                "changed_overlay_count": .int(overlayCommit.afterOverlays.count),
                "status": .string("recorded_before_clip_commit")
            ]
        )
        return true
    }

    // MARK: - Intentional clip-edit caption deformation (트림 화살표 스냅)

    /// The one clip-edit caption change that is a USER INTENT rather than a
    /// consequence of the clip range: the trim arrows adjust the caption
    /// touching the moved edge as part of the same operation
    /// (`NLEClipBoundarySubtitleSync`). Under the new structure that intent is
    /// recorded as an overlay revision — everything else a clip edit does to
    /// captions (move, shorten, reveal) is the projection's job.
    func recordSourceSubtitleClipBoundarySyncDeformation(
        outcome: NLEClipBoundarySubtitleSync.Outcome,
        adjustedSubtitles: [SubtitleSegment],
        updatedClip: AISSProjectMappedClip?,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
    ) {
        guard usesSourceSubtitleStructure else { return }
        guard outcome != .unchanged else { return }
        guard let projection = latestSourceSubtitleProjection else { return }
        if pendingSourceSubtitleOverlaysBeforeClipEdit == nil {
            pendingSourceSubtitleOverlaysBeforeClipEdit = normalizedSourceSubtitleOverlays
        }
        let projectionByID = Dictionary(
            projection.subtitles.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let fps = sourceSubtitleTimelineFPS
        let timelineRate = FrameTimeQuantizer.rate(for: fps)

        switch outcome {
        case .unchanged:
            return
        case .deleted(let segmentID):
            guard let placement = projectionByID[segmentID] else { return }
            nleSourceSubtitleStore.updateOverlay(for: placement.sourceKey) {
                $0.applyingRemoval(entryID: placement.sourceEntryID)
            }
        case .adjusted(let segmentID):
            guard let placement = projectionByID[segmentID],
                  let segment = adjustedSubtitles.first(where: { $0.id == segmentID }),
                  let updatedClip else { return }
            let entry = nleSourceSubtitleStore.resolved(for: placement.sourceKey)
                .first(where: { $0.id == placement.sourceEntryID })?
                .entry
                ?? NLESourceSubtitleEntry(
                    id: placement.sourceEntryID,
                    startFrame: placement.sourceStartFrame,
                    endFrame: placement.sourceEndFrame,
                    text: placement.text,
                    speaker: placement.speaker,
                    speakerLineAssignments: placement.speakerLineAssignments,
                    speakerAvatarLinePerformances: placement.speakerAvatarLinePerformances,
                    origin: .userInserted,
                    recognitionSource: placement.recognitionSource
                )
            let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
            )
            let revisedStart = edge == .leading
                ? Self.sourceFrame(
                    forTimelineFrame: startFrame,
                    clip: updatedClip,
                    timelineRate: timelineRate
                )
                : entry.startFrame
            let revisedEnd = edge == .trailing
                ? Self.sourceFrame(
                    forTimelineFrame: endFrame,
                    clip: updatedClip,
                    timelineRate: timelineRate
                )
                : entry.endFrame
            guard revisedEnd > revisedStart else { return }
            let revised = NLESourceSubtitleEntry(
                id: entry.id,
                startFrame: revisedStart,
                endFrame: revisedEnd,
                text: entry.text,
                speaker: entry.speaker,
                speakerLineAssignments: entry.speakerLineAssignments,
                speakerAvatarLinePerformances: entry.speakerAvatarLinePerformances,
                origin: entry.origin,
                recognitionSource: entry.recognitionSource
            )
            guard revised != entry else { return }
            nleSourceSubtitleStore.updateOverlay(for: placement.sourceKey) {
                $0.applyingEdit(revised)
            }
        }
    }

    // MARK: - Undo/redo overlay restore

    /// Restores the overlay table to a history snapshot. Keys the snapshot does
    /// not carry are reset to empty so an undo across an insertion cannot leave
    /// the inserted caption behind.
    func restoreSourceSubtitleOverlays(_ overlays: [String: NLESourceSubtitleOverlay]) {
        let keys = Set(nleSourceSubtitleStore.overlays.keys).union(overlays.keys)
        for key in keys {
            nleSourceSubtitleStore.setOverlay(overlays[key] ?? .empty, for: key)
        }
    }
}
