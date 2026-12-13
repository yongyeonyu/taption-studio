import Foundation
import UIKit
import Testing
@testable import Taption

// EMPHDS1213 stage 5: emphasis by selecting words, removal from the row menu.
@MainActor
struct SubtitleEmphasisManualTests {
    private func nsRange(of needle: String, in text: String, after: Int = 0) -> NSRange {
        let ns = text as NSString
        return ns.range(of: needle, range: NSRange(location: after, length: ns.length - after))
    }

    @Test func selectionNamesTheExactWordsOnTheirLine() throws {
        let text = "좋아 정말 좋아\n둘째 줄 좋아"
        let second = try #require(SubtitleEmphasisSpan.selection(
            nsRange(of: "좋아", in: text, after: 3), in: text, style: .bold
        ))
        #expect(second.line == 0 && second.occurrence == 1)
        #expect(second.phrase == "좋아")
        let padded = try #require(SubtitleEmphasisSpan.selection(
            nsRange(of: " 줄 좋아", in: text), in: text, style: .color, colorHex: SubtitleEmphasisSpan.palette[2]
        ))
        #expect(padded.line == 1 && padded.occurrence == 0)
        #expect(padded.phrase == "줄 좋아")
        #expect(padded.range(in: text).map { String(text[$0]) } == "줄 좋아")
        #expect(SubtitleEmphasisSpan.selection(nsRange(of: "좋아\n둘째", in: text), in: text, style: .bold) == nil)
        #expect(SubtitleEmphasisSpan.selection(nsRange(of: " ", in: text), in: text, style: .bold) == nil)
        #expect(SubtitleEmphasisSpan.selection(NSRange(location: 2, length: 0), in: text, style: .bold) == nil)
    }

    @Test func editMenuOffersStylesAndPaletteColoursOnlyForAUsableSelection() throws {
        let menu = SubtitleEmphasisEditMenu(localization: .english) { _ in true }
        let text = "한 줄\n두 줄"
        let built = try #require(menu.menu(for: nsRange(of: "한", in: text), in: text))
        #expect(built.title == "Emphasize")
        #expect(built.children.count == 4)
        #expect((built.children.last as? UIMenu)?.children.count == SubtitleEmphasisSpan.palette.count)
        #expect(menu.menu(for: nsRange(of: "줄\n두", in: text), in: text) == nil)
    }

    @Test func selectedEmphasisAndRowRemovalAreEachOneUndo() throws {
        let model = ContentViewModel(previewMode: true)
        let row = SubtitleSegment(index: 1, start: 0, end: 2, text: "정말 정말 좋아")
        model.subtitles = [row]
        let bridge = ProposedChapterMarkerBridge(model: model)
        let span = try #require(SubtitleEmphasisSpan.selection(
            nsRange(of: "정말", in: row.text, after: 2), in: row.text, style: .underline
        ))
        let undoBefore = model.subtitleEditHistory.undoCount
        #expect(bridge.applyEmphasis([(segmentID: row.id, span: span)]) == 1)
        #expect(model.subtitleEmphasisSpans(for: row.id).map(\.occurrence) == [1])
        #expect(model.subtitleEditHistory.undoCount == undoBefore + 1)
        #expect(bridge.removeEmphasis(from: row.id))
        #expect(model.subtitleEmphasis.isEmpty)
        #expect(model.subtitleEditHistory.undoCount == undoBefore + 2)
        #expect(!bridge.removeEmphasis(from: row.id))
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleEmphasisSpans(for: row.id).count == 1)
        #expect(model.subtitles.map(\.text) == ["정말 정말 좋아"])
    }

    @Test func rowMenuOffersRemoveEmphasisOnlyWhenTheLineHasSome() {
        func actions(_ has: Bool) -> [SubtitleEditorRowContextAction] {
            SubtitleEditorRowAccessibility.contextActions(
                allowsContentEditing: true, isGap: false, isEditingText: false,
                hasMarker: false, hasEmphasis: has
            )
        }
        #expect(!actions(false).contains(.removeEmphasis))
        #expect(actions(true).contains(.removeEmphasis))
        #expect(actions(true).last == .delete)
        #expect(SubtitleEditorRowAccessibility.contextActionRoute(.removeEmphasis) == .removeEmphasis)
        #expect(SubtitleEditorRowAccessibility.contextActionName(.removeEmphasis, .english) == "Remove emphasis")
    }
}
