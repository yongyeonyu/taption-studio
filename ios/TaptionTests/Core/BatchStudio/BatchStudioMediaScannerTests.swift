import Foundation
import Testing
@testable import Taption

struct BatchStudioMediaScannerTests {
    private func url(_ name: String) -> URL {
        URL(fileURLWithPath: "/tmp/batch-studio/\(name)")
    }

    @Test func siblingSRTURLReplacesExtension() {
        #expect(BatchStudioMediaScanner.siblingSRTURL(for: url("clip.mp4"))
            == url("clip.srt"))
        #expect(BatchStudioMediaScanner.siblingSRTURL(for: url("a.b.mov"))
            == url("a.b.srt"))
    }

    @Test func onlyPlayableMediaBecomeItems() {
        let items = BatchStudioMediaScanner.makeItems(
            from: [
                url("a.mp4"),
                url("b.txt"),
                url("c.mov"),
                url("d.srt"),
                url("e.fcpxml"),
                url("f.m4v")
            ],
            srtExists: { _ in false }
        )
        #expect(items.map { $0.sourceURL.lastPathComponent } == ["a.mp4", "c.mov", "f.m4v"])
    }

    @Test func itemsAreSortedByDisplayNameNaturally() {
        let items = BatchStudioMediaScanner.makeItems(
            from: [url("clip10.mp4"), url("clip2.mp4"), url("clip1.mp4")],
            srtExists: { _ in false }
        )
        #expect(items.map(\.displayName) == ["clip1.mp4", "clip2.mp4", "clip10.mp4"])
    }

    @Test func newItemsAreSelectedAndPending() {
        let items = BatchStudioMediaScanner.makeItems(
            from: [url("a.mp4")],
            srtExists: { _ in false }
        )
        #expect(items.count == 1)
        #expect(items[0].isSelected)
        #expect(items[0].state == .pending)
        #expect(items[0].isRunnable)
    }

    @Test func existingSRTItemsAreSkippedByDefaultAndUnchecked() {
        let items = BatchStudioMediaScanner.makeItems(
            from: [url("done.mp4"), url("todo.mp4")],
            srtExists: { $0.lastPathComponent == "done.mp4" }
        )
        let done = items.first { $0.displayName == "done.mp4" }
        let todo = items.first { $0.displayName == "todo.mp4" }
        #expect(done?.state == .skippedExistingSRT)
        #expect(done?.isSelected == false)
        #expect(done?.isRunnable == false)
        #expect(todo?.state == .pending)
        #expect(todo?.isSelected == true)
    }

    @Test func reCheckingASkippedItemMakesItRunnableAgain() {
        var item = BatchStudioItem(
            sourceURL: url("done.mp4"),
            isSelected: false,
            state: .skippedExistingSRT
        )
        #expect(!item.isRunnable)
        item.isSelected = true
        #expect(item.isRunnable)
    }
}
