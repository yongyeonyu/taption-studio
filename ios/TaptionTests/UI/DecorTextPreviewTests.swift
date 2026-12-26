import Combine
import FinalierDecorKit
import FinalierDecorRenderKit
import Foundation
import Testing
@testable import Taption

@MainActor
struct DecorTextPreviewTests {
    private func item(_ id: String, bubble: Bool = false) -> DecorItem {
        let text = DecorTextSticker(text: "Text", backdrop: bubble ? .init(shape: .bubbleRound) : nil)
        return DecorItem(id: id, startFrame: 0, endFrameExclusive: 90,
                         animation: .init(entrance: .fade, entranceFrames: 10), content: .text(text))
    }

    private func words(_ item: DecorItem) -> String? {
        guard case .text(let sticker) = item.content else { return nil }
        return sticker.text
    }

    @Test func everyInputUpdatesCanvasSynchronouslyWithoutReplacingDocument() {
        let decor = DecorCoordinator()
        let stored = DecorDocument(items: [item("a"), item("b", bubble: true)])
        decor.load(stored)
        decor.selectedItemID = "b"
        var seen: [String] = []
        var editorChanges = 0
        let signal = decor.canvasTextChanged.sink { [weak decor] in
            if let current = decor?.presentedDocument.items.last, case .text(let sticker) = current.content {
                seen.append(sticker.text)
            }
        }
        let editor = decor.objectWillChange.sink { editorChanges += 1 }
        defer { signal.cancel(); editor.cancel() }
        let samples = ["ㅎ", "하", "한", "한ㄱ", "한그", "한글", "한글\n두 줄", "", "붙여넣기 🌱"]
        for text in samples {
            decor.previewStickerText(text, for: "b")
            #expect(seen.last == text)
            #expect(decor.document == stored)
            #expect(decor.presentedDocument.items[0] == stored.items[0])
        }
        #expect(seen == samples)
        #expect(!decor.hasUnsavedChanges && editorChanges == 0)
    }

    @Test func firstFrameShowsEachDraftEvenDuringFadeWithoutChangingExport() throws {
        let decor = DecorCoordinator()
        let initial = item("a")
        decor.load(.init(items: [initial]))
        decor.selectedItemID = initial.id
        let environment = DecorRenderEnvironment(canvasSize: CGSize(width: 640, height: 360))
        func pixels(_ document: DecorDocument) throws -> Data {
            let image = try #require(DecorRenderer.makeImage(document, atFrame: 0, environment: environment))
            let data = try #require(image.dataProvider?.data)
            return data as Data
        }
        let stored = try pixels(decor.document)
        decor.previewStickerText("한", for: "a")
        let first = try pixels(decor.presentedDocument)
        decor.previewStickerText("한글 입력", for: "a")
        let second = try pixels(decor.presentedDocument)
        #expect(first != stored && first != second)
        #expect(decor.document.items == [initial])
        #expect(try pixels(decor.document) == stored)
        decor.takeTextDraft(for: "a")
        #expect(decor.presentedDocument == decor.document)
    }

    @Test func draftComposesWithTransformAndStyleWithoutLeakingIntoEitherCommit() throws {
        let decor = DecorCoordinator()
        var styled = item("a", bubble: true)
        decor.load(.init(items: [styled]))
        decor.selectedItemID = "a"
        decor.previewStickerText("편집 중", for: "a")
        styled.opacity = 0.5
        decor.replace(.init(items: [styled]))
        var moved = styled
        moved.transform.scale = 2
        decor.previewTransform(moved)
        let visible = try #require(decor.presentedDocument.items.first)
        #expect(words(visible) == "편집 중")
        #expect(visible.opacity == 0.5 && visible.transform.scale == 2)
        #expect(decor.liveItem == moved)
        decor.cancelCanvasPreview()
        #expect(words(decor.presentedDocument.items[0]) == "편집 중")
        #expect(decor.document.items == [styled])
    }

    @Test func onlyTheOriginalItemCanConsumeAnEditAndOnlyOnce() throws {
        let decor = DecorCoordinator()
        decor.load(.init(items: [item("a"), item("b")]))
        decor.selectedItemID = "a"
        decor.previewStickerText("  완성  ", for: "a")
        decor.selectedItemID = "b"
        decor.previewStickerText("이전 입력기", for: "a")
        #expect(decor.takeTextDraft(for: "b") == nil)
        let draft = try #require(decor.takeTextDraft(for: "a"))
        let result = DecorTabView.committedTextSticker(
            items: decor.document.items, draftItemID: draft.itemID, draftText: draft.text)
        #expect(result?.text == "완성")
        #expect(decor.takeTextDraft(for: "a") == nil)
        #expect(words(decor.presentedDocument.items[1]) == "Text")
    }

    @Test func undoDeletionAndReloadCannotResurrectAnOldDraft() {
        let decor = DecorCoordinator()
        let original = item("a")
        decor.load(.init(items: [original]))
        decor.selectedItemID = "a"
        decor.previewStickerText("작성 중", for: "a")
        var undone = original
        undone.content = .text(.init(text: "복원"))
        decor.replace(.init(items: [undone]))
        #expect(decor.takeTextDraft(for: "a") == nil)
        decor.previewStickerText("다른 내용", for: "a")
        decor.load(.init(items: [original]))
        #expect(decor.takeTextDraft(for: "a") == nil)
        decor.selectedItemID = "a"
        decor.previewStickerText("삭제 예정", for: "a")
        decor.replace(DecorDocument())
        #expect(decor.takeTextDraft(for: "a") == nil)
    }
}
