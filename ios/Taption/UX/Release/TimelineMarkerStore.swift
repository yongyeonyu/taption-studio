import Foundation

/// Owner-approved commercial-NLE UX candidate: timeline markers / bookmarks.
///
/// A user-placed marker is a labelled point on the timeline ruler, distinct
/// from VAD/cut candidates (which are analysis-derived). Markers give the
/// standard NLE navigation aid: drop a bookmark, jump back to it later.
/// Owner (07-17): a marker's memo is one of two kinds. A plain memo is a
/// private working note; a YouTube-chapter memo marks a chapter title that a
/// future export will collect (chapter markers only) into the standard
/// "MM:SS Title" chapter list. Raw-string backed so persisted projects stay
/// forward-readable; unknown raw values decode as `.memo`.
nonisolated enum TimelineMarkerKind: String, Equatable, Sendable, Codable {
    case memo
    case youtubeChapter = "youtube_chapter"

    nonisolated init(rawValueOrMemo raw: String?) {
        self = raw.flatMap(TimelineMarkerKind.init(rawValue:)) ?? .memo
    }
}

nonisolated struct TimelineMarker: Equatable, Sendable, Identifiable, Codable {
    let id: String
    let frame: Int
    /// The private memo text (owner 07-18 round 2: a marker holds BOTH a
    /// memo and a chapter title — separate fields, no type tabs).
    let label: String
    let colorHex: String
    /// The YouTube chapter title; only markers with a non-empty title feed
    /// the chapter export.
    let chapterTitle: String
    /// Legacy decode hint from the short-lived kind split; new writes derive
    /// it from `chapterTitle` so pre-split readers keep classifying sanely.
    let kind: TimelineMarkerKind

    nonisolated init(
        id: String,
        frame: Int,
        label: String = "",
        colorHex: String = TimelineMarker.defaultColorHex,
        chapterTitle: String = "",
        kind: TimelineMarkerKind = .memo
    ) {
        self.id = id
        self.frame = max(0, frame)
        self.label = label
        self.colorHex = colorHex
        self.chapterTitle = chapterTitle
        self.kind = chapterTitle.isEmpty ? kind : .youtubeChapter
    }

    nonisolated var hasChapterTitle: Bool {
        !chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Presentation derives the marker flag from the content the marker
    /// actually carries.  Keep this next to the persisted fields so every
    /// renderer makes the same trimmed-content decision instead of rechecking
    /// raw strings independently.
    nonisolated var contentKind: TimelineMarkerContentKind {
        TimelineMarkerContentKind(marker: self)
    }

    /// Tolerant decode across all three generations: pre-kind (label only),
    /// kind-split (label + kind — a chapter kind migrates its label into
    /// `chapterTitle`), and the current two-field form.
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        let kind = TimelineMarkerKind(
            rawValueOrMemo: try container.decodeIfPresent(String.self, forKey: .kind)
        )
        let storedChapterTitle = try container.decodeIfPresent(String.self, forKey: .chapterTitle) ?? ""
        let migratesLabelToChapter = storedChapterTitle.isEmpty && kind == .youtubeChapter
        self.init(
            id: try container.decode(String.self, forKey: .id),
            frame: try container.decode(Int.self, forKey: .frame),
            label: migratesLabelToChapter ? "" : label,
            colorHex: try container.decodeIfPresent(String.self, forKey: .colorHex)
                ?? TimelineMarker.defaultColorHex,
            chapterTitle: migratesLabelToChapter ? label : storedChapterTitle,
            kind: kind
        )
    }

    nonisolated static let defaultColorHex = "#FF3B30"

    /// Owner P6: every marker surface (timeline pin, editor-row flag, memo
    /// popup, delete menus) renders the same checkered-flag glyph so a bookmark
    /// reads identically wherever it appears. Kept as a plain SF Symbol name
    /// here so the value-typed model stays free of any SwiftUI dependency.
    nonisolated static let iconSystemName = "flag.checkered"
}

