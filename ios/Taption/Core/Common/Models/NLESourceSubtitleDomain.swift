import Foundation

/// Source-domain subtitles (MLT "producer" model), the caption half of the
/// producer/playlist split the waveform layer already runs on.
///
/// `NLEWaveformSourcePeakDomain` proved the shape: peaks belong to a *source*
/// for its whole media duration, a timeline is only a list of in/out ranges into
/// that source, and trimming a range can never invalidate the source data. This
/// type is the identical statement for captions — the raw text of one source
/// across its entire media length, in that source's **integer frame domain**.
///
/// Two things enter here:
/// - the subtitle file the user opened alongside the video (`.importedFile`);
/// - automatic recognition of the source (`.automaticRecognition`), which fills
///   in progressively, so coverage is explicit rather than assumed.
///
/// `recognizedRanges` is the caption analogue of `coveredRanges`: it states
/// which source frames have actually been transcribed. Inside coverage, "no
/// entry" means *silence*; outside coverage it means *not known yet*. Without
/// that distinction a half-finished recognition pass would read as "this part of
/// the video has no speech", and the background pass would have no way to know
/// what it still owes.
///
/// Frame contract: every boundary in this file is an integer source frame on a
/// half-open `[startFrame, endFrame)` range at `fps`. Seconds never appear —
/// they are produced once, at the very end of projection, for the presentation
/// model. A seconds round trip anywhere in this layer would accumulate float
/// error and break the frame sync the whole editor depends on.
nonisolated enum NLESourceSubtitleOrigin: String, Codable, Sendable, CaseIterable {
    /// Parsed from the subtitle file the user opened with the video.
    case importedFile = "imported_file"
    /// Produced by automatic recognition of the source media.
    case automaticRecognition = "automatic_recognition"
    /// Created by the user with no raw counterpart (a new row).
    case userInserted = "user_inserted"
}

