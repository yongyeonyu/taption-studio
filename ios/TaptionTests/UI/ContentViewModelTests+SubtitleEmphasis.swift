import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// EMPHDS1213: emphasis is one Undo step, never changes the captions, reaches
/// only the user's SRT export, and is saved with the project in its own blob.
extension ContentViewModelTests {
    private func emphasisModel() -> (ContentViewModel, SubtitleSegment, SubtitleSegment) {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 2, text: "정말 중요한 말")
        let second = SubtitleSegment(index: 2, start: 2.5, end: 4, text: "그대로")
        model.subtitles = [first, second]
        return (model, first, second)
    }

    private func emphasisSpan(_ phrase: String, _ style: SubtitleEmphasisStyle = .bold) -> SubtitleEmphasisSpan {
        SubtitleEmphasisSpan(line: 0, phrase: phrase, style: style)!
    }

    @Test func emphasisIsOneUndoStepAndNeverChangesTheCaptions() {
        let (model, first, second) = emphasisModel()
        let before = model.subtitles
        let added = model.addSubtitleEmphasis([
            (first.id, emphasisSpan("중요한")),
            (first.id, emphasisSpan("중요한", .underline)),
            (second.id, emphasisSpan("없는 말")),
            (UUID(), emphasisSpan("그대로"))
        ])
        #expect(added == 2)
        #expect(model.subtitles == before)
        #expect(model.subtitleEmphasisSpans(for: first.id).count == 2)
        #expect(model.hasUnsavedSubtitleEmphasisChanges)
        #expect(model.hasUnsavedPersistenceMetadataChanges)
        #expect(model.subtitleEditHistory.undoCount == 1)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleEmphasis.isEmpty)
        #expect(!model.hasUnsavedSubtitleEmphasisChanges)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitleEmphasisSpans(for: first.id).count == 2)

        model.removeSubtitleEmphasis(emphasisSpan("중요한", .underline), from: first.id)
        #expect(model.subtitleEmphasisSpans(for: first.id).map(\.style) == [.bold])
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleEmphasisSpans(for: first.id).count == 2)
        #expect(model.subtitles == before)

        // Nothing to add registers nothing.
        let count = model.subtitleEditHistory.undoCount
        #expect(model.addSubtitleEmphasis([(first.id, emphasisSpan("중요한"))]) == 0)
        #expect(model.subtitleEditHistory.undoCount == count)
    }

    @Test func onlyTheUserSRTExportCarriesEmphasisTags() {
        let (model, first, _) = emphasisModel()
        model.addSubtitleEmphasis([(first.id, emphasisSpan("중요한"))])
        #expect(model.srtExportDocument.content.contains("정말 <b>중요한</b> 말"))
        let projectSRT = model.srtExportContent(for: .plain)
        #expect(projectSRT.contains("정말 중요한 말"))
        #expect(!projectSRT.contains("<b>"))
    }

    @Test func emphasisRoundTripsThroughTheProjectAndOldProjectsHaveNone() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Emphasis-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let projectURL = root.appendingPathComponent("Project.finalier")
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        let line = SubtitleSegment(index: 1, start: 0, end: 1, text: "아주 중요한 말")
        let emphasis = SubtitleEmphasis(spansByLineID: [
            line.id: [emphasisSpan("중요한"), emphasisSpan("사라진 말")],
            UUID(): [emphasisSpan("x")]
        ])

        func save(_ value: SubtitleEmphasis) throws {
            _ = try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
                destinationURL: projectURL,
                subtitles: [line],
                clips: [],
                fps: 30,
                totalFrames: 60,
                environment: .empty,
                styleSettings: .desktopDefault,
                subtitleEmphasis: value.pruned(to: [line])
            ))
        }

        try save(emphasis)
        let opened = try FinalierProjectStore.open(url: projectURL)
        let state = FinalierDocumentMapper.assetState(from: opened.decoded, subtitleEmphasis: opened.subtitleEmphasis)
        #expect(state.subtitleEmphasis.spansByLineID == [line.id: [emphasisSpan("중요한")]])
        #expect(opened.decoded.subtitles.records.map(\.id) == [line.id.uuidString])
        #expect(opened.generation.blobs.contains { $0.role == FinalierProjectPaths.subtitleEmphasisRole })

        try save(.empty)
        let reopened = try FinalierProjectStore.open(url: projectURL)
        #expect(reopened.subtitleEmphasis == .empty)
        #expect(!reopened.generation.blobs.contains { $0.role == FinalierProjectPaths.subtitleEmphasisRole })
    }

    @Test func splittingAnEmphasisedLineKeepsItOnTheHalfWithTheWords() {
        let (model, first, _) = emphasisModel()
        model.addSubtitleEmphasis([(first.id, emphasisSpan("중요한"))])
        let left = SubtitleSegment(index: 1, start: 0, end: 1, text: "정말")
        let right = SubtitleSegment(index: 2, start: 1, end: 2, text: "중요한 말")
        model.inheritSubtitleEmphasis(from: [first], into: [left, right])
        #expect(model.subtitleEmphasisSpans(for: left.id).isEmpty)
        #expect(model.subtitleEmphasisSpans(for: right.id).map(\.phrase) == ["중요한"])
    }
}

extension ContentViewModelTests {
    /// EMPHDS1213 stage 4: the video exports draw what the overlay draws,
    /// minus typing lines and spans whose words are gone.
    @Test func videoExportEmphasisSkipsTypingLinesAndGoneWords() {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 2, text: "정말 중요한 말")
        let second = SubtitleSegment(index: 2, start: 2.5, end: 4, text: "타자 효과")
        model.subtitles = [first, second]
        model.addSubtitleEmphasis([
            (first.id, SubtitleEmphasisSpan(line: 0, phrase: "중요한", style: .bold)!),
            (second.id, SubtitleEmphasisSpan(line: 0, phrase: "효과", style: .bold)!)
        ])
        model.setSubtitleTypingEffect(true, for: second.id)
        let rows = [first.updatingText("정말 말"), second]
        #expect(model.subtitleEmphasisForExport(rows).isEmpty)
        let export = model.subtitleEmphasisForExport(model.subtitles)
        #expect(export.spans(for: first.id).map(\.phrase) == ["중요한"])
        #expect(export.spans(for: second.id).isEmpty)
    }
}