/// The four semantic marker states used by the ruler, mini-map, editor row
/// and popup surfaces.  This intentionally has no SwiftUI dependency: the
/// theme palette maps the state to a contrast-safe color role.
nonisolated enum TimelineMarkerContentKind: String, Equatable, Sendable, CaseIterable {
    case unannotated
    case chapter
    case memo
    case chapterAndMemo = "chapter_and_memo"

    nonisolated init(marker: TimelineMarker) {
        let hasChapter = !marker.chapterTitle
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
        let hasMemo = !marker.label
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
        switch (hasChapter, hasMemo) {
        case (false, false): self = .unannotated
        case (true, false): self = .chapter
        case (false, true): self = .memo
        case (true, true): self = .chapterAndMemo
        }
    }
}

/// Single frame policy for marker placement and movement.
///
/// Markers are point values, but they share the subtitle/cut/VAD snap targets
/// with the rest of the timeline. Keeping the lookup here lets the ruler use
/// the exact same frame result as the model's release commit without adding a
/// second frame-to-X conversion or a marker-specific threshold.
nonisolated enum TimelineMarkerPlacementPolicy {
    static func snappedFrame(
        requestedFrame: Int,
        candidates: [SubtitleBoundarySnapCandidate],
        fps: Double,
        totalFrames: Int,
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> Int {
        SubtitleBoundarySnapping.snapFrame(
            requestedFrame: requestedFrame,
            candidates: candidates,
            fps: fps,
            minimumFrame: 0,
            maximumFrame: max(0, totalFrames),
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }
}

/// Result of a marker move.  A move never shares the add-marker replacement
/// semantics: an occupied destination preserves both markers and reports the
/// collision to the caller.
nonisolated enum TimelineMarkerMoveResult: String, Equatable, Sendable {
    case moved
    case unchanged
    case missing
    case destinationOccupied = "destination_occupied"
}

/// Immutable-ish ordered collection of markers with insertion, removal and
/// nearest-marker navigation. Kept pure and value-typed so it is trivially
/// testable and can be persisted verbatim.
nonisolated struct TimelineMarkerStore: Equatable, Sendable {
    private(set) var markers: [TimelineMarker]

    nonisolated static let empty = TimelineMarkerStore(markers: [])

    nonisolated init(markers: [TimelineMarker]) {
        self.markers = Self.sortedDeduplicated(markers)
    }

    nonisolated var isEmpty: Bool { markers.isEmpty }
    nonisolated var count: Int { markers.count }

    /// Inserts a marker at `frame`. If a marker already sits on that exact
    /// frame it is replaced (a frame holds at most one marker), so repeated
    /// bookmarking of the same instant does not stack duplicates.
    nonisolated func adding(
        frame: Int,
        id: String,
        label: String = "",
        colorHex: String = TimelineMarker.defaultColorHex,
        totalFrames: Int
    ) -> TimelineMarkerStore {
        let clampedFrame = FrameClockSync.clampedFrame(frame, totalFrames: max(1, totalFrames))
        var next = markers.filter { $0.frame != clampedFrame }
        next.append(
            TimelineMarker(id: id, frame: clampedFrame, label: label, colorHex: colorHex)
        )
        return TimelineMarkerStore(markers: next)
    }

    nonisolated func removing(id: String) -> TimelineMarkerStore {
        TimelineMarkerStore(markers: markers.filter { $0.id != id })
    }

    nonisolated func updatingMemo(
        id: String,
        memo: String,
        chapterTitle: String? = nil
    ) -> TimelineMarkerStore {
        let boundedMemo = String(memo.prefix(2_000))
        let boundedChapter = chapterTitle.map { String($0.prefix(200)) }
        return TimelineMarkerStore(
            markers: markers.map { marker in
                guard marker.id == id else { return marker }
                return TimelineMarker(
                    id: marker.id,
                    frame: marker.frame,
                    label: boundedMemo,
                    colorHex: marker.colorHex,
                    chapterTitle: boundedChapter ?? marker.chapterTitle
                )
            }
        )
    }

    /// Moves one existing marker to one exact project frame.  Unlike
    /// `adding`, this is deliberately collision-safe: moving must never erase
    /// an unrelated marker that already owns the destination frame.
    nonisolated func moving(
        id: String,
        toFrame frame: Int,
        totalFrames: Int
    ) -> (store: TimelineMarkerStore, result: TimelineMarkerMoveResult) {
        guard let marker = marker(withID: id) else {
            return (self, .missing)
        }
        let destination = FrameClockSync.clampedFrame(
            frame,
            totalFrames: max(1, totalFrames)
        )
        guard destination != marker.frame else {
            return (self, .unchanged)
        }
        guard !markers.contains(where: { $0.id != marker.id && $0.frame == destination }) else {
            return (self, .destinationOccupied)
        }

        let next = markers.map { candidate -> TimelineMarker in
            guard candidate.id == marker.id else { return candidate }
            return TimelineMarker(
                id: candidate.id,
                frame: destination,
                label: candidate.label,
                colorHex: candidate.colorHex,
                chapterTitle: candidate.chapterTitle,
                kind: candidate.kind
            )
        }
        return (TimelineMarkerStore(markers: next), .moved)
    }

    nonisolated func removingNearest(to frame: Int, maximumDistance: Int) -> TimelineMarkerStore {
        guard let nearest = nearestMarker(to: frame, maximumDistance: maximumDistance) else {
            return self
        }
        return removing(id: nearest.id)
    }

    nonisolated func marker(withID id: String) -> TimelineMarker? {
        markers.first { $0.id == id }
    }

    nonisolated func nearestMarker(to frame: Int, maximumDistance: Int? = nil) -> TimelineMarker? {
        var best: TimelineMarker?
        var bestDistance = Int.max
        for marker in markers {
            let distance = abs(marker.frame - frame)
            if let maximumDistance, distance > maximumDistance { continue }
            if distance < bestDistance {
                best = marker
                bestDistance = distance
            }
        }
        return best
    }

    /// First marker strictly after `frame`, wrapping to the first marker when
    /// none remain — the standard "jump to next bookmark" behaviour.
    nonisolated func markerAfter(frame: Int) -> TimelineMarker? {
        let index = firstIndex(after: frame)
        return markers.indices.contains(index) ? markers[index] : markers.first
    }

    /// Last marker strictly before `frame`, wrapping to the last marker when
    /// none remain — the standard "jump to previous bookmark" behaviour.
    nonisolated func markerBefore(frame: Int) -> TimelineMarker? {
        let index = firstIndex(atOrAfter: frame) - 1
        return markers.indices.contains(index) ? markers[index] : markers.last
    }

    /// Last marker in `(lowerFrame, upperFrame]`. Playback uses this on every
    /// advancing tick, so keep it logarithmic over the store's sorted frames
    /// instead of scanning all markers.
    nonisolated func lastMarker(
        after lowerFrame: Int,
        through upperFrame: Int
    ) -> TimelineMarker? {
        guard upperFrame > lowerFrame else { return nil }
        let index = firstIndex(after: upperFrame) - 1
        guard markers.indices.contains(index),
              markers[index].frame > lowerFrame else {
            return nil
        }
        return markers[index]
    }

    private nonisolated func firstIndex(after frame: Int) -> Int {
        var low = 0
        var high = markers.count
        while low < high {
            let middle = low + (high - low) / 2
            if markers[middle].frame <= frame {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    private nonisolated func firstIndex(atOrAfter frame: Int) -> Int {
        var low = 0
        var high = markers.count
        while low < high {
            let middle = low + (high - low) / 2
            if markers[middle].frame < frame {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    private nonisolated static func sortedDeduplicated(_ markers: [TimelineMarker]) -> [TimelineMarker] {
        var seenFrames = Set<Int>()
        var result: [TimelineMarker] = []
        for marker in markers.sorted(by: { $0.frame < $1.frame }) {
            guard !seenFrames.contains(marker.frame) else { continue }
            seenFrames.insert(marker.frame)
            result.append(marker)
        }
        return result
    }
}