/// One raw caption on one source, `[startFrame, endFrame)` in source frames.
///
/// `id` is stable and persisted. This is the structural difference from the
/// canonical SRT, which carries no identity at all: the revision overlay keys
/// user edits by this UUID, so an edit survives a reopen, a re-trim and a
/// background recognition pass that rewrites its neighbours.
nonisolated struct NLESourceSubtitleEntry: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let startFrame: Int
    let endFrame: Int
    let text: String
    let speaker: String?
    let speakerLineAssignments: [String?]?
    /// Presentation-only avatar choices aligned with visible speaker lines.
    /// This does not participate in recognition, text or frame placement.
    let speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]?
    let origin: NLESourceSubtitleOrigin
    /// Which recognizer produced this caption, verbatim as the recognition path
    /// labelled it (`"Apple Speech (ko-KR)"`, `"WhisperKit Progressive Draft"`,
    /// …). `origin` says only WHAT KIND of thing made the caption; this says
    /// WHICH ENGINE, which is the data source for the editor's per-row engine
    /// label column, and it is the value `SubtitleSegment.source` carries.
    ///
    /// It lives on the entry — not merely on the transient display segment —
    /// because the source domain is the truth the display is re-derived from:
    /// before this field existed, `NLESourceSubtitleProjection.subtitleSegments`
    /// had no label to emit and hardcoded `source: nil`, so EVERY recognition
    /// (Apple and Whisper alike) silently lost its engine label the moment the
    /// post-recognition promotion reprojected the timeline (664 device run:
    /// `recognized_subtitle_count=4`, `apple_source_subtitle_count=0`).
    ///
    /// `nil` for captions with no recognizer (imported files, user-inserted
    /// rows) and for assets written before this field existed — decoding is
    /// `decodeIfPresent`, so an older `.taptionproj` still loads.
    let recognitionSource: String?

    enum CodingKeys: String, CodingKey {
        case id
        case text
        case speaker
        case origin
        case startFrame = "start_frame"
        case endFrame = "end_frame"
        case speakerLineAssignments = "speaker_line_assignments"
        case speakerAvatarLinePerformances = "speaker_avatar_line_performances"
        case recognitionSource = "recognition_source"
    }

    init(
        id: UUID = UUID(),
        startFrame: Int,
        endFrame: Int,
        text: String,
        speaker: String? = nil,
        speakerLineAssignments: [String?]? = nil,
        speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]? = nil,
        origin: NLESourceSubtitleOrigin,
        recognitionSource: String? = nil
    ) {
        let normalizedStart = max(0, startFrame)
        let normalizedAssignments = SpeakerPresentation.normalizedLineAssignments(
            speakerLineAssignments ?? []
        )
        let normalizedSpeaker = SpeakerPresentation.normalizedStoredSpeaker(speaker)
        self.id = id
        self.startFrame = normalizedStart
        self.endFrame = max(normalizedStart + 1, endFrame)
        self.text = text
        self.speaker = normalizedAssignments.first(where: { $0 != nil }) ?? normalizedSpeaker
        self.speakerLineAssignments = normalizedAssignments.isEmpty ? nil : normalizedAssignments
        let normalizedPerformances = speakerAvatarLinePerformances?.map { $0?.normalized }
        self.speakerAvatarLinePerformances = normalizedPerformances?.contains(where: { $0 != nil }) == true
            ? normalizedPerformances
            : nil
        self.origin = origin
        let trimmedRecognitionSource = recognitionSource?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.recognitionSource = (trimmedRecognitionSource?.isEmpty ?? true)
            ? nil
            : trimmedRecognitionSource
    }

    /// Routed through the normalizing initializer on purpose: a decoded asset
    /// must satisfy the same invariants an in-process one does, so an
    /// externally-edited or partially-written file can never introduce a
    /// zero-length or negative caption span.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            startFrame: try container.decode(Int.self, forKey: .startFrame),
            endFrame: try container.decode(Int.self, forKey: .endFrame),
            text: try container.decode(String.self, forKey: .text),
            speaker: try container.decodeIfPresent(String.self, forKey: .speaker),
            speakerLineAssignments: try container.decodeIfPresent(
                [String?].self,
                forKey: .speakerLineAssignments
            ),
            speakerAvatarLinePerformances: try container.decodeIfPresent(
                [SpeakerAvatarCuePerformance?].self,
                forKey: .speakerAvatarLinePerformances
            ),
            origin: try container.decode(NLESourceSubtitleOrigin.self, forKey: .origin),
            // Absent in assets written before the engine label existed: an older
            // project still loads, its rows simply carry no label.
            recognitionSource: try container.decodeIfPresent(
                String.self,
                forKey: .recognitionSource
            )
        )
    }

    var frameRange: Range<Int> { startFrame..<endFrame }

    var frameCount: Int { endFrame - startFrame }

    func overlaps(_ range: Range<Int>) -> Bool {
        startFrame < range.upperBound && endFrame > range.lowerBound
    }

    /// The part of this entry visible through `bounds`, or `nil` when it falls
    /// entirely outside. Text and identity are preserved; only the frame range
    /// narrows, which is what a clip trim does to a caption.
    func clamped(to bounds: Range<Int>) -> NLESourceSubtitleEntry? {
        let lower = max(startFrame, bounds.lowerBound)
        let upper = min(endFrame, bounds.upperBound)
        guard lower < upper else { return nil }
        guard lower != startFrame || upper != endFrame else { return self }
        return retimed(startFrame: lower, endFrame: upper)
    }

    func retimed(startFrame newStartFrame: Int, endFrame newEndFrame: Int) -> NLESourceSubtitleEntry {
        NLESourceSubtitleEntry(
            id: id,
            startFrame: newStartFrame,
            endFrame: newEndFrame,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            speakerAvatarLinePerformances: speakerAvatarLinePerformances,
            origin: origin,
            recognitionSource: recognitionSource
        )
    }

    func updatingText(_ newText: String) -> NLESourceSubtitleEntry {
        NLESourceSubtitleEntry(
            id: id,
            startFrame: startFrame,
            endFrame: endFrame,
            text: newText,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            speakerAvatarLinePerformances: speakerAvatarLinePerformances,
            origin: origin,
            recognitionSource: recognitionSource
        )
    }

    /// Canonical order: (startFrame, endFrame, id). Total and deterministic, so
    /// two runs that produced the same entries serialize to the same bytes —
    /// which the asset store's SHA-256 readback verification depends on.
    static let entryOrder: (NLESourceSubtitleEntry, NLESourceSubtitleEntry) -> Bool = { lhs, rhs in
        if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
        if lhs.endFrame != rhs.endFrame { return lhs.endFrame < rhs.endFrame }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

/// The raw caption track of ONE source, for the whole media length.
///
/// Immutable from the timeline's point of view: clip cut, trim, move and delete
/// never touch it. Only ingest (an imported file) and recognition (a background
/// pass filling more coverage) produce a new value, through `merging`.
nonisolated struct NLESourceSubtitleDomain: Equatable, Codable, Sendable {
    /// Normalized source frame rate. Entry frames are in THIS rate, never the
    /// timeline's.
    let fps: Double
    /// The source's full media length in source frames.
    let mediaFrameCount: Int
    private(set) var entries: [NLESourceSubtitleEntry]
    /// Merged, sorted, half-open source-frame ranges that have been transcribed.
    private(set) var recognizedRanges: [Range<Int>]

    enum CodingKeys: String, CodingKey {
        case fps
        case entries
        case mediaFrameCount = "media_frame_count"
        case recognizedRanges = "recognized_ranges"
    }

    /// Fails closed on an unusable grid (non-positive fps or media length), a
    /// duplicate entry id, or empty coverage. Entries are clamped to the media
    /// bounds, degenerate ones dropped, and both entries and coverage sorted
    /// into canonical order.
    init?(
        fps: Double,
        mediaFrameCount: Int,
        entries: [NLESourceSubtitleEntry],
        recognizedRanges: [Range<Int>]
    ) {
        let normalizedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        guard normalizedFPS > 0, mediaFrameCount > 0 else { return nil }
        let bounds = 0..<mediaFrameCount

        var seenIDs = Set<UUID>()
        seenIDs.reserveCapacity(entries.count)
        var clamped: [NLESourceSubtitleEntry] = []
        clamped.reserveCapacity(entries.count)
        for entry in entries {
            guard seenIDs.insert(entry.id).inserted else { return nil }
            guard let inBounds = entry.clamped(to: bounds) else { continue }
            clamped.append(inBounds)
        }

        let merged = NLESourceSubtitleDomain.merged(recognizedRanges, limit: mediaFrameCount)
        guard !merged.isEmpty else { return nil }

        self.fps = normalizedFPS
        self.mediaFrameCount = mediaFrameCount
        self.entries = clamped.sorted(by: NLESourceSubtitleEntry.entryOrder)
        self.recognizedRanges = merged
    }

    /// A whole-source domain: the entire media has been transcribed (an imported
    /// subtitle file, or a completed recognition pass).
    init?(fps: Double, mediaFrameCount: Int, entries: [NLESourceSubtitleEntry]) {
        self.init(
            fps: fps,
            mediaFrameCount: mediaFrameCount,
            entries: entries,
            recognizedRanges: [0..<max(1, mediaFrameCount)]
        )
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fps = try container.decode(Double.self, forKey: .fps)
        let mediaFrameCount = try container.decode(Int.self, forKey: .mediaFrameCount)
        let entries = try container.decode([NLESourceSubtitleEntry].self, forKey: .entries)
        let ranges = try container.decode([Range<Int>].self, forKey: .recognizedRanges)
        guard let decoded = NLESourceSubtitleDomain(
            fps: fps,
            mediaFrameCount: mediaFrameCount,
            entries: entries,
            recognizedRanges: ranges
        ) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: container.codingPath,
                    debugDescription: "Invalid source subtitle domain."
                )
            )
        }
        self = decoded
    }

    var recognizedFrameCount: Int {
        recognizedRanges.reduce(0) { $0 + $1.count }
    }

    var isFullyRecognized: Bool {
        recognizedRanges == [0..<mediaFrameCount]
    }

    /// True when every frame of `range` has been transcribed, so "no entry
    /// here" can be reported as silence rather than as unknown.
    func recognizes(_ range: Range<Int>) -> Bool {
        guard !range.isEmpty else { return true }
        guard range.lowerBound >= 0, range.upperBound <= mediaFrameCount else { return false }
        return recognizedRanges.contains {
            $0.lowerBound <= range.lowerBound && $0.upperBound >= range.upperBound
        }
    }

    /// The parts of `range` still awaiting recognition — the exact work the
    /// background pass owes for that range.
    func unrecognizedRanges(within range: Range<Int>) -> [Range<Int>] {
        let clamped = max(0, range.lowerBound)..<min(mediaFrameCount, range.upperBound)
        guard !clamped.isEmpty else { return [] }
        return NLESourceSubtitleDomain.subtracting([clamped], recognizedRanges)
    }

    /// Two domains describe the same source grid, so their frame indexes are
    /// interchangeable and coverage may be merged.
    func sharesGrid(with other: NLESourceSubtitleDomain) -> Bool {
        mediaFrameCount == other.mediaFrameCount
            && FrameTimeQuantizer.rate(for: fps) == FrameTimeQuantizer.rate(for: other.fps)
    }

    nonisolated enum PromotionOutcome: Equatable, Sendable {
        case stored(entryCount: Int)
        case replaced(entryCount: Int)
        case extended(addedEntryCount: Int, addedFrameCount: Int)
        case ignored(reason: String)

        var label: String {
            switch self {
            case .stored: return "stored"
            case .replaced: return "replaced"
            case .extended: return "extended"
            case .ignored(let reason): return "ignored_\(reason)"
            }
        }
    }

    /// Fail-closed merge of a newly recognized region into an existing domain.
    ///
    /// Unlike peaks, captions need no amplitude calibration — but they do need a
    /// seam rule, or a background pass that re-recognizes an already-covered
    /// second would duplicate every caption in the overlap. The rule is
    /// positional and total: an incoming entry is adopted only when its **start
    /// frame** falls in newly added coverage. Anything starting inside coverage
    /// the existing domain already owns is dropped, so the seam produces exactly
    /// one caption either way.
    static func merging(
        existing: NLESourceSubtitleDomain?,
        incoming: NLESourceSubtitleDomain
    ) -> (domain: NLESourceSubtitleDomain, outcome: PromotionOutcome) {
        guard let existing else {
            return (incoming, .stored(entryCount: incoming.entries.count))
        }
        guard existing.sharesGrid(with: incoming) else {
            // A different source grid (media changed / re-imported at another
            // length). Mixing frames across grids is not sound; the newest
            // observation defines the grid.
            return (incoming, .replaced(entryCount: incoming.entries.count))
        }
        let addedRanges = subtracting(incoming.recognizedRanges, existing.recognizedRanges)
        guard !addedRanges.isEmpty else {
            return (existing, .ignored(reason: "no_new_coverage"))
        }
        if existing.recognizedRanges.allSatisfy({ incoming.recognizes($0) }) {
            return (incoming, .replaced(entryCount: incoming.entries.count))
        }

        let adopted = incoming.entries.filter { entry in
            addedRanges.contains { $0.lowerBound <= entry.startFrame && entry.startFrame < $0.upperBound }
        }
        let existingIDs = Set(existing.entries.map(\.id))
        let fresh = adopted.filter { !existingIDs.contains($0.id) }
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

    // MARK: - Range algebra

    static func merged(_ ranges: [Range<Int>], limit: Int) -> [Range<Int>] {
        let clamped = ranges.compactMap { range -> Range<Int>? in
            let lower = max(0, range.lowerBound)
            let upper = min(limit, range.upperBound)
            return upper > lower ? lower..<upper : nil
        }
        .sorted { $0.lowerBound < $1.lowerBound }
        guard var current = clamped.first else { return [] }
        var result: [Range<Int>] = []
        for range in clamped.dropFirst() {
            if range.lowerBound <= current.upperBound {
                current = current.lowerBound..<max(current.upperBound, range.upperBound)
            } else {
                result.append(current)
                current = range
            }
        }
        result.append(current)
        return result
    }

    static func subtracting(
        _ ranges: [Range<Int>],
        _ subtrahend: [Range<Int>]
    ) -> [Range<Int>] {
        var remaining = ranges
        for cut in subtrahend {
            var next: [Range<Int>] = []
            for range in remaining {
                if cut.upperBound <= range.lowerBound || cut.lowerBound >= range.upperBound {
                    next.append(range)
                    continue
                }
                if cut.lowerBound > range.lowerBound {
                    next.append(range.lowerBound..<cut.lowerBound)
                }
                if cut.upperBound < range.upperBound {
                    next.append(cut.upperBound..<range.upperBound)
                }
            }
            remaining = next
        }
        return remaining.filter { !$0.isEmpty }
    }
}

