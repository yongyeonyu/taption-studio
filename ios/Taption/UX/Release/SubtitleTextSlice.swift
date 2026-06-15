import CoreGraphics
import Foundation

nonisolated struct SubtitleTextSliceParts: Equatable, Sendable {
    let left: String
    let right: String
}

nonisolated enum SubtitleTextSlice {
    nonisolated static func cursor(in text: String, locationX: CGFloat, width: CGFloat) -> Int {
        let characters = Array(text)
        guard !characters.isEmpty else { return 0 }

        let ratio = max(0, min(1, locationX / max(width, 1)))
        let requestedIndex = Int((CGFloat(characters.count) * ratio).rounded())
        return characterSplitIndex(in: text, near: requestedIndex)
    }

    nonisolated static func nearestSplitIndex(in text: String, near requestedIndex: Int) -> Int {
        characterSplitIndex(in: text, near: requestedIndex)
    }

    nonisolated static func characterSplitIndex(in text: String, near requestedIndex: Int) -> Int {
        let characters = Array(text)
        guard !characters.isEmpty else { return 0 }

        if requestedIndex <= 0 { return 0 }
        if requestedIndex >= characters.count { return characters.count }

        return max(0, min(characters.count, requestedIndex))
    }

    nonisolated static func parts(in text: String, at cursor: Int) -> SubtitleTextSliceParts {
        let characters = Array(text)
        let clamped = max(0, min(characters.count, cursor))
        return SubtitleTextSliceParts(
            left: String(characters.prefix(clamped)).trimmingCharacters(in: .whitespacesAndNewlines),
            right: String(characters.dropFirst(clamped)).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    nonisolated static func separatorRatio(cursor: Int, textLength: Int) -> CGFloat {
        guard textLength > 0 else { return 0.5 }
        return max(0, min(1, CGFloat(cursor) / CGFloat(textLength)))
    }
}
