import Foundation

nonisolated struct SubtitleEditHistory: Equatable, Codable, Sendable {
    private(set) var undoSnapshots: [[SubtitleSegment]] = []
    private(set) var redoSnapshots: [[SubtitleSegment]] = []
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

    mutating func registerChange(before: [SubtitleSegment], after: [SubtitleSegment]) {
        guard before != after else { return }
        undoSnapshots.append(before)
        trimUndoSnapshots()
        redoSnapshots.removeAll()
    }

    mutating func undo() -> [SubtitleSegment]? {
        undoSnapshots.popLast()
    }

    mutating func undo(current: [SubtitleSegment]) -> [SubtitleSegment]? {
        guard let previous = undoSnapshots.popLast() else { return nil }
        redoSnapshots.append(current)
        trimRedoSnapshots()
        return previous
    }

    mutating func redo(current: [SubtitleSegment]) -> [SubtitleSegment]? {
        guard let next = redoSnapshots.popLast() else { return nil }
        undoSnapshots.append(current)
        trimUndoSnapshots()
        return next
    }

    mutating func reset() {
        undoSnapshots.removeAll()
        redoSnapshots.removeAll()
    }

    private mutating func trimUndoSnapshots() {
        guard let limit, undoSnapshots.count > limit else { return }
        undoSnapshots.removeFirst(undoSnapshots.count - limit)
    }

    private mutating func trimRedoSnapshots() {
        guard let limit, redoSnapshots.count > limit else { return }
        redoSnapshots.removeFirst(redoSnapshots.count - limit)
    }
}
