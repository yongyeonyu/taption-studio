import Combine
import AVFoundation
import UIKit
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

    @Test func homeThenPhotosStartsEmptyAndReopeningRestoresOnlyTheSavedItems() throws {
        let model = decorModel()
        _ = model.addDecorItem(content: sticker("Textffff"), startFrame: 0, frameCount: 30)
        _ = model.addDecorItem(content: .shape(.init(kind: .star)), startFrame: 0, frameCount: 30)
        _ = model.addDecorItem(content: .text(.init(text: "Hello", backdrop: .init(shape: .bubbleRound))),
                               startFrame: 0, frameCount: 30)
        let saved = try DecorDocumentCodec.encode(model.decor.document)
        model.decor.preview(try #require(model.decor.selectedItem))
        model.exitEditorSession()
        #expect(model.decor.presentedDocument.items.isEmpty)
        #expect(model.decor.liveItem == nil)
        #expect(model.decor.selectedItemID == nil)
        #expect(!model.decor.hasUnsavedChanges)
        #expect(!model.canUndoSubtitleEdit)
        model.loadPhotoLibraryVideo(.init(localIdentifier: "new", displayName: "new.mov",
            asset: AVURLAsset(url: URL(fileURLWithPath: "/tmp/new.mov"))))
        #expect(model.decor.document.items.isEmpty)
        model.exitEditorSession()
        let reopened = try DecorDocumentCodec.decode(saved)
        model.decor.load(reopened)
        #expect(model.decor.document.items.count == 3)
        let fresh = ContentViewModel(previewMode: false)
        #expect(fresh.decor.document.items.isEmpty)
        fresh.decor.load(reopened)
        #expect(fresh.decor.document == model.decor.document)
    }

    @Test func decorTimeOnlyReuseHonorsBoundariesAndMotion() {
        var item = DecorItem(id: "star", startFrame: 4, endFrameExclusive: 10,
                             content: .shape(.init(kind: .star)))
        let doc = DecorDocument(items: [item])
        #expect(DecorFrameReuse.unchanged(doc, 5, 9))
        #expect(!DecorFrameReuse.unchanged(doc, 3, 4))
        #expect(!DecorFrameReuse.unchanged(doc, 10, 9))
        item.animation.loop = .pulse
        #expect(!DecorFrameReuse.unchanged(.init(items: [item]), 6, 7))
    }

    @Test func bubblePanUsesTouchDownAndCommitsTheReleaseOnlyOnce() throws {
        let decor = DecorCoordinator()
        let bubble = DecorItem(id: "bubble", startFrame: 0, endFrameExclusive: 30,
                               content: .text(.init(text: "A", backdrop: .init(shape: .bubbleRound))))
        decor.load(.init(items: [bubble]))
        let view = DecorCanvasUIView(frame: CGRect(x: 0, y: 0, width: 800, height: 400))
        view.bind(decor: decor, playTime: .init())
        var committed: [DecorItem] = []
        view.onCommit = { committed.append($0) }
        let origin = CGPoint(x: 400, y: 200)
        view.updatePan(.began, from: origin, to: CGPoint(x: 560, y: 200))
        #expect(decor.liveItem?.transform.centerX == 0.7)
        view.updatePan(.changed, from: origin, to: CGPoint(x: 600, y: 200))
        #expect(decor.liveItem?.transform.centerX == 0.75)
        #expect(committed.isEmpty)
        #expect(decor.document.items == [bubble])
        view.updatePan(.ended, from: origin, to: CGPoint(x: 640, y: 240))
        #expect(committed.count == 1)
        #expect(committed.first?.transform.centerX == 0.8)
        #expect(committed.first?.transform.centerY == 0.6)
    }

    @Test func handwritingDoesNotStartAnAncestorPan() {
        let pad = DecorHandwritingCanvasUIView(frame: .zero)
        #expect(!pad.gestureRecognizerShouldBegin(UIPanGestureRecognizer()))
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

    @Test func captionBubbleAndRippleShareTheEditorUndoStack() throws {
        let model = decorModel()
        let original = model.subtitles
        let id = try #require(model.addDecorStickerFromSubtitleAtPlayhead(asBubble: true))
        let created = model.decor.document
        let item = try #require(created.items.first)
        #expect(item.id == id)
        guard case .text(let bubble) = item.content else {
            Issue.record("Expected a caption bubble")
            return
        }
        #expect(bubble.captionBubble?.speaker == original.first?.speaker)
        #expect(bubble.text == original.first?.text)
        #expect(model.subtitles == original)
        let history = model.subtitleEditHistory.undoCount
        model.registerNLETimelineEdit(
            before: model.currentNLETimelineEditSnapshot(), decorTimeEdit: .cut([0..<3]))
        #expect(model.subtitleEditHistory.undoCount == history + 1)
        #expect(model.decor.document.items.first?.endFrameExclusive == item.endFrameExclusive - 3)
        #expect(model.undoSubtitleEdit())
        #expect(model.decor.document == created)
        #expect(model.redoSubtitleEdit())
        #expect(model.decor.document.items.first?.endFrameExclusive == item.endFrameExclusive - 3)
        #expect(model.subtitles == original)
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
