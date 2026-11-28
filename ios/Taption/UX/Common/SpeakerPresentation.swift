import CoreGraphics
import Foundation

struct SpeakerSlot: Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let colorHex: String

    var shortLabel: String {
        guard let offset = SpeakerPresentation.slots.firstIndex(where: { $0.id == id }) else {
            return "SP"
        }
        return "S\(offset + 1)"
    }
}

enum SpeakerPresentation {
    nonisolated static let slots: [SpeakerSlot] = [
        SpeakerSlot(id: "00", name: "Speaker 1", colorHex: "#579DFF"),
        SpeakerSlot(id: "01", name: "Speaker 2", colorHex: "#75C76B"),
        SpeakerSlot(id: "02", name: "Speaker 3", colorHex: "#FF9F2F"),
        SpeakerSlot(id: "03", name: "Speaker 4", colorHex: "#D682FF")
    ]

    /// Slots a user can reach by tapping the row badge, and the slots the style
    /// menu customizes.
    ///
    /// This is deliberately `slots` itself, not a prefix of it. When the
    /// diarization cap went 3 -> 4 the fourth slot already had a color, a
    /// white-mode chrome variant, an SRT color-map entry and a badge-picker row,
    /// but the tap cycle and the style menu still stopped at three — so a row the
    /// engine assigned to S4 jumped to S2 on the first tap and could never be
    /// styled. Any future slot must join here in the same commit that adds it;
    /// `speakerDirectAssignmentCoversEveryPresentationSlot()` fails otherwise.
    nonisolated static let directAssignmentSlots: [SpeakerSlot] = slots
    nonisolated static let noneLabel = "None"
    nonisolated static let srtColorMapByHex: [String: String] = Dictionary(
        uniqueKeysWithValues: slots.map { slot in
            (SRTSpeakerColorCodec.normalizedColorHex(slot.colorHex), slot.id)
        }
    )

    nonisolated static func slot(for rawSpeaker: String?) -> SpeakerSlot {
        let speakerID = normalizedID(rawSpeaker) ?? slots[0].id
        return slots.first(where: { $0.id == speakerID }) ?? slots[0]
    }

    nonisolated static func slotIfKnown(for rawSpeaker: String?) -> SpeakerSlot? {
        guard let speakerID = normalizedID(rawSpeaker) else { return nil }
        return slots.first(where: { $0.id == speakerID })
    }

    nonisolated static func normalizedID(_ rawSpeaker: String?) -> String? {
        guard let rawSpeaker else { return nil }
        let trimmed = rawSpeaker.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowercased = trimmed.lowercased()
        if let slot = slots.first(where: { $0.id == lowercased || $0.id == trimmed }) {
            return slot.id
        }
        if lowercased.hasPrefix("speaker") || lowercased.hasPrefix("spk") || lowercased.hasPrefix("s") {
            let digits = lowercased.filter(\.isNumber)
            if let number = Int(digits), (1...slots.count).contains(number) {
                return slots[number - 1].id
            }
        }
        if let number = Int(trimmed), (0..<slots.count).contains(number) {
            return slots[number].id
        }
        return nil
    }

    nonisolated static func nextSpeakerID(after rawSpeaker: String?) -> String {
        let currentID = normalizedID(rawSpeaker) ?? directAssignmentSlots[0].id
        let currentIndex = directAssignmentSlots.firstIndex(where: { $0.id == currentID }) ?? 0
        return directAssignmentSlots[(currentIndex + 1) % directAssignmentSlots.count].id
    }

    nonisolated static func nextLineSpeakerID(after rawSpeaker: String?) -> String? {
        let ordered = [nil] + directAssignmentSlots.map(\.id)
        let currentID = normalizedStoredSpeaker(rawSpeaker).flatMap(normalizedID)
        let currentIndex = ordered.firstIndex(where: { $0 == currentID }) ?? 0
        return ordered[(currentIndex + 1) % ordered.count]
    }

