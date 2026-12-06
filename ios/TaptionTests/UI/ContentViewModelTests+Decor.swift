import FinalierDecorKit
import FinalierProjectFormatKit
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// TXTDCR1205: decoration is its own undoable, saved part of a project and
/// never changes the captions.
extension ContentViewModelTests {
    private func decorModel() -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "표현을", speaker: "S1"),
            SubtitleSegment(index: 2, start: 2.5, end: 4, text: "그대로"),
        ]
        return model
    }

    private func sticker(_ text: String) -> DecorContent {
        .text(DecorTextSticker(text: text))
    }

    @Test func addingADecorItemIsOneUndoStepAndLeavesCaptionsAlone() {
        let model = decorModel()
        let captions = model.subtitles
        #expect(!model.canUndoSubtitleEdit)
        #expect(!model.decor.hasUnsavedChanges)

        let id = model.addDecorItem(content: sticker("와!"), startFrame: 0, frameCount: 30)

        #expect(model.decor.document.items.map(\.id) == [id])
        #expect(model.decor.selectedItemID == id)
        #expect(model.subtitles == captions)
        #expect(model.decor.hasUnsavedChanges)
        #expect(model.hasUnsavedPersistenceMetadataChanges)
        #expect(model.canUndoSubtitleEdit)
        #expect(model.subtitleEditHistory.undoCount == 1)

        #expect(model.undoSubtitleEdit())
        #expect(model.decor.document.items.isEmpty)
        #expect(model.decor.selectedItemID == nil)
        #expect(!model.decor.hasUnsavedChanges)
        #expect(model.subtitles == captions)

        #expect(model.redoSubtitleEdit())
        #expect(model.decor.document.items.map(\.id) == [id])
    }

    @Test func aDragPreviewChangesNothingUntilItIsCommitted() throws {
        let model = decorModel()
        let id = model.addDecorItem(content: sticker("와!"), startFrame: 0, frameCount: 30)
        let undoCount = model.subtitleEditHistory.undoCount
        var moved = try #require(model.decor.selectedItem)
        moved.transform.centerX = 0.25

        // Every input frame is shown, but the document and Undo wait.
        model.decor.preview(moved)
        #expect(model.decor.presentedDocument.items[0].transform.centerX == 0.25)
        #expect(model.decor.document.items[0].transform.centerX == 0.5)
        #expect(model.subtitleEditHistory.undoCount == undoCount)

        model.decorCanvasBinding.onCommit(moved)
        #expect(model.decor.document.items[0].transform.centerX == 0.25)
        #expect(model.decor.liveItem == nil)
        #expect(model.subtitleEditHistory.undoCount == undoCount + 1)

        #expect(model.undoSubtitleEdit())
        #expect(model.decor.document.items[0].transform.centerX == 0.5)
        #expect(model.decor.document.items[0].id == id)

        // Committing what is already there registers nothing.
        let count = model.subtitleEditHistory.undoCount
        model.decorCanvasBinding.onCommit(model.decor.document.items[0])
        #expect(model.subtitleEditHistory.undoCount == count)
    }

    @Test func duplicateRestackAndRemoveEachUndoSeparately() throws {
        let model = decorModel()
        let first = model.addDecorItem(content: sticker("하나"), startFrame: 0, frameCount: 30)
        let second = try #require(model.duplicateDecorItem(first))
        #expect(model.decor.document.items.count == 2)
        #expect(model.decor.selectedItemID == second)
        let layers = Dictionary(uniqueKeysWithValues: model.decor.document.items.map { ($0.id, $0.layer) })
        #expect(layers[second]! > layers[first]!)

        model.restackDecorItem(first, .toFront)
        let restacked = Dictionary(uniqueKeysWithValues: model.decor.document.items.map { ($0.id, $0.layer) })
        #expect(restacked[first]! > restacked[second]!)

        model.removeDecorItem(second)
        #expect(model.decor.document.items.map(\.id) == [first])
        #expect(model.decor.selectedItemID == nil)

        #expect(model.undoSubtitleEdit())
        #expect(model.decor.document.items.count == 2)
        #expect(model.undoSubtitleEdit())
        let undone = Dictionary(uniqueKeysWithValues: model.decor.document.items.map { ($0.id, $0.layer) })
        #expect(undone[second]! > undone[first]!)
    }

    @Test func decorRoundTripsThroughTheProjectAndOldProjectsHaveNone() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Decor-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let projectURL = root.appendingPathComponent("Project.finalier")
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        let line = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let item = DecorItem(
            id: "sticker-1", startFrame: 3, endFrameExclusive: 45, layer: 2,
            transform: DecorTransform(centerX: 0.3, centerY: 0.7, scale: 1.5, rotationDegrees: 12),
            content: sticker("와!")
        ).normalized()

        func save(_ document: DecorDocument) throws {
            _ = try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
                destinationURL: projectURL,
                subtitles: [line],
                clips: [],
                fps: 30,
                totalFrames: 60,
                environment: .empty,
                styleSettings: .desktopDefault,
                decorDocument: document
            ))
        }

        try save(DecorDocument(items: [item]))
        let opened = try FinalierProjectStore.open(url: projectURL)
        let state = FinalierDocumentMapper.assetState(
            from: opened.decoded,
            subtitleTypingEffect: opened.subtitleTypingEffect,
            decorDocument: opened.decorDocument
        )
        #expect(state.decorDocument.items == [item])
        // Its own blob: the captions are stored exactly as before.
        #expect(opened.decoded.subtitles.records.map(\.id) == [line.id.uuidString])
        #expect(opened.generation.blobs.contains { $0.role == FinalierProjectPaths.decorRole })

        // No decoration, no blob: such a project is the same file as before.
        try save(DecorDocument())
        let reopened = try FinalierProjectStore.open(url: projectURL)
        #expect(reopened.decorDocument.isEmpty)
        #expect(!reopened.generation.blobs.contains { $0.role == FinalierProjectPaths.decorRole })
    }
}

/// TXTDCR1205: a caption can become a sticker, and stickers can be kept.
extension ContentViewModelTests {
    @Test func aCaptionBecomesAStickerOverTheSameFramesAndStaysACaption() throws {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "표현을", speaker: "S1"),
            SubtitleSegment(index: 2, start: 2.5, end: 4, text: "그대로"),
        ]
        let captions = model.subtitles
        let fps = model.decorFPS

        let id = try #require(model.addDecorStickerFromSubtitleAtPlayhead())

        let item = try #require(model.decor.document.items.first { $0.id == id })
        guard case .text(let sticker) = item.content else {
            Issue.record("expected a text sticker")
            return
        }
        #expect(sticker.text == "표현을")
        #expect(item.startFrame == 0)
        #expect(item.endFrameExclusive == Int((2 * fps).rounded()))
        #expect(model.subtitles == captions)
        #expect(model.subtitleEditHistory.undoCount == 1)
    }

    @Test func myStickersKeepOneCopyAndSurviveARelaunch() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DecorLibrary-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let content = DecorContent.text(DecorTextSticker(text: "와!"))
        let store = DecorLibraryStore(directory: directory)
        #expect(store.templates.isEmpty)

        #expect(store.add(content: content, animation: .none))
        #expect(!store.add(content: content, animation: .none))
        #expect(store.templates.count == 1)

        let relaunched = DecorLibraryStore(directory: directory)
        #expect(relaunched.templates == store.templates)

        #expect(relaunched.remove(relaunched.templates[0].id))
        #expect(DecorLibraryStore(directory: directory).templates.isEmpty)
    }
}
