import CoreGraphics
import FinalierDecorKit
import FinalierPackageIO
import FinalierProjectFormatKit
import Foundation
import Testing
@testable import Taption

/// REV389: decoration must survive a save it could not read, a pending text
/// edit must survive a selection change, a decoration-only video may export,
/// and a cancelled canvas drag must not leak into the next one.
@MainActor
struct DecorReviewFixesTests {
    private func textItem(_ id: String, _ text: String) -> DecorItem {
        DecorItem(id: id, startFrame: 0, endFrameExclusive: 30, content: .text(DecorTextSticker(text: text)))
            .normalized()
    }

    // MARK: 1. Undecodable decor blob

    @Test func anUnreadableDecorBlobSurvivesASaveThatDidNotEditDecor() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("DecorKeep-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let projectURL = root.appendingPathComponent("Project.finalier")
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        func save(_ text: String) throws {
            _ = try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
                destinationURL: projectURL,
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: text)],
                clips: [],
                fps: 30,
                totalFrames: 60,
                environment: .empty,
                styleSettings: .desktopDefault,
                decorDocument: DecorDocument()
            ))
        }
        try save("안녕")

        // A newer build wrote a decor blob this build cannot decode.
        let unreadable = Data(#"{"items":[{"kind":"hologram"}],"schema":"finalier.decor.v2"}"#.utf8)
        #expect((try? DecorDocumentCodec.decode(unreadable)) == nil)
        let package = FinalierPackage(url: projectURL)
        let head = try package.open()
        let blobs = head.head.generation.blobs.map {
            FinalierBlobInput(role: $0.role, source: .file(package.blobURL(sha256: $0.sha256)))
        } + [FinalierBlobInput(role: FinalierProjectPaths.decorRole, source: .data(unreadable))]
        _ = try package.publish(FinalierGenerationInput(
            document: head.head.document, blobs: blobs, appBuild: FinalierProjectStore.appBuild))

        let opened = try FinalierProjectStore.open(url: projectURL)
        #expect(opened.decorDocument.isEmpty)

        // The app saves what it has: an untouched, empty decor document.
        try save("안녕하세요")

        let reopened = try FinalierProjectStore.open(url: projectURL)
        let ref = try #require(reopened.generation.blobs.first { $0.role == FinalierProjectPaths.decorRole })
        #expect(try FinalierPackage(url: projectURL).readBlob(ref) == unreadable)
        #expect(reopened.decoded.subtitles.records.count == 1)
    }

    // MARK: 2. Pending text sticker draft

    @Test func switchingSelectionCommitsTheOldStickersDraft() throws {
        let items = [textItem("a", "하나"), textItem("b", "둘")]
        // The field still holds the draft of "a" when "b" becomes selected.
        let committed = try #require(
            DecorTabView.committedTextSticker(items: items, draftItemID: "a", draftText: "  하나 고침 "))
        #expect(committed.text == "하나 고침")

        #expect(DecorTabView.committedTextSticker(items: items, draftItemID: "a", draftText: "하나") == nil)
        #expect(DecorTabView.committedTextSticker(items: items, draftItemID: "a", draftText: "   ") == nil)
        #expect(DecorTabView.committedTextSticker(items: items, draftItemID: "gone", draftText: "x") == nil)
        #expect(DecorTabView.committedTextSticker(items: items, draftItemID: nil, draftText: "x") == nil)
    }

    // MARK: 3. Decoration-only burned export

    @Test func aVideoWithOnlyDecorationMayExport() {
        let model = ContentViewModel(previewMode: false)
        let gapOnly = [SubtitleSegment(index: 1, start: 0, end: 2, text: "", isGap: true)]
        #expect(model.decorExportData == nil)
        #expect(!ContentViewModel.videoWithSubtitlesExportHasContent(
            subtitles: gapOnly, hasDecor: model.decorExportData != nil))

        _ = model.addDecorItem(content: .text(DecorTextSticker(text: "와!")), startFrame: 0, frameCount: 30)
        #expect(ContentViewModel.videoWithSubtitlesExportHasContent(
            subtitles: gapOnly, hasDecor: model.decorExportData != nil))

        let captioned = [SubtitleSegment(index: 1, start: 0, end: 2, text: "말")]
        #expect(ContentViewModel.videoWithSubtitlesExportHasContent(subtitles: captioned, hasDecor: false))
    }

    // MARK: 4. Cancelled canvas drag

    @Test func aDragFromANewStartBeginsAFreshSession() {
        let start = CGPoint(x: 40, y: 8)
        #expect(DecorEmoticonCanvasView.startsNewDragSession(
            previousStart: nil, start: start, translation: .zero))
        // The same gesture continuing keeps its session.
        #expect(!DecorEmoticonCanvasView.startsNewDragSession(
            previousStart: start, start: start, translation: CGSize(width: 12, height: 0)))
        // A cancelled gesture left its session behind; the next one starts elsewhere.
        #expect(DecorEmoticonCanvasView.startsNewDragSession(
            previousStart: start, start: CGPoint(x: 120, y: 8), translation: CGSize(width: 3, height: 0)))
        // Or at the same place: its first report has not moved yet.
        #expect(DecorEmoticonCanvasView.startsNewDragSession(
            previousStart: start, start: start, translation: .zero))
    }
}
