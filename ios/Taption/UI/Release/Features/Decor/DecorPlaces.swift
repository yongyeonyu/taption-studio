import Foundation
import FinalierDecorKit

/// Public place names and illustrations only. No visit records or coordinates.
nonisolated enum DecorPlaces {
    struct Place: Sendable {
        let key: String
        let korean: String
        let english: String
        let country: String
        var template: DecorTemplate {
            let asset = "place_" + key
            return DecorTemplate(
                id: DecorEmojiPack.category + "." + asset, category: DecorEmojiPack.category,
                content: .image(DecorImageSticker(
                    source: .bundled(pack: DecorEmojiPack.pack, asset: asset), widthFraction: 0.22)),
                animation: DecorAnimation(entrance: .pop, entranceFrames: 8))
        }
    }

    struct Region: Sendable {
        let id: String
        let korean: String
        let english: String
        let entries: [Place]

        init(_ id: String, _ korean: String, _ english: String, _ records: String) {
            self.id = id
            self.korean = korean
            self.english = english
            // Avoid a large stack frame from hundreds of nested template literals.
            entries = records.split(separator: "\n").map { line in
                let fields = line.split(separator: "|", omittingEmptySubsequences: false)
                return Place(key: String(fields[0]), korean: String(fields[1]),
                             english: String(fields[2]), country: String(fields[3]))
            }
        }
    }

    static let all = regions.flatMap(\.entries)

    static func matches(region: String, query: String) -> [Place] {
        let scope = regions.first { $0.id == region }?.entries ?? all
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return scope }
        return scope.filter {
            $0.korean.localizedStandardContains(term) || $0.english.localizedStandardContains(term) ||
                $0.country.localizedStandardContains(term)
        }
    }
}
