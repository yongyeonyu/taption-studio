import Combine
import FinalierDecorKit
import Foundation

/// TXTDCR1205: the user's saved stickers ("My Stickers"). They belong to the
/// app, not to one project, so a sticker made once is there in every project.
/// The file is a `DecorLibraryDocument`, the same format a sticker pack uses.
@MainActor
final class DecorLibraryStore: ObservableObject {
    static let shared = DecorLibraryStore()
    static let category = "user"

    @Published private(set) var templates: [DecorTemplate] = []
    private let fileURL: URL

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DecorLibrary", isDirectory: true)
        fileURL = base.appendingPathComponent("library.json")
        if let data = try? Data(contentsOf: fileURL),
           let document = try? DecorLibraryDocument.decode(data) {
            templates = document.templates
        }
    }

    /// Saves a sticker's look. Saving the same look twice keeps one copy.
    @discardableResult
    func add(content: DecorContent, animation: DecorAnimation) -> Bool {
        let content = content.normalized()
        let animation = animation.normalized()
        guard templates.count < DecorLibraryDocument.maximumTemplateCount,
              !templates.contains(where: { $0.content == content && $0.animation == animation }) else {
            return false
        }
        let template = DecorTemplate(
            id: "user.\(UUID().uuidString.lowercased())", category: Self.category,
            content: content, animation: animation)
        return persist([template] + templates)
    }

    @discardableResult
    func remove(_ id: String) -> Bool {
        guard templates.contains(where: { $0.id == id }) else { return false }
        return persist(templates.filter { $0.id != id })
    }

    /// The list changes only when the file was written, so what the user sees
    /// is what the next launch reads.
    private func persist(_ next: [DecorTemplate]) -> Bool {
        do {
            let data = try DecorLibraryDocument.encode(DecorLibraryDocument(templates: next))
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            templates = next
            return true
        } catch {
            return false
        }
    }
}

extension DecorLibraryStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [\DecorLibraryStore.templates, \DecorLibraryStore._templates]
    }
}