/// Where a resolved caption came from — the audit trail for the owner's rule
/// "수정본 우선, 미수정 구간만 원본".
nonisolated enum NLESourceSubtitleProvenance: String, Codable, Sendable {
    /// Untouched raw source caption.
    case source
    /// The user edited this caption; the edit wins over the raw entry.
    case revised
    /// The user created this caption; it has no raw counterpart.
    case inserted
}

/// One user revision of a raw caption, in SOURCE domain.
///
/// Stored as a sorted array rather than a dictionary on purpose: `JSONEncoder`
/// serializes a `[UUID: _]` dictionary as an order-unstable flat array, which
/// would make the asset store's SHA-256 readback verification nondeterministic.
/// The id lookup table is rebuilt in memory, exactly as the timeline frame
/// sidecar does.
nonisolated struct NLESourceSubtitleRevision: Equatable, Codable, Sendable {
    nonisolated enum Kind: String, Codable, Sendable {
        case edited
        case removed
    }

    let entryID: UUID
    let kind: Kind
    /// The replacement caption, present iff `kind == .edited`.
    let entry: NLESourceSubtitleEntry?

    enum CodingKeys: String, CodingKey {
        case kind
        case entry
        case entryID = "entry_id"
    }

    var isWellFormed: Bool {
        switch kind {
        case .edited: return entry?.id == entryID
        case .removed: return entry == nil
        }
    }

    static func edited(_ entry: NLESourceSubtitleEntry) -> NLESourceSubtitleRevision {
        NLESourceSubtitleRevision(entryID: entry.id, kind: .edited, entry: entry)
    }

    static func removed(entryID: UUID) -> NLESourceSubtitleRevision {
        NLESourceSubtitleRevision(entryID: entryID, kind: .removed, entry: nil)
    }
}

