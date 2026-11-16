import Combine
import TaptionBottomMenuKit

/// IPHNUX1107: which category the iPhone bottom dock has open. Session-only
/// view state (not persisted, never read by iPad or the document), owned here
/// rather than in `ContentViewModel` (editor-ui.md, iPhone portrait owners).
@MainActor
final class PhoneToolDockStore: ObservableObject {
    static let shared = PhoneToolDockStore()

    @Published private(set) var openCategory: PhoneToolCategory?

    private init() {}

    func open(_ category: PhoneToolCategory) {
        guard openCategory != category else { return }
        openCategory = category
    }

    func close() {
        guard openCategory != nil else { return }
        openCategory = nil
    }
}

extension PhoneToolDockStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \PhoneToolDockStore.openCategory,
            \PhoneToolDockStore._openCategory
        ]
    }
}
