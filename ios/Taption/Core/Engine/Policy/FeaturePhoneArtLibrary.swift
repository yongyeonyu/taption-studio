import Foundation

/// `FEAT-030` (`ART1125A01`): the bundled feature-phone multi-line arts
/// (`FeaturePhoneArt.json`), grouped by category with Korean search tags. Art
/// is inserted as ordinary subtitle text, so it adds no project schema.
nonisolated struct FeaturePhoneArtLibrary: Equatable, Sendable {
    struct Item: Equatable, Sendable, Identifiable, Decodable {
        let name: String
        let lines: [String]
        let tags: [String]

        var id: String { name }
        var text: String { lines.joined(separator: "\n") }
    }

    struct Category: Equatable, Sendable, Identifiable, Decodable {
        let id: String
        /// Korean name from the data file; the UI shows the catalog copy
        /// `art.category.<id>` instead.
        let name: String
        let items: [Item]

        var localizationKey: String { "art.category.\(id)" }
    }

    static let resourceName = "FeaturePhoneArt"

    static let bundled: FeaturePhoneArtLibrary? = load()

    let categories: [Category]
    /// Every art line, so ordinary captions are rejected before any matching.
    let allLines: Set<String>

    var items: [Item] { categories.flatMap(\.items) }

    init(categories: [Category]) {
        self.categories = categories
        allLines = Set(categories.flatMap(\.items).flatMap(\.lines))
    }

    private struct File: Decodable {
        let categories: [Category]
    }

    static func decode(_ data: Data) throws -> FeaturePhoneArtLibrary {
        let file = try JSONDecoder().decode(File.self, from: data)
        return FeaturePhoneArtLibrary(categories: file.categories.filter { !$0.items.isEmpty })
    }

    static func load(bundle: Bundle = .main) -> FeaturePhoneArtLibrary? {
        guard let url = bundle.url(forResource: resourceName, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? decode(data)
    }

    func items(in categoryID: String?) -> [Item] {
        categories.filter { categoryID == nil || $0.id == categoryID }.flatMap(\.items)
    }

    /// `KAOSRC1208`: arts whose name, tags or category name (data or
    /// displayed) contain every term of `query`, in every category.
    func items(
        matching query: String,
        categoryDisplayName: (Category) -> String = { $0.name }
    ) -> [Item] {
        let terms = PickerSearchText.terms(query)
        guard !terms.isEmpty else { return items }
        return categories.flatMap { category in
            category.items.filter { item in
                PickerSearchText.matches(
                    terms: terms,
                    fields: [item.name] + item.tags + [category.name, categoryDisplayName(category)]
                )
            }
        }
    }

    /// A tag searches every category.
    func items(taggedWith tag: String) -> [Item] {
        items.filter { $0.tags.contains(tag) }
    }

    /// The category's tags by how many of its arts carry them; ties keep the
    /// first appearance.
    func popularTags(in categoryID: String, limit: Int) -> [String] {
        var counts: [String: Int] = [:]
        var order: [String] = []
        for tag in items(in: categoryID).flatMap(\.tags) {
            if counts[tag] == nil { order.append(tag) }
            counts[tag, default: 0] += 1
        }
        return order.enumerated()
            .sorted { lhs, rhs in
                let (l, r) = (counts[lhs.element, default: 0], counts[rhs.element, default: 0])
                return l != r ? l > r : lhs.offset < rhs.offset
            }
            .prefix(max(0, limit))
            .map(\.element)
    }
}

/// Which captions are text art, and how their whitespace is treated. A caption
/// is art when a run of its lines equals a bundled art, with at most one line
/// changed. Nothing is stored on the segment, so the answer survives saving,
/// duplication and SRT round trips of the same lines.
nonisolated enum FeaturePhoneArtPolicy {
    static func isArt(
        _ text: String,
        library: FeaturePhoneArtLibrary? = FeaturePhoneArtLibrary.bundled
    ) -> Bool {
        // Cheap exit for ordinary one- and two-line captions.
        guard let library,
              text.utf8.lazy.filter({ $0 == 0x0A || $0 == 0x0D || $0 == 0xE2 }).prefix(2).count == 2 else {
            return false
        }
        let lines = SubtitleMultilineTextPolicy.normalizedLineBreaks(text)
            .components(separatedBy: "\n")
            .map(trimmingLineEnd)
        guard lines.count >= 3,
              lines.filter(library.allLines.contains).count >= 2 else { return false }
        for art in library.items where art.lines.count <= lines.count {
            for start in 0...(lines.count - art.lines.count) {
                let matches = art.lines.indices.filter { lines[start + $0] == art.lines[$0] }.count
                if matches >= max(2, art.lines.count - 1) { return true }
            }
        }
        return false
    }

    /// `ARTWRP1209`: which of a caption's display lines belong to a bundled
    /// art (one edited line allowed, as in `isArt`). The other lines are
    /// ordinary text, which may wrap instead of shrinking the whole caption.
    static func artLineIndices(
        in lines: [String],
        library: FeaturePhoneArtLibrary? = FeaturePhoneArtLibrary.bundled
    ) -> Set<Int> {
        guard let library else { return [] }
        let trimmed = lines.map(trimmingLineEnd)
        var found = Set<Int>()
        for art in library.items where art.lines.count <= trimmed.count {
            for start in 0...(trimmed.count - art.lines.count) {
                let matches = art.lines.indices.filter { trimmed[start + $0] == art.lines[$0] }.count
                if matches >= max(2, art.lines.count - 1) {
                    found.formUnion(start..<(start + art.lines.count))
                }
            }
        }
        return found
    }

    static func trimmingLineEnd(_ line: String) -> String {
        var end = line.endIndex
        while end > line.startIndex {
            let previous = line.index(before: end)
            guard line[previous].isWhitespace else { break }
            end = previous
        }
        return String(line[..<end])
    }

    /// The display form of a caption: ordinary text is trimmed on both ends;
    /// art keeps the indentation of its first line.
    static func displayTrimmed(_ text: String) -> String {
        guard isArt(text) else { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var lines = SubtitleMultilineTextPolicy.normalizedLineBreaks(text).components(separatedBy: "\n")
        while let first = lines.first, trimmingLineEnd(first).isEmpty { lines.removeFirst() }
        while let last = lines.last, trimmingLineEnd(last).isEmpty { lines.removeLast() }
        if let last = lines.popLast() { lines.append(trimmingLineEnd(last)) }
        return lines.joined(separator: "\n")
    }

    /// The text to insert at `selection` so the art starts and ends on its own
    /// lines. `nil` when the caption would exceed the explicit line limit, which
    /// would otherwise join the last art lines.
    static func insertionSnippet(
        _ artLines: [String],
        into text: String,
        selection: NSRange
    ) -> String? {
        let source = text as NSString
        guard !artLines.isEmpty,
              selection.location >= 0, selection.length >= 0,
              selection.location <= source.length,
              selection.length <= source.length - selection.location else { return nil }
        let before = source.substring(to: selection.location)
        let after = source.substring(from: selection.location + selection.length)
        var snippet = artLines.joined(separator: "\n")
        if !before.isEmpty, !before.hasSuffix("\n") { snippet = "\n" + snippet }
        if !after.isEmpty, !after.hasPrefix("\n") { snippet += "\n" }
        guard SubtitleMultilineTextPolicy.canReplace(range: selection, in: text, with: snippet) else {
            return nil
        }
        return snippet
    }
}
