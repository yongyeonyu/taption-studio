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
    private(set) var linkRevision = 0
    @Published private(set) var document = DecorDocument() {
        didSet { linkRevision &+= 1 }
    }
    @Published var selectedItemID: String? {
        didSet {
            // Selecting an item (a tap, or a sticker that was just added)
            // replaces the add menu with that item's menu.
            if selectedItemID != oldValue { cancelCanvasPreview() }
            if selectedItemID != nil, isAddMenuPresented { isAddMenuPresented = false }
        }
    }
    /// EMOCNV1209: the add menu of the Emoticon Canvas is open.
    @Published var isAddMenuPresented = false
    /// A change in progress (drag, pinch, slider) shown on the video before it
    /// is committed. nil when nothing is being adjusted.
    @Published private var editorPreview: DecorItem?
    // A preview transform changes no timeline geometry or side-panel value.
    // Notify the drawing surfaces directly instead of rebuilding those views.
    private var canvasPreview: DecorItem?
    let canvasTransformChanged = PassthroughSubject<Void, Never>()
    var liveItem: DecorItem? { canvasPreview ?? editorPreview }

    func previewTransform(_ item: DecorItem) {
        guard selectedItemID == item.id else { return }
        canvasPreview = item
        canvasTransformChanged.send()
    }

    func cancelCanvasPreview() {
        guard canvasPreview != nil else { return }
        canvasPreview = nil
        canvasTransformChanged.send()
    }

    // Keep typing independent of slider and transform previews. A draft
    // changes only the rendered words, never the item sent to Undo/export.
    struct TextDraft {
        let itemID: String
        let text: String
    }

    private(set) var textDraft: TextDraft?
    let canvasTextChanged = PassthroughSubject<Void, Never>()

    func previewStickerText(_ text: String, for id: String) {
        guard selectedItemID == id, let item = selectedItem, case .text = item.content else { return }
        if let draft = textDraft, draft.itemID == id, draft.text.utf8.elementsEqual(text.utf8) { return }
        textDraft = TextDraft(itemID: id, text: text)
        canvasTextChanged.send()
    }

    /// On a selection change the field still belongs to the previous item.
    /// Consume its draft once even if focus loss and dismissal both fire.
    @discardableResult
    func takeTextDraft(for id: String) -> TextDraft? {
        guard let draft = textDraft, draft.itemID == id else { return nil }
        textDraft = nil
        canvasTextChanged.send()
        return draft
    }

    func canvasItem(_ item: DecorItem) -> DecorItem {
        guard let draft = textDraft, draft.itemID == item.id, case .text(var sticker) = item.content else {
            return item
        }
        var preview = item
        sticker.text = draft.text
        preview.content = .text(sticker)
        // A fade or per-letter reveal can hide all text at the playhead.
        // Suppress it only in the preview while typing.
        preview.animation = .none
        return preview
    }

    private(set) var savedDocument = DecorDocument()

    // The mounted pad owns uncommitted ink. No document, history or save
    // publication is needed when a sample arrives.
    weak var handwritingPad: DecorHandwritingCanvasUIView?
    let inkChanged = PassthroughSubject<Void, Never>()
    let handwritingSessionEnded = PassthroughSubject<Void, Never>()

    func detachHandwritingPad() {
        handwritingPad = nil
        inkChanged.send()
    }

    var hasUnsavedChanges: Bool { document != savedDocument }

    /// What is shown where the subtitle editor is (EMOCNV1209).
    enum EditorPanel: Equatable { case add, edit }

    /// nil shows the subtitle list.
    var editorPanel: EditorPanel? {
        if isAddMenuPresented { return .add }
        return selectedItem != nil ? .edit : nil
    }

    /// Back goes one level at a time, including when a timeline tap opened the editor directly.
    func closeEditorPanel() {
        isAddMenuPresented = editorPanel == .edit
        selectedItemID = nil
    }

    var selectedItem: DecorItem? {
        guard let selectedItemID else { return nil }
        if let liveItem, liveItem.id == selectedItemID { return liveItem }
        return document.items.first { $0.id == selectedItemID }
    }

    /// The document as it is drawn right now: the committed document with the
    /// in-progress change applied.
    private(set) var reorderPreview: DecorDocument?

    func previewReorder(_ document: DecorDocument?) {
        guard document != nil || reorderPreview != nil else { return }
        reorderPreview = document
        objectWillChange.send()
    }

    var presentedDocument: DecorDocument {
        if let reorderPreview { return reorderPreview }
        guard liveItem != nil || textDraft != nil else { return document }
        var presented = document
        if let liveItem, let index = presented.items.firstIndex(where: { $0.id == liveItem.id }) {
            presented.items[index] = liveItem
        }
        if let draft = textDraft, let index = presented.items.firstIndex(where: { $0.id == draft.itemID }) {
            presented.items[index] = canvasItem(presented.items[index])
        }
        return presented
    }

    /// A project was opened or closed: its decoration replaces the previous one.
    func load(_ document: DecorDocument) {
        reorderPreview = nil
        textDraft = nil
        detachHandwritingPad()
        DecorHandwritingSoundPlayer.shared.stopAll()
        handwritingSessionEnded.send()
        self.document = document
        savedDocument = document
        selectedItemID = nil
        isAddMenuPresented = false
        cancelCanvasPreview()
        editorPreview = nil
    }

    /// Replaces the document after an edit, an Undo or a Redo.
    func replace(_ document: DecorDocument) {
        reorderPreview = nil
        // A style or position change keeps the current draft. A deletion,
        // Undo or Redo replacing the words must not be overwritten on blur.
        if let draft = textDraft {
            func words(in document: DecorDocument) -> String? {
                guard let item = document.items.first(where: { $0.id == draft.itemID }),
                      case .text(let sticker) = item.content else { return nil }
                return sticker.text
            }
            if words(in: self.document) != words(in: document) { textDraft = nil }
        }
        self.document = document
        cancelCanvasPreview()
        editorPreview = nil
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
        cancelCanvasPreview()
        editorPreview = item
    }

    func cancelPreview() {
        cancelCanvasPreview()
        editorPreview = nil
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
            \DecorCoordinator.editorPreview,
            \DecorCoordinator._editorPreview,
            \DecorCoordinator.isAddMenuPresented,
            \DecorCoordinator._isAddMenuPresented,
        ]
    }
}
