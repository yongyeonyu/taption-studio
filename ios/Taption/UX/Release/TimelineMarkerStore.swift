import Foundation

/// Owner-approved commercial-NLE UX candidate: timeline markers / bookmarks.
///
/// A user-placed marker is a labelled point on the timeline ruler, distinct
/// from VAD/cut candidates (which are analysis-derived). Markers give the
/// standard NLE navigation aid: drop a bookmark, jump back to it later.
nonisolated struct TimelineMarker: Equatable, Sendable, Identifiable, Codable {
    let id: String
    let frame: Int
    let label: String
    let colorHex: String

    nonisolated init(id: String, frame: Int, label: String = "", colorHex: String = TimelineMarker.defaultColorHex) {
        self.id = id
        self.frame = max(0, frame)
        self.label = label
        self.colorHex = colorHex
    }

    nonisolated static let defaultColorHex = "#FF3B30"

    /// Owner P6: every marker surface (timeline pin, editor-row flag, memo
    /// popup, delete menus) renders the same checkered-flag glyph so a bookmark
    /// reads identically wherever it appears. Kept as a plain SF Symbol name
    /// here so the value-typed model stays free of any SwiftUI dependency.
    nonisolated static let iconSystemName = "flag.checkered"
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

    nonisolated func updatingMemo(id: String, memo: String) -> TimelineMarkerStore {
        let boundedMemo = String(memo.prefix(2_000))
        return TimelineMarkerStore(
            markers: markers.map { marker in
                guard marker.id == id else { return marker }
                return TimelineMarker(
                    id: marker.id,
                    frame: marker.frame,
                    label: boundedMemo,
                    colorHex: marker.colorHex
                )
            }
        )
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
        markers.first { $0.frame > frame } ?? markers.first
    }

    /// Last marker strictly before `frame`, wrapping to the last marker when
    /// none remain — the standard "jump to previous bookmark" behaviour.
    nonisolated func markerBefore(frame: Int) -> TimelineMarker? {
        markers.last { $0.frame < frame } ?? markers.last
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
