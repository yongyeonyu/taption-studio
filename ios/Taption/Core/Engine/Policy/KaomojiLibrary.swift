import Foundation

/// Owner 2026-11-25 (`KAO1125A01`, bridge `kaomoji-picker`): "카오모지 이거
/// 좋다. 싹 다 검색해가지고 자막에 바로 추가할 수 있게 사용자가".
///
/// The bundled `KaomojiLibrary.json` (v2, single-line items only) grouped by
/// category, with Korean search tags. A kaomoji is inserted as ordinary
/// subtitle text, so it needs no project schema and survives SRT export and
/// import. Data: fontvibe-kaomoji, CC BY 4.0 (attribution in the third-party
/// notices).
nonisolated struct KaomojiLibrary: Equatable, Sendable {
    struct Item: Equatable, Sendable, Hashable, Decodable {
        let text: String
        let tags: [String]
    }

    struct Category: Equatable, Sendable, Identifiable, Decodable {
        let id: String
        /// Korean name from the data file; the UI shows the catalog copy
        /// `kaomoji.category.<id>` instead.
        let name: String
        let items: [Item]

        var localizationKey: String { "kaomoji.category.\(id)" }
    }

    static let resourceName = "KaomojiLibrary"

    /// The app bundle's library, decoded once on first use (~40 KB).
    static let bundled: KaomojiLibrary? = load()

    let version: Int
    let categories: [Category]

    var itemCount: Int { categories.reduce(0) { $0 + $1.items.count } }

    private struct File: Decodable {
        let version: Int
        let categories: [Category]
    }

    /// Decodes the data file. Empty texts, items inserting a line break (a
    /// multi-line item would not survive the SRT line rules) and empty
    /// categories are dropped.
    static func decode(_ data: Data) throws -> KaomojiLibrary {
        let file = try JSONDecoder().decode(File.self, from: data)
        let categories = file.categories.compactMap { category -> Category? in
            let items = category.items.filter(isInsertable)
            guard !items.isEmpty else { return nil }
            return Category(id: category.id, name: category.name, items: items)
        }
        return KaomojiLibrary(version: file.version, categories: categories)
    }

    static func load(bundle: Bundle = .main) -> KaomojiLibrary? {
        guard let url = bundle.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? decode(data)
    }

    static func isInsertable(_ item: Item) -> Bool {
        !item.text.trimmingCharacters(in: .whitespaces).isEmpty
            && item.text.rangeOfCharacter(from: .newlines) == nil
    }

    /// Items to show for a query. An empty query lists `categoryID` (or every
    /// category). Otherwise every category is searched: each whitespace-
    /// separated term must match a tag, the kaomoji itself, or the category's
    /// displayed or data name. Duplicates keep their first position.
    func items(
        matching query: String,
        in categoryID: String?,
        categoryDisplayName: (Category) -> String = { $0.name }
    ) -> [Item] {
        let terms = query
            .split(whereSeparator: \.isWhitespace)
            .map { Self.normalized(String($0)) }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        var result: [Item] = []
        if terms.isEmpty {
            for category in categories where categoryID == nil || category.id == categoryID {
                for item in category.items where seen.insert(item.text).inserted {
                    result.append(item)
                }
            }
            return result
        }
        for category in categories {
            let categoryNames = [category.name, categoryDisplayName(category)].map(Self.normalized)
            for item in category.items {
                let haystack = item.tags.map(Self.normalized) + [Self.normalized(item.text)] + categoryNames
                let matches = terms.allSatisfy { term in haystack.contains { $0.contains(term) } }
                if matches, seen.insert(item.text).inserted {
                    result.append(item)
                }
            }
        }
        return result
    }

    /// Every item carrying exactly `tag`, in every category, in library order.
    func items(taggedWith tag: String) -> [Item] {
        var seen = Set<String>()
        return categories.flatMap(\.items).filter { item in
            item.tags.contains(tag) && seen.insert(item.text).inserted
        }
    }

    /// The category's tags by how many of its items carry them; ties keep the
    /// first appearance.
    func popularTags(in categoryID: String, limit: Int) -> [String] {
        guard limit > 0, let category = categories.first(where: { $0.id == categoryID }) else {
            return []
        }
        var counts: [String: Int] = [:]
        var order: [String] = []
        for tag in category.items.flatMap(\.tags) {
            if counts[tag] == nil { order.append(tag) }
            counts[tag, default: 0] += 1
        }
        let firstIndex = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return order
            .sorted { lhs, rhs in
                let (l, r) = (counts[lhs, default: 0], counts[rhs, default: 0])
                return l != r ? l > r : firstIndex[lhs, default: 0] < firstIndex[rhs, default: 0]
            }
            .prefix(limit)
            .map { $0 }
    }

    private static func normalized(_ value: String) -> String {
        value.precomposedStringWithCanonicalMapping.lowercased()
    }
}

/// `KAO1125A01`: where bundled kaomoji sit inside caption text, so the checks
/// written for ordinary prose (the bracket warning, the ellipsis hygiene rule)
/// leave a picked kaomoji alone. Only the bundled items are recognised; a
/// bracket the user typed is still ordinary text.
nonisolated enum KaomojiTextProtection {
    /// Bundled kaomoji, longest first so a short item never claims part of a
    /// longer one.
    static let bundledLongestFirst: [String] = longestFirst(
        KaomojiLibrary.bundled?.categories.flatMap(\.items).map(\.text) ?? []
    )

    static func longestFirst(_ texts: [String]) -> [String] {
        texts.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
    }

    /// Non-overlapping ranges of `kaomoji` in `text`, in text order.
    static func ranges(
        in text: String,
        kaomoji: [String] = bundledLongestFirst
    ) -> [Range<String.Index>] {
        guard !text.isEmpty else { return [] }
        var claimed: [Range<String.Index>] = []
        for item in kaomoji {
            var searchStart = text.startIndex
            while searchStart < text.endIndex,
                  let found = text.range(of: item, options: .literal, range: searchStart..<text.endIndex) {
                if !claimed.contains(where: { $0.overlaps(found) }) {
                    claimed.append(found)
                }
                searchStart = found.upperBound
            }
        }
        return claimed.sorted { $0.lowerBound < $1.lowerBound }
    }

    /// `text` without its kaomoji.
    static func removingKaomoji(
        from text: String,
        kaomoji: [String] = bundledLongestFirst
    ) -> String {
        mapOutsideKaomoji(text, kaomoji: kaomoji, kaomojiReplacement: { _ in "" }, transform: { $0 })
    }

    /// Applies `transform` to each stretch of `text` between kaomoji and
    /// keeps the kaomoji themselves unchanged.
    static func mapOutsideKaomoji(
        _ text: String,
        kaomoji: [String] = bundledLongestFirst,
        transform: (String) -> String
    ) -> String {
        mapOutsideKaomoji(text, kaomoji: kaomoji, kaomojiReplacement: { String($0) }, transform: transform)
    }

    private static func mapOutsideKaomoji(
        _ text: String,
        kaomoji: [String],
        kaomojiReplacement: (Substring) -> String,
        transform: (String) -> String
    ) -> String {
        let found = ranges(in: text, kaomoji: kaomoji)
        guard !found.isEmpty else { return transform(text) }
        var out = ""
        var cursor = text.startIndex
        for range in found {
            if cursor < range.lowerBound {
                out += transform(String(text[cursor..<range.lowerBound]))
            }
            out += kaomojiReplacement(text[range])
            cursor = range.upperBound
        }
        if cursor < text.endIndex {
            out += transform(String(text[cursor...]))
        }
        return out
    }
}
