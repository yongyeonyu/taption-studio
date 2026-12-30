import Foundation
import TaptionCoreEngine
import FinalierDecorKit

/// Project-local exceptions to automatic clip ownership. Captions already live
/// on the uncompressed clock. Decor uses playback frames, so only a trim that
/// makes its inverse ambiguous needs a retained range.
nonisolated struct NLEClipLinks: Codable, Equatable, Sendable {
    struct Pin: Codable, Equatable, Sendable {
        let reference: String
        // Relative to the full clip, including any retained leading frames.
        let offset: Int
        let playback: Range<Int>
        let length: Int

        init(reference: String, offset: Int, playback: Range<Int>, length: Int? = nil) {
            self.reference = reference
            self.offset = offset
            self.playback = playback
            self.length = length ?? playback.count
        }

        func reconnect(in group: Range<Int>) -> Range<Int>? {
            guard offset >= 0, offset < group.count, length > 0 else { return nil }
            let start = group.lowerBound + offset
            return start..<(start + min(length, group.upperBound - start))
        }
    }

    struct Retained: Codable, Equatable, Sendable {
        let stored: Range<Int>
        let displayed: Range<Int>?
        let position: Int
        let concealed: DecorItem?
    }

    var pins: [String: Pin] = [:]
    var trims: [String: String] = [:]
    var retained: [String: Retained] = [:]
    var isEmpty: Bool { pins.isEmpty && trims.isEmpty && retained.isEmpty }
    static func caption(_ id: UUID) -> String { "caption/" + id.uuidString }
    static func sticker(_ id: String) -> String { "decor/" + id }

    /// An edit can leave two adjacent pieces with the same source lineage.
    /// Record the handle that created the piece instead of guessing after a move.
    mutating func recordTrim(of id: String, before: [AISSProjectMappedClip], after: [AISSProjectMappedClip]) {
        let oldIDs = Set(before.map(\.id))
        var valid = Set<String>()
        for piece in after where piece.isDeleted && NLETrimClock.isTrimID(piece.id) {
            valid.insert(piece.id)
            if !oldIDs.contains(piece.id) { trims[piece.id] = id }
        }
        trims = trims.filter { valid.contains($0.key) }
    }

    /// Keep a full interval for clipped items. Invisible items are absent from
    /// the live document (including export and hit testing), never zero-duration
    /// placeholders. A user's timing change supersedes an earlier trim.
    mutating func projecting(
        _ document: DecorDocument, from old: NLEClipLinkLayout, to new: NLEClipLinkLayout,
        subtitles: [SubtitleSegment] = []
    ) -> DecorDocument {
        guard !document.items.isEmpty || !retained.isEmpty else { return document }
        var items = document.items
        let live = Set(items.map(\.id))
        let hidden = retained.values.filter { $0.concealed != nil }.sorted { $0.position < $1.position }
        for record in hidden {
            if let item = record.concealed, !live.contains(item.id) {
                items.insert(item, at: min(max(0, record.position), items.count))
            }
        }
        var resolved = document
        resolved.items.removeAll(keepingCapacity: true)
        var records: [String: Retained] = [:]
        var attached: [String: Range<Int>] = [:]
        if items.contains(where: { $0.attachment != nil }) {
            for row in subtitles where !row.isGap {
                attached[row.id.uuidString] = new.range(of: row)
            }
        }
        for (position, original) in items.enumerated() {
            var item = original
            let current = item.startFrame..<item.endFrameExclusive
            let previous = retained[item.id]
            let key = Self.sticker(item.id)
            if pins[key] != nil {
                resolved.items.append(item)
                continue
            }
            let stored: Range<Int>
            if let attachment = item.attachment, let cue = attached[attachment.subtitleSegmentID] {
                let start = max(0, cue.lowerBound + attachment.leadFrames)
                stored = start..<max(start + 1, cue.upperBound + attachment.tailFrames)
            } else {
                let source: Range<Int>
                if let previous, previous.displayed == current || previous.concealed != nil {
                    source = previous.stored
                } else {
                    source = old.stored(current)
                }
                stored = old.moving(source, to: new)
            }
            let projected = new.drawn(stored)
            if projected.isEmpty || new.stored(projected) != stored {
                records[item.id] = Retained(stored: stored, displayed: projected.isEmpty ? nil : projected,
                                            position: position, concealed: projected.isEmpty ? original : nil)
            }
            guard !projected.isEmpty else { continue }
            item.startFrame = projected.lowerBound
            item.endFrameExclusive = projected.upperBound
            resolved.items.append(item)
        }
        retained = records
        return resolved
    }
}

