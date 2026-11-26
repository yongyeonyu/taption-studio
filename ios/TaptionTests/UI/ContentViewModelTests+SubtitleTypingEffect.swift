import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// JAM1125A01: the typing effect is per line, undoable, saved with the
/// project, and expands only the user's exports, never the captions.
extension ContentViewModelTests {
    private func typingEffectModel() -> (ContentViewModel, UUID, UUID) {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 2, text: "표현을", speaker: "S1")
        let second = SubtitleSegment(index: 2, start: 2.5, end: 4, text: "그대로")
        model.subtitles = [first, second]
        return (model, first.id, second.id)
    }

    @Test func typingEffectTogglesOneLineAndUndoRedoRestoresIt() {
        let (model, firstID, secondID) = typingEffectModel()
        let subtitlesBefore = model.subtitles
        #expect(!model.canUndoSubtitleEdit)

        model.setSubtitleTypingEffect(true, for: firstID)

        #expect(model.isSubtitleTypingEffectEnabled(for: firstID))
        #expect(!model.isSubtitleTypingEffectEnabled(for: secondID))
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.hasUnsavedSubtitleTypingEffectChanges)
        #expect(model.hasUnsavedPersistenceMetadataChanges)
        #expect(model.canUndoSubtitleEdit)

        #expect(model.undoSubtitleEdit())
        #expect(!model.isSubtitleTypingEffectEnabled(for: firstID))
        #expect(model.subtitles == subtitlesBefore)
        #expect(!model.hasUnsavedSubtitleTypingEffectChanges)

        #expect(model.redoSubtitleEdit())
        #expect(model.isSubtitleTypingEffectEnabled(for: firstID))

        // Turning on a line that is already on registers nothing.
        let undoCount = model.subtitleEditHistory.undoCount
        model.setSubtitleTypingEffect(true, for: firstID)
        #expect(model.subtitleEditHistory.undoCount == undoCount)
    }

    @Test func typingSpeedTypesFasterIsOneUndoStepAndKeepsTheCaption() {
        let (model, firstID, _) = typingEffectModel()
        model.setSubtitleTypingEffect(true, for: firstID)
        let fps = 30.0
        func lastStateStart() -> Double {
            let rows = model.subtitlesApplyingTypingEffectForExport(model.subtitles, fps: fps)
            return rows.last(where: { $0.id == firstID })!.start
        }
        let normalFinish = lastStateStart()
        let subtitlesBefore = model.subtitles
        let undoCount = model.subtitleEditHistory.undoCount

        model.setSubtitleTypingEffectSpeed(SubtitleTypingEffectSpeedPreset.veryFast.speed)

        #expect(model.subtitleTypingEffect.speed == 2)
        #expect(lastStateStart() < normalFinish)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.subtitleEditHistory.undoCount == undoCount + 1)
        #expect(model.hasUnsavedSubtitleTypingEffectChanges)

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitleTypingEffect.speed == 1)
        #expect(lastStateStart() == normalFinish)
        #expect(model.isSubtitleTypingEffectEnabled(for: firstID))

        // Choosing the speed that is already set registers nothing.
        let count = model.subtitleEditHistory.undoCount
        model.setSubtitleTypingEffectSpeed(SubtitleTypingEffectSpeedPreset.normal.speed)
        #expect(model.subtitleEditHistory.undoCount == count)
    }

    @Test func splittingATypingLineKeepsTheEffectOnBothHalves() {
        let (model, firstID, _) = typingEffectModel()
        model.setSubtitleTypingEffect(true, for: firstID)
        let fps = model.canvasVideoState.normalizedFPS
        let start = Int((model.subtitles[0].start * fps).rounded())
        let end = Int((model.subtitles[0].end * fps).rounded())
        model.splitSubtitleSegment(
            segmentID: firstID,
            splitFrame: (start + end) / 2,
            leftText: "표현",
            rightText: "을"
        )

        let typedLines = model.subtitles.filter { !$0.isGap && $0.start < 2 }
        #expect(typedLines.count == 2)
        #expect(typedLines.allSatisfy { model.isSubtitleTypingEffectEnabled(for: $0.id) })
        // The other line is untouched.
        #expect(!model.isSubtitleTypingEffectEnabled(for: model.subtitles.last!.id))
    }

    @Test func userSRTExportIsCumulativeButTheProjectSRTKeepsOneCuePerLine() {
        let (model, firstID, _) = typingEffectModel()
        model.setSubtitleTypingEffect(true, for: firstID)

        let projectSRT = model.srtExportContent(for: .plain)
        let exportSRT = model.srtExportDocument.content

        #expect(projectSRT.components(separatedBy: "\n\n").count == 2)
        #expect(!projectSRT.contains("푷"))
        #expect(exportSRT.contains("\n푷\n"))
        #expect(exportSRT.contains("\n표현을\n"))
        #expect(exportSRT.hasSuffix("그대로"))
        #expect(exportSRT.components(separatedBy: "\n\n").count == 9)
        // The captions themselves are untouched.
        #expect(model.subtitles.map(\.text) == ["표현을", "그대로"])
    }

    @Test func videoExportRowsUseTheSameStatesAsThePreview() {
        let (model, firstID, _) = typingEffectModel()
        model.setSubtitleTypingEffect(true, for: firstID)
        let fps = 30.0
        let rows = model.subtitlesApplyingTypingEffectForExport(model.subtitles, fps: fps)
        let first = model.subtitles[0]
        for row in rows where row.text != "그대로" {
            let frame = Int((row.start * fps).rounded())
            let preview = SubtitleTypingEffectPresentation.displayedText(
                first.text, of: first, atFrame: frame, fps: fps, settings: model.subtitleTypingEffect
            )
            #expect(preview == row.text)
        }
    }

    @Test func typingEffectRoundTripsThroughTheProjectAndOldProjectsHaveNone() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TypingEffect-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let projectURL = root.appendingPathComponent("Project.finalier")
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        let line = SubtitleSegment(index: 1, start: 0, end: 1, text: "안녕")
        let deleted = UUID()
        let settings = SubtitleTypingEffectSettings(lineIDs: [line.id, deleted], speed: 1.5)

        func save(_ effect: SubtitleTypingEffectSettings) throws {
            _ = try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
                destinationURL: projectURL,
                subtitles: [line],
                clips: [],
                fps: 30,
                totalFrames: 60,
                environment: .empty,
                styleSettings: .desktopDefault,
                subtitleTypingEffect: effect.pruned(to: [line])
            ))
        }

        try save(settings)
        let opened = try FinalierProjectStore.open(url: projectURL)
        let state = FinalierDocumentMapper.assetState(
            from: opened.decoded,
            subtitleTypingEffect: opened.subtitleTypingEffect
        )
        #expect(state.subtitleTypingEffect.lineIDs == [line.id])
        #expect(state.subtitleTypingEffect.speed == 1.5)
        #expect(opened.decoded.subtitles.records.map(\.id) == [line.id.uuidString])
        // Its own blob: the shared settings.json key set is unchanged.
        #expect(opened.generation.blobs.contains { $0.role == FinalierProjectPaths.subtitleTypingEffectRole })

        try save(.empty)
        let reopened = try FinalierProjectStore.open(url: projectURL)
        #expect(reopened.subtitleTypingEffect == .empty)
        #expect(!reopened.generation.blobs.contains { $0.role == FinalierProjectPaths.subtitleTypingEffectRole })
    }
}
