import CoreGraphics
import Foundation

struct SubtitleTextSliceParts: Equatable, Sendable {
    let left: String
    let right: String
}

enum SubtitleTextSlice {
    static func cursor(in text: String, locationX: CGFloat, width: CGFloat) -> Int {
        let characters = Array(text)
        guard characters.count > 1 else { return characters.count }

        let ratio = max(0, min(1, locationX / max(width, 1)))
        let requestedIndex = Int((CGFloat(characters.count) * ratio).rounded())
        return characterSplitIndex(in: text, near: requestedIndex)
    }

    static func nearestSplitIndex(in text: String, near requestedIndex: Int) -> Int {
        characterSplitIndex(in: text, near: requestedIndex)
    }

    static func characterSplitIndex(in text: String, near requestedIndex: Int) -> Int {
        let characters = Array(text)
        guard characters.count > 1 else { return characters.count }

        if requestedIndex <= 1 { return 1 }
        if requestedIndex >= characters.count - 1 { return characters.count - 1 }

        return max(1, min(characters.count - 1, requestedIndex))
    }

    static func parts(in text: String, at cursor: Int) -> SubtitleTextSliceParts {
        let characters = Array(text)
        let clamped = max(0, min(characters.count, cursor))
        return SubtitleTextSliceParts(
            left: String(characters.prefix(clamped)).trimmingCharacters(in: .whitespacesAndNewlines),
            right: String(characters.dropFirst(clamped)).trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    static func separatorRatio(cursor: Int, textLength: Int) -> CGFloat {
        guard textLength > 0 else { return 0.5 }
        return max(0, min(1, CGFloat(cursor) / CGFloat(textLength)))
    }
}