/// The user's edits to one source's captions — the "수정본 오버레이 테이블".
///
/// The raw domain is never mutated by editing. This table records only the
/// deltas, so a later recognition pass can rewrite untouched regions freely
/// while every caption the user has touched keeps its edit. Insertions are
/// captions the user created outright, anchored in source frames like every
/// other caption so they survive clip trim, move and reorder.
nonisolated struct NLESourceSubtitleOverlay: Equatable, Codable, Sendable {
    private(set) var revisions: [NLESourceSubtitleRevision]
    private(set) var insertions: [NLESourceSubtitleEntry]

    static let empty = NLESourceSubtitleOverlay()

    init(
        revisions: [NLESourceSubtitleRevision] = [],
        insertions: [NLESourceSubtitleEntry] = []
    ) {
        var byID: [UUID: NLESourceSubtitleRevision] = [:]
        for revision in revisions where revision.isWellFormed {
            byID[revision.entryID] = revision
        }
        self.revisions = byID.values.sorted { $0.entryID.uuidString < $1.entryID.uuidString }
        var seenInsertions = Set<UUID>()
        self.insertions = insertions
            .filter { seenInsertions.insert($0.id).inserted }
            .sorted(by: NLESourceSubtitleEntry.entryOrder)
    }

    /// Pre-normalized initializer used by `O(log R + R)` sorted-splice updates
    /// so single-row edits avoid rebuilding dictionaries, sets and re-sorting
    /// both arrays on every keystroke.
    private init(
        normalizedRevisions: [NLESourceSubtitleRevision],
        normalizedInsertions: [NLESourceSubtitleEntry]
    ) {
        self.revisions = normalizedRevisions
        self.insertions = normalizedInsertions
    }

    /// Same reason as `NLESourceSubtitleEntry`: a decoded overlay is normalized
    /// (ill-formed revisions dropped, duplicates collapsed, both arrays sorted)
    /// so restore cannot smuggle in an ordering the encoder would never produce.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            revisions: try container.decode([NLESourceSubtitleRevision].self, forKey: .revisions),
            insertions: try container.decode([NLESourceSubtitleEntry].self, forKey: .insertions)
        )
    }

    enum CodingKeys: String, CodingKey {
        case revisions
        case insertions
    }

    var isEmpty: Bool {
        revisions.isEmpty && insertions.isEmpty
    }

    var revisionsByEntryID: [UUID: NLESourceSubtitleRevision] {
        Dictionary(revisions.map { ($0.entryID, $0) }) { lhs, _ in lhs }
    }

    func revision(for entryID: UUID) -> NLESourceSubtitleRevision? {
        revisions.first { $0.entryID == entryID }
    }

    /// Records an edit of a raw caption. The replacement keeps the raw id, which
    /// is what makes the edit stick across reopen and re-trim.
    /// Binary-searches the already-sorted `revisions` array by `entryID.uuidString`
    /// so single-row edits avoid dictionary/set allocation and full re-sorting.
    func applyingEdit(_ entry: NLESourceSubtitleEntry) -> NLESourceSubtitleOverlay {
        let replacement = NLESourceSubtitleRevision.edited(entry)
        guard replacement.isWellFormed else { return self }
        let targetKey = replacement.entryID.uuidString
        var low = 0
        var high = revisions.count
        while low < high {
            let mid = (low + high) >> 1
            let midKey = revisions[mid].entryID.uuidString
            if midKey < targetKey {
                low = mid + 1
            } else {
                high = mid
            }
        }
        var nextRevisions = revisions
        if low < nextRevisions.count, nextRevisions[low].entryID == replacement.entryID {
            nextRevisions[low] = replacement
        } else {
            nextRevisions.insert(replacement, at: low)
        }
        return NLESourceSubtitleOverlay(
            normalizedRevisions: nextRevisions,
            normalizedInsertions: insertions
        )
    }

    func applyingRemoval(entryID: UUID) -> NLESourceSubtitleOverlay {
        // Removing a user insertion drops it outright; there is no raw entry
        // underneath for a tombstone to mask.
        guard !insertions.contains(where: { $0.id == entryID }) else {
            return NLESourceSubtitleOverlay(
                revisions: revisions.filter { $0.entryID != entryID },
                insertions: insertions.filter { $0.id != entryID }
            )
        }
        return NLESourceSubtitleOverlay(
            revisions: revisions.filter { $0.entryID != entryID } + [.removed(entryID: entryID)],
            insertions: insertions
        )
    }

    func applyingInsertion(_ entry: NLESourceSubtitleEntry) -> NLESourceSubtitleOverlay {
        NLESourceSubtitleOverlay(
            revisions: revisions,
            insertions: insertions.filter { $0.id != entry.id } + [entry]
        )
    }

    /// Drops the revision for `entryID`, restoring the raw caption. This is the
    /// undo seam: reverting an edit must restore the original, not a copy of it.
    func clearingRevision(entryID: UUID) -> NLESourceSubtitleOverlay {
        NLESourceSubtitleOverlay(
            revisions: revisions.filter { $0.entryID != entryID },
            insertions: insertions
        )
    }
}

