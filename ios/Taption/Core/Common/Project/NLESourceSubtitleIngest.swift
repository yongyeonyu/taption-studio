import Foundation

/// Ingest builders and the owner's file-priority merge for the source-domain
/// caption layer.
///
/// Two producers feed the raw layer and the owner fixed their precedence:
///
/// > 파일 자막 우선 — 사용자가 연 원본 자막 파일이 있는 구간은 그것이 raw의
/// > 진실. 자동자막은 파일이 덮지 않은 구간만 채움.
///
/// The imported file therefore claims recognition coverage over exactly the
/// frame ranges its captions occupy: inside those ranges the file is the truth
/// (and stays untouchable), while the media the file never captioned remains
/// "not yet recognized", which is precisely the backlog
/// `NLESourceSubtitleProjection.pendingRecognition` hands the background
/// recognition scheduler. Automatic results are then merged with a seam rule
/// that can extend coverage but can never rewrite or shadow a file caption.
nonisolated enum NLESourceSubtitleIngest {
    // MARK: - Imported subtitle file → raw domain

    /// Builds the `.importedFile` raw domain from the presentation segments the
    /// subtitle-file parser produced, normalized onto the SOURCE frame grid.
    ///
    /// Coverage is the merged union of the caption frame ranges — not the whole
    /// media — so the automatic pass still owes every frame the file left
    /// uncaptioned (owner: "자동자막은 파일이 덮지 않은 구간만 채움").
    /// Returns `nil` when the grid is unusable or the file contributes no
    /// non-gap caption that survives normalization.
    static func importedFileDomain(
        segments: [SubtitleSegment],
        fps: Double,
        mediaFrameCount: Int
    ) -> NLESourceSubtitleDomain? {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        guard normalizedFPS > 0, mediaFrameCount > 0 else { return nil }
        var entries: [NLESourceSubtitleEntry] = []
        entries.reserveCapacity(segments.count)
        for segment in segments where !segment.isGap {
            // `segmentFrameRange` is the same seconds → frame projection the
            // timeline cache and the frame sidecar use; its upperBound is the
            // exclusive end frame.
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            guard range.lowerBound < mediaFrameCount else { continue }
            entries.append(
                NLESourceSubtitleEntry(
                    id: segment.id,
                    startFrame: range.lowerBound,
                    endFrame: range.upperBound,
                    text: segment.text,
                    speaker: segment.speaker,
                    speakerLineAssignments: segment.speakerLineAssignments,
                    speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                    origin: .importedFile,
                    // An imported file usually has no engine label, but a
                    // recognized track re-imported from SRT/FCPXML can, so it
                    // is carried instead of discarded.
                    recognitionSource: segment.source
                )
            )
        }
        guard !entries.isEmpty else { return nil }
        let coverage = NLESourceSubtitleDomain.merged(
            entries.map(\.frameRange),
            limit: mediaFrameCount
        )
        guard !coverage.isEmpty else { return nil }
        return NLESourceSubtitleDomain(
            fps: normalizedFPS,
            mediaFrameCount: mediaFrameCount,
            entries: entries,
            recognizedRanges: coverage
        )
    }

    // MARK: - Automatic recognition → partial raw domain

    /// Wraps one recognized chunk as a partial-coverage domain: the entries the
    /// recognizer produced plus the exact source range it actually listened to.
    /// Frames outside `recognizedRange` stay unknown, which is what lets a
    /// killed pass resume from persisted coverage instead of starting over.
    static func automaticRecognitionDomain(
        entries: [NLESourceSubtitleEntry],
        recognizedRange: Range<Int>,
        fps: Double,
        mediaFrameCount: Int
    ) -> NLESourceSubtitleDomain? {
        let lower = max(0, recognizedRange.lowerBound)
        let upper = min(mediaFrameCount, recognizedRange.upperBound)
        // Bounds-checked BEFORE forming the range: a chunk entirely beyond the
        // media end would otherwise construct an inverted range and trap.
        guard lower < upper else { return nil }
        let clamped = lower..<upper
        return NLESourceSubtitleDomain(
            fps: fps,
            mediaFrameCount: mediaFrameCount,
            entries: entries,
            recognizedRanges: [clamped]
        )
    }

    // MARK: - File-priority merges

    /// The frame ranges the imported subtitle file owns inside `domain` —
    /// the untouchable region for every automatic pass.
    static func importedFileProtectedRanges(
        in domain: NLESourceSubtitleDomain
    ) -> [Range<Int>] {
        NLESourceSubtitleDomain.merged(
            domain.entries
                .filter { $0.origin == .importedFile }
                .map(\.frameRange),
            limit: domain.mediaFrameCount
        )
    }

    /// Merges an automatic-recognition result into the resident domain under
    /// the owner's file-priority rule.
    ///
    /// Without file captions this defers to `NLESourceSubtitleDomain.merging`
    /// verbatim (identical seam behaviour, including the full-replacement
    /// branch for a complete re-recognition). With file captions present:
    /// - a grid mismatch is REJECTED instead of replacing — replacement would
    ///   destroy the file captions the rule exists to protect;
    /// - the full-replacement branch is disabled for the same reason;
    /// - an incoming entry is adopted only when its start frame lies in newly
    ///   added coverage AND it does not overlap any file caption's range, so
    ///   the automatic pass fills gaps without ever shadowing the file.
    static func promotingAutomaticRecognition(
        existing: NLESourceSubtitleDomain?,
        incoming: NLESourceSubtitleDomain
    ) -> (domain: NLESourceSubtitleDomain, outcome: NLESourceSubtitleDomain.PromotionOutcome) {
        guard let existing else {
            return (incoming, .stored(entryCount: incoming.entries.count))
        }
        let protectedRanges = importedFileProtectedRanges(in: existing)
        guard !protectedRanges.isEmpty else {
            return NLESourceSubtitleDomain.merging(existing: existing, incoming: incoming)
        }
        guard existing.sharesGrid(with: incoming) else {
            return (existing, .ignored(reason: "grid_mismatch_file_protected"))
        }
        let addedRanges = NLESourceSubtitleDomain.subtracting(
            incoming.recognizedRanges,
            existing.recognizedRanges
        )
        guard !addedRanges.isEmpty else {
            return (existing, .ignored(reason: "no_new_coverage"))
        }
        let existingIDs = Set(existing.entries.map(\.id))
        let fresh = incoming.entries.filter { entry in
            addedRanges.contains { $0.lowerBound <= entry.startFrame && entry.startFrame < $0.upperBound }
                && !protectedRanges.contains { entry.overlaps($0) }
                && !existingIDs.contains(entry.id)
        }
        guard let merged = NLESourceSubtitleDomain(
            fps: existing.fps,
            mediaFrameCount: existing.mediaFrameCount,
            entries: existing.entries + fresh,
            recognizedRanges: existing.recognizedRanges + addedRanges
        ) else {
            return (existing, .ignored(reason: "merge_invalid"))
        }
        return (
            merged,
            .extended(
                addedEntryCount: fresh.count,
                addedFrameCount: addedRanges.reduce(0) { $0 + $1.count }
            )
        )
    }

    /// Merges a (re)imported subtitle file over the resident domain: the file
    /// wholesale replaces any previous file captions, evicts every automatic
    /// caption overlapping the new file's ranges, keeps automatic captions
    /// elsewhere, and adds the file's coverage. The newest file always defines
    /// the grid, exactly as the newest observation does for waveform peaks.
    static func mergingImportedFile(
        existing: NLESourceSubtitleDomain?,
        incoming: NLESourceSubtitleDomain
    ) -> (domain: NLESourceSubtitleDomain, outcome: NLESourceSubtitleDomain.PromotionOutcome) {
        guard let existing else {
            return (incoming, .stored(entryCount: incoming.entries.count))
        }
        guard existing.sharesGrid(with: incoming) else {
            return (incoming, .replaced(entryCount: incoming.entries.count))
        }
        let fileRanges = NLESourceSubtitleDomain.merged(
            incoming.entries.map(\.frameRange),
            limit: existing.mediaFrameCount
        )
        let incomingIDs = Set(incoming.entries.map(\.id))
        let survivors = existing.entries.filter { entry in
            guard entry.origin != .importedFile else { return false }
            guard !incomingIDs.contains(entry.id) else { return false }
            return !fileRanges.contains { entry.overlaps($0) }
        }
        guard let merged = NLESourceSubtitleDomain(
            fps: existing.fps,
            mediaFrameCount: existing.mediaFrameCount,
            entries: survivors + incoming.entries,
            recognizedRanges: existing.recognizedRanges + incoming.recognizedRanges
        ) else {
            return (existing, .ignored(reason: "merge_invalid"))
        }
        return (merged, .replaced(entryCount: merged.entries.count))
    }
}