/// Full timeline intervals include retained handles. The same grouping is used
/// by the arrow command, drag preview and final placement. A normal hidden
/// clip is never consumed as a handle, even if it shares the source URL.
nonisolated struct NLEClipLinkLayout: Sendable {
    let display: NLETimelineDisplay
    let fps: Double
    let clips: [AISSProjectMappedClip]
    let groups: [String: Range<Int>]
    private let parents: [String: String]
    private let heads: [String: [String]]
    private let tails: [String: [String]]

    init(_ clips: [AISSProjectMappedClip], fps: Double, owners: [String: String]) {
        self.fps = fps
        display = NLETimelineDisplay(clips: clips, fps: fps)
        let video = clips.filter(\.isVideoTimelineClip).sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        self.clips = video.filter { !$0.isDeleted }
        var ranges: [String: Range<Int>] = [:]
        var parents: [String: String] = [:], heads: [String: [String]] = [:], tails: [String: [String]] = [:]
        for clip in self.clips where clip.timelineEndFrame > clip.timelineStartFrame {
            ranges[clip.id] = clip.timelineStartFrame..<clip.timelineEndFrame
        }
        for (index, piece) in video.enumerated() where piece.isDeleted && NLETrimClock.isTrimID(piece.id) {
            let matches = [index - 1, index + 1].filter { i in
                guard video.indices.contains(i) else { return false }
                let c = video[i]
                guard !c.isDeleted, c.sourceInstanceID == piece.sourceInstanceID,
                      c.timelineTrackID == piece.timelineTrackID, c.sourceURL == piece.sourceURL else { return false }
                return i < index
                    ? c.timelineEndFrame == piece.timelineStartFrame && c.sourceEndFrame == piece.sourceStartFrame
                    : piece.timelineEndFrame == c.timelineStartFrame && piece.sourceEndFrame == c.sourceStartFrame
            }
            guard let i = matches.first(where: { video[$0].id == owners[piece.id] }) ?? matches.first,
                  let span = ranges[video[i].id] else { continue }
            let id = video[i].id
            parents[piece.id] = id
            if i < index { tails[id, default: []].append(piece.id) }
            else { heads[id, default: []].append(piece.id) }
            ranges[id] = min(span.lowerBound, piece.timelineStartFrame)..<max(span.upperBound, piece.timelineEndFrame)
        }
        self.groups = ranges
        self.parents = parents
        self.heads = heads
        self.tails = tails
    }

    func grouped(_ ordered: [String]) -> [String] {
        guard !parents.isEmpty else { return ordered }
        var result: [String] = []
        result.reserveCapacity(ordered.count)
        for id in ordered where parents[id] == nil {
            if let head = heads[id] { result += head }
            result.append(id)
            if let tail = tails[id] { result += tail }
        }
        return result
    }

    func owner(at storedFrame: Int) -> String? {
        var lo = 0, hi = clips.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if (groups[clips[mid].id]?.lowerBound ?? clips[mid].timelineStartFrame) <= storedFrame {
                lo = mid + 1
            } else { hi = mid }
        }
        guard lo > 0, groups[clips[lo - 1].id]?.contains(storedFrame) == true else { return nil }
        return clips[lo - 1].id
    }

    func range(of row: SubtitleSegment) -> Range<Int> {
        let l = FrameClockSync.frame(for: row.start, fps: fps)
        return l..<max(l + 1, FrameClockSync.frame(for: row.end, fps: fps))
    }

    func drawn(_ span: Range<Int>) -> Range<Int> {
        guard display.isCompressed else { return span }
        func project(_ frame: Int) -> Int {
            frame >= display.timelineFrameCount ? frame - (display.timelineFrameCount - display.displayFrameCount)
                : display.displayFrame(forTimelineFrame: frame)
        }
        return project(span.lowerBound)..<project(span.upperBound)
    }

    func stored(_ span: Range<Int>) -> Range<Int> {
        guard display.isCompressed, !span.isEmpty else { return span }
        func lift(_ frame: Int) -> Int {
            guard frame >= display.displayFrameCount else {
                return display.timelineFrame(forDisplayFrame: frame)
            }
            let skipped = display.timelineFrameCount - display.displayFrameCount
            return min(frame, Int.max - skipped - 1) + skipped
        }
        // The exclusive end on a join belongs to the preceding kept frame.
        return lift(span.lowerBound)..<(lift(span.upperBound - 1) + 1)
    }

    func moving(_ span: Range<Int>, to new: Self) -> Range<Int> {
        guard let id = owner(at: span.lowerBound), let source = groups[id],
              span.upperBound <= source.upperBound, let target = new.groups[id],
              source.count == target.count else { return span }
        let delta = target.lowerBound - source.lowerBound
        return (span.lowerBound + delta)..<(span.upperBound + delta)
    }
}

extension NLEClipLinks {
    /// A caption may cross a retained handle while still belonging to one
    /// source. Move this as one row, preserving its identity and all text.
    /// For a genuine multi-clip caption keep the existing split/word policy.
    func movingCaptions(
        _ rows: [SubtitleSegment], from old: NLEClipLinkLayout, to new: NLEClipLinkLayout,
        fallback: ([SubtitleSegment]) -> [SubtitleSegment]
    ) -> [SubtitleSegment] {
        var result: [SubtitleSegment] = []
        var other: [SubtitleSegment] = []
        for row in rows {
            let span = old.range(of: row)
            let target: Range<Int>
            if let pin = pins[Self.caption(row.id)], !pin.playback.isEmpty {
                target = new.stored(pin.playback)
            } else if row.start >= 0, !row.isGap,
                      let id = old.owner(at: span.lowerBound),
                      let range = old.groups[id], span.upperBound <= range.upperBound,
                      new.groups[id]?.count == range.count {
                target = old.moving(span, to: new)
            } else {
                other.append(row)
                continue
            }
            result.append(target == span ? row : row.relocatingForClipReorder(
                id: row.id, index: row.index,
                start: FrameClockSync.time(for: target.lowerBound, fps: new.fps),
                end: FrameClockSync.time(for: target.upperBound, fps: new.fps)))
        }
        if !other.isEmpty { result += fallback(other) }
        return result.sorted { ($0.start, $0.index) < ($1.start, $1.index) }
    }

    func applyingPins(_ rows: [SubtitleSegment], in layout: NLEClipLinkLayout) -> [SubtitleSegment] {
        guard !pins.isEmpty else { return rows }
        return rows.map { row in
            guard let pin = pins[Self.caption(row.id)], !pin.playback.isEmpty else { return row }
            let target = layout.stored(pin.playback)
            return target == layout.range(of: row) ? row :
                row.updatingTiming(startFrame: target.lowerBound, endFrame: target.upperBound, fps: layout.fps)
        }.sorted { ($0.start, $0.index) < ($1.start, $1.index) }
    }
}