/// One caption after the overlay has been applied to the raw domain, still in
/// source frames.
nonisolated struct NLEResolvedSourceSubtitle: Equatable, Sendable {
    let entry: NLESourceSubtitleEntry
    let provenance: NLESourceSubtitleProvenance

    var id: UUID { entry.id }
    var startFrame: Int { entry.startFrame }
    var endFrame: Int { entry.endFrame }
}

/// Applies the owner's priority rule in source domain.
///
/// > 수정본 우선, 미수정 구간만 원본.
///
/// A caption the user has never touched resolves to the raw source entry, so a
/// clip extended back into untouched media shows the original caption for that
/// media. A caption the user has edited resolves to the edit — the editing
/// effort is never re-derived away by a later recognition pass or a re-trim.
///
/// An `.edited` revision whose raw entry has since disappeared (a recognition
/// pass replaced the grid, or the raw asset was regenerated) is still emitted.
/// The revision carries a complete source-domain caption, so it can stand on its
/// own, and dropping it would be exactly the "편집 노력이 사라지는" failure the
/// rule exists to prevent.
nonisolated enum NLESourceSubtitleResolver {
    static func resolve(
        domain: NLESourceSubtitleDomain?,
        overlay: NLESourceSubtitleOverlay
    ) -> [NLEResolvedSourceSubtitle] {
        let bounds = domain.map { 0..<$0.mediaFrameCount }
        let revisions = overlay.revisionsByEntryID
        var resolved: [NLEResolvedSourceSubtitle] = []
        resolved.reserveCapacity((domain?.entries.count ?? 0) + overlay.insertions.count)

        func inBounds(_ entry: NLESourceSubtitleEntry) -> NLESourceSubtitleEntry? {
            guard let bounds else { return entry }
            return entry.clamped(to: bounds)
        }

        var consumedRevisionIDs = Set<UUID>()
        for entry in domain?.entries ?? [] {
            let revision = revisions[entry.id]
            if revision != nil {
                consumedRevisionIDs.insert(entry.id)
            }
            switch revision?.kind {
            case .removed:
                continue
            case .edited:
                guard let replacement = revision?.entry,
                      let clamped = inBounds(replacement) else { continue }
                resolved.append(NLEResolvedSourceSubtitle(entry: clamped, provenance: .revised))
            case nil:
                resolved.append(NLEResolvedSourceSubtitle(entry: entry, provenance: .source))
            }
        }
        for insertion in overlay.insertions {
            consumedRevisionIDs.insert(insertion.id)
            guard revisions[insertion.id]?.kind != .removed else { continue }
            let effective = revisions[insertion.id]?.entry ?? insertion
            guard let clamped = inBounds(effective) else { continue }
            resolved.append(NLEResolvedSourceSubtitle(entry: clamped, provenance: .inserted))
        }
        for revision in overlay.revisions
        where revision.kind == .edited && !consumedRevisionIDs.contains(revision.entryID) {
            guard let entry = revision.entry, let clamped = inBounds(entry) else { continue }
            resolved.append(NLEResolvedSourceSubtitle(entry: clamped, provenance: .revised))
        }
        return resolved.sorted { NLESourceSubtitleEntry.entryOrder($0.entry, $1.entry) }
    }
}
