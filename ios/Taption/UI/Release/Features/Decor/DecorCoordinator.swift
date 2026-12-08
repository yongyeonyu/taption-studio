import Combine
import FinalierDecorKit
import Foundation

/// TXTDCR1205 state owner for text stickers and decoration.
///
/// Holds the project's decoration document, the saved baseline and the
/// selection. Values and rules live in `FinalierDecorKit`; drawing lives in
/// `FinalierDecorRenderKit`. Undo, autosave and persistence reach this owner
/// only through `ContentViewModel+Decor`.
@MainActor
final class DecorCoordinator: ObservableObject {
    @Published private(set) var document = DecorDocument()
    @Published var selectedItemID: String?
    /// A change in progress (drag, pinch, slider) shown on the video before it
    /// is committed. nil when nothing is being adjusted.
    @Published private(set) var liveItem: DecorItem?
    private(set) var savedDocument = DecorDocument()

    var hasUnsavedChanges: Bool { document != savedDocument }

    var selectedItem: DecorItem? {
        guard let selectedItemID else { return nil }
        if let liveItem, liveItem.id == selectedItemID { return liveItem }
        return document.items.first { $0.id == selectedItemID }
    }

    /// The document as it is drawn right now: the committed document with the
    /// in-progress change applied.
    var presentedDocument: DecorDocument {
        guard let liveItem, let index = document.items.firstIndex(where: { $0.id == liveItem.id }) else {
            return document
        }
        var presented = document
        presented.items[index] = liveItem
        return presented
    }

    /// A project was opened or closed: its decoration replaces the previous one.
    func load(_ document: DecorDocument) {
        self.document = document
        savedDocument = document
        selectedItemID = nil
        liveItem = nil
    }

    /// Replaces the document after an edit, an Undo or a Redo.
    func replace(_ document: DecorDocument) {
        self.document = document
        liveItem = nil
        if let selectedItemID, !document.items.contains(where: { $0.id == selectedItemID }) {
            self.selectedItemID = nil
        }
    }

    func markSaved(_ document: DecorDocument) {
        savedDocument = document
    }

    /// Shows a change every input frame without touching the document.
    func preview(_ item: DecorItem) {
        guard document.items.contains(where: { $0.id == item.id }) else { return }
        liveItem = item
    }

    func cancelPreview() {
        liveItem = nil
    }
}

extension DecorCoordinator {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \DecorCoordinator.document,
            \DecorCoordinator._document,
            \DecorCoordinator.selectedItemID,
            \DecorCoordinator._selectedItemID,
            \DecorCoordinator.liveItem,
            \DecorCoordinator._liveItem,
        ]
    }
}