    nonisolated static func normalizedStoredSpeaker(_ rawSpeaker: String?) -> String? {
        guard let rawSpeaker else { return nil }
        let trimmed = rawSpeaker.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    nonisolated static func speakerID(forColorHex rawValue: String?) -> String? {
        let normalized = SRTSpeakerColorCodec.normalizedColorHex(rawValue)
        guard !normalized.isEmpty else { return nil }
        return srtColorMapByHex[normalized]
    }

    nonisolated static func colorHex(for rawSpeaker: String?) -> String? {
        slotIfKnown(for: rawSpeaker)?.colorHex
    }

    nonisolated static func normalizedLineAssignments(_ assignments: [String?]) -> [String?] {
        let normalized = assignments.map { normalizedStoredSpeaker($0) }
        guard let lastSpeakerIndex = normalized.lastIndex(where: { $0 != nil }) else {
            return []
        }
        return Array(normalized.prefix(through: lastSpeakerIndex))
    }

    nonisolated static func lineAssignments(
        storedAssignments: [String?]?,
        fallbackSpeaker: String?,
        lineCount: Int
    ) -> [String?] {
        let resolvedLineCount = max(1, lineCount)
        if let storedAssignments {
            let normalized = normalizedLineAssignments(storedAssignments)
            if !normalized.isEmpty {
                var resolved = Array(normalized.prefix(resolvedLineCount))
                if resolved.count < resolvedLineCount {
                    resolved.append(contentsOf: repeatElement(nil, count: resolvedLineCount - resolved.count))
                }
                return resolved
            }
        }

        let fallbackSpeaker = normalizedStoredSpeaker(fallbackSpeaker)
        return Array(repeating: fallbackSpeaker, count: resolvedLineCount)
    }
}

enum SubtitleEditorSpeakerLaneLayout {
    nonisolated static let subtitleEditorDisplayMaxLineCount = 20
    nonisolated static let phoneSubtitleEditorDisplayMaxLineCount = 3

    nonisolated static func displayMaxLineCount(isPhone: Bool) -> Int {
        isPhone ? phoneSubtitleEditorDisplayMaxLineCount : subtitleEditorDisplayMaxLineCount
    }

    /// Owner 2026-11-28 (SPKLAN1128): the row's displayed text trims leading
    /// and trailing blank lines (`SubtitleLineDisplayPolicy.normalizedText`),
    /// so the speaker lane must not draw a badge for them either — otherwise
    /// a trailing newline left a second, clipped "--" badge under the first.
    /// Returns the raw explicit-line indexes that stay visible; the indexes
    /// still address `speakerLineAssignments` of the untrimmed text.
    nonisolated static func visibleExplicitLineIndexes(for text: String) -> Range<Int> {
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .components(separatedBy: "\n")
        let isBlank: (String) -> Bool = {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard let first = lines.firstIndex(where: { !isBlank($0) }),
              let last = lines.lastIndex(where: { !isBlank($0) }) else {
            return 0..<1
        }
        return first..<(last + 1)
    }

    /// `visibleExplicitLineIndexes(for:)` clamped to the resolved assignment
    /// array (`assignmentCount` is at least 1 for every resolved row).
    nonisolated static func visibleAssignmentIndexes(
        for text: String,
        assignmentCount: Int
    ) -> Range<Int> {
        guard assignmentCount > 0 else { return 0..<0 }
        let range = visibleExplicitLineIndexes(for: text)
        let lower = min(range.lowerBound, assignmentCount - 1)
        return lower..<max(lower + 1, min(range.upperBound, assignmentCount))
    }

    nonisolated static func timeTagColumnWidth(
        fontSize: CGFloat,
        hidesCentiseconds: Bool,
        visibleCellCount: Int = 2
    ) -> CGFloat {
        // The two-cell arithmetic is pinned by layout tests — keep it
        // byte-identical. Owner B2 follow-up: with only one time cell rendered
        // (end time hidden) the full two-cell column left a dead gap, so the
        // width now follows how many cells actually render.
        guard visibleCellCount == 1 else {
            let textUnits: CGFloat = hidesCentiseconds ? 6.0 : 9.4
            return max(112, ceil(fontSize * textUnits + 28))
        }
        let textUnits: CGFloat = hidesCentiseconds ? 3.0 : 4.7
        return max(56, ceil(fontSize * textUnits + 14))
    }

    nonisolated static func speakerIconWidth(fontSize: CGFloat) -> CGFloat {
        max(30, ceil(fontSize * 1.95))
    }

    nonisolated static func speakerIconLaneWidth(fontSize: CGFloat) -> CGFloat {
        speakerIconWidth(fontSize: fontSize)
    }

    nonisolated static func subtitleLineHeight(fontSize: CGFloat) -> CGFloat {
        max(18, ceil(fontSize * 1.22))
    }
}
