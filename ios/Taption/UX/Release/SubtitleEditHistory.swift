import Foundation

struct NLETimelineEditSnapshot: Equatable, Codable {
    let nleTimelineClips: [AISSProjectMappedClip]
    let selectedNLEClipID: String?
    let nleTimelinePrimaryFPS: Double
    let waveformSpeechRanges: [WaveformSpeechRange]
}

struct SubtitleEditHistoryRestore: Equatable {
    let subtitles: [SubtitleSegment]
    let nleSnapshot: NLETimelineEditSnapshot?
}

struct SubtitleEditHistory: Equatable, Codable {
    private(set) var undoSnapshots: [[SubtitleSegment]] = []
    private(set) var redoSnapshots: [[SubtitleSegment]] = []
    private(set) var undoNLESnapshots: [NLETimelineEditSnapshot?] = []
    private(set) var redoNLESnapshots: [NLETimelineEditSnapshot?] = []
    let limit: Int?

    init(limit: Int? = nil) {
        if let limit {
            self.limit = max(1, limit)
        } else {
            self.limit = nil
        }
    }

    var canUndo: Bool {
        !undoSnapshots.isEmpty
    }

    var canRedo: Bool {
        !redoSnapshots.isEmpty
    }

    mutating func registerChange(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        beforeNLE: NLETimelineEditSnapshot? = nil,
        afterNLE: NLETimelineEditSnapshot? = nil
    ) {
        guard before != after || beforeNLE != afterNLE else { return }
        undoSnapshots.append(before)
        undoNLESnapshots.append(beforeNLE)
        trimUndoSnapshots()
        redoSnapshots.removeAll()
        redoNLESnapshots.removeAll()
    }

    mutating func undo() -> [SubtitleSegment]? {
        _ = popUndoNLESnapshot()
        return undoSnapshots.popLast()
    }

    mutating func undo(current: [SubtitleSegment]) -> [SubtitleSegment]? {
        undo(current: current, currentNLE: nil)?.subtitles
    }

    mutating func undo(
        current: [SubtitleSegment],
        currentNLE: NLETimelineEditSnapshot?
    ) -> SubtitleEditHistoryRestore? {
        guard let previous = undoSnapshots.popLast() else { return nil }
        let previousNLE = popUndoNLESnapshot()
        redoSnapshots.append(current)
        redoNLESnapshots.append(previousNLE == nil ? nil : currentNLE)
        trimRedoSnapshots()
        return SubtitleEditHistoryRestore(subtitles: previous, nleSnapshot: previousNLE)
    }

    mutating func redo(current: [SubtitleSegment]) -> [SubtitleSegment]? {
        redo(current: current, currentNLE: nil)?.subtitles
    }

    mutating func redo(
        current: [SubtitleSegment],
        currentNLE: NLETimelineEditSnapshot?
    ) -> SubtitleEditHistoryRestore? {
        guard let next = redoSnapshots.popLast() else { return nil }
        let nextNLE = popRedoNLESnapshot()
        undoSnapshots.append(current)
        undoNLESnapshots.append(nextNLE == nil ? nil : currentNLE)
        trimUndoSnapshots()
        return SubtitleEditHistoryRestore(subtitles: next, nleSnapshot: nextNLE)
    }

    mutating func reset() {
        undoSnapshots.removeAll()
        redoSnapshots.removeAll()
        undoNLESnapshots.removeAll()
        redoNLESnapshots.removeAll()
    }

    private mutating func trimUndoSnapshots() {
        guard let limit, undoSnapshots.count > limit else { return }
        let excessCount = undoSnapshots.count - limit
        undoSnapshots.removeFirst(excessCount)
        undoNLESnapshots.removeFirst(min(excessCount, undoNLESnapshots.count))
    }

    private mutating func trimRedoSnapshots() {
        guard let limit, redoSnapshots.count > limit else { return }
        let excessCount = redoSnapshots.count - limit
        redoSnapshots.removeFirst(excessCount)
        redoNLESnapshots.removeFirst(min(excessCount, redoNLESnapshots.count))
    }

    private mutating func popUndoNLESnapshot() -> NLETimelineEditSnapshot? {
        guard !undoNLESnapshots.isEmpty else { return nil }
        return undoNLESnapshots.removeLast()
    }

    private mutating func popRedoNLESnapshot() -> NLETimelineEditSnapshot? {
        guard !redoNLESnapshots.isEmpty else { return nil }
        return redoNLESnapshots.removeLast()
    }

    private enum CodingKeys: String, CodingKey {
        case undoSnapshots
        case redoSnapshots
        case undoNLESnapshots
        case redoNLESnapshots
        case limit
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        undoSnapshots = try container.decodeIfPresent([[SubtitleSegment]].self, forKey: .undoSnapshots) ?? []
        redoSnapshots = try container.decodeIfPresent([[SubtitleSegment]].self, forKey: .redoSnapshots) ?? []
        undoNLESnapshots = try container.decodeIfPresent([NLETimelineEditSnapshot?].self, forKey: .undoNLESnapshots) ?? []
        redoNLESnapshots = try container.decodeIfPresent([NLETimelineEditSnapshot?].self, forKey: .redoNLESnapshots) ?? []
        limit = try container.decodeIfPresent(Int.self, forKey: .limit)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(undoSnapshots, forKey: .undoSnapshots)
        try container.encode(redoSnapshots, forKey: .redoSnapshots)
        try container.encode(undoNLESnapshots, forKey: .undoNLESnapshots)
        try container.encode(redoNLESnapshots, forKey: .redoNLESnapshots)
        try container.encodeIfPresent(limit, forKey: .limit)
    }
}
