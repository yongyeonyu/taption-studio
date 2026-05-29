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
    static let slots: [SpeakerSlot] = [
        SpeakerSlot(id: "00", name: "Speaker 1", colorHex: "#579DFF"),
        SpeakerSlot(id: "01", name: "Speaker 2", colorHex: "#75C76B"),
        SpeakerSlot(id: "02", name: "Speaker 3", colorHex: "#FF9F2F")
    ]

    static func slot(for rawSpeaker: String?) -> SpeakerSlot {
        let speakerID = normalizedID(rawSpeaker) ?? slots[0].id
        return slots.first(where: { $0.id == speakerID }) ?? slots[0]
    }

    static func normalizedID(_ rawSpeaker: String?) -> String? {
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

    static func nextSpeakerID(after rawSpeaker: String?) -> String {
        let currentID = normalizedID(rawSpeaker) ?? slots[0].id
        let currentIndex = slots.firstIndex(where: { $0.id == currentID }) ?? 0
        return slots[(currentIndex + 1) % slots.count].id
    }
}
