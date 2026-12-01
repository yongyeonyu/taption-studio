import Foundation
import Testing
@testable import Taption

extension ContentViewModelTests {
    private func historyNavigationModel() -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings.enableMagnetSnapping = false
        model.videoState = VideoPresentationState(
            currentTime: 3, duration: 60, currentFrame: 90, totalFrames: 1800,
            fps: 30, resolution: .zero, sourceName: "history.mp4"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 2, end: 6, text: "First caption"),
            SubtitleSegment(index: 2, start: 40, end: 44, text: "Far caption")
        ]
        model.selectedSubtitleID = model.subtitles[0].id
        return model
    }

    private func expectHistoryPosition(_ model: ContentViewModel, frame: Int) {
        // These assertions run immediately after the owning callback returns:
        // publishing only a later SwiftUI scroll request cannot satisfy them.
        #expect(model.videoState.currentFrame == frame)
        #expect(model.silentVideoState.currentFrame == frame)
        #expect(model.lastLivePlaybackPositionPublishFrame == frame)
        #expect(model.subtitleEditHistoryFocusTarget?.frame == frame)
    }

    @Test func textHistoryReturnsToAffectedCaptionAfterUnrelatedNavigation() throws {
        let model = historyNavigationModel()
        let first = model.subtitles[0]
        model.updateSubtitleText(for: first.id, to: "Edited caption")
        #expect(model.subtitleUndoCount == 1)

        for _ in 0..<3 {
            model.seek(toFrame: 1300)
            #expect(model.undoSubtitleEdit())
            expectHistoryPosition(model, frame: 90)
            #expect(model.selectedSubtitleID == first.id)
            #expect(model.subtitles[0].text == first.text)
            #expect(model.subtitleUndoCount == 0 && model.subtitleRedoCount == 1)

            model.seek(toFrame: 1500)
            #expect(model.redoSubtitleEdit())
            expectHistoryPosition(model, frame: 90)
            #expect(model.selectedSubtitleID == first.id)
            #expect(model.subtitles[0].text == "Edited caption")
            #expect(model.subtitleUndoCount == 1 && model.subtitleRedoCount == 0)
        }
    }

    @Test func movedCaptionHistoryNavigatesToEachRestoredRange() {
        let model = historyNavigationModel()
        let first = model.subtitles[0]
        model.updateSubtitleTimingFrames(for: first.id, startFrame: 600, endFrame: 720,
                                        movesFollowingSubtitles: false)
        #expect(model.subtitleUndoCount == 1)

        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        let undoFrame = model.videoState.currentFrame
        #expect((60..<180).contains(undoFrame))
        expectHistoryPosition(model, frame: undoFrame)
        #expect(model.selectedSubtitleID == first.id)

        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        let redoFrame = model.videoState.currentFrame
        #expect((600..<720).contains(redoFrame))
        expectHistoryPosition(model, frame: redoFrame)
        #expect(model.selectedSubtitleID == first.id)
    }

    @Test func deletedCaptionHistoryFocusesItsLocationInsteadOfUnrelatedSurvivor() {
        let model = historyNavigationModel()
        let first = model.subtitles[0]
        let unrelatedID = model.subtitles[1].id
        model.deleteSubtitleRow(for: first.id)
        #expect(model.subtitleUndoCount == 1)
        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        expectHistoryPosition(model, frame: 90)
        #expect(model.selectedSubtitleID == first.id)

        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        expectHistoryPosition(model, frame: 90)
        #expect(!model.subtitles.contains(where: { $0.id == first.id }))
        #expect(model.selectedSubtitleID != unrelatedID)
        if let selected = model.timelineSubtitles.first(where: { $0.id == model.selectedSubtitleID }) {
            #expect(selected.isGap)
            #expect(selected.start <= 3 && selected.end > 3)
        }
    }

    @Test func addedCaptionHistoryReturnsToRemovedAndRestoredPosition() throws {
        let model = historyNavigationModel()
        model.addSubtitleRow()
        let added = try #require(model.subtitles.last)
        let target = FrameClockSync.frame(for: added.start, fps: 30)
        model.seek(toFrame: 900)
        #expect(model.undoSubtitleEdit())
        expectHistoryPosition(model, frame: target)
        #expect(!model.subtitles.contains(where: { $0.id == added.id }))
        model.seek(toFrame: 1000)
        #expect(model.redoSubtitleEdit())
        expectHistoryPosition(model, frame: target)
        #expect(model.selectedSubtitleID == added.id)
    }

    @Test func splitAndMergeHistoryKeepFocusWithinTheChangedCaptionSpan() throws {
        let model = historyNavigationModel()
        let first = model.subtitles[0]
        model.splitSubtitleSegment(segmentID: first.id, splitFrame: 120,
                                   leftText: "First", rightText: "caption")
        #expect(model.subtitles.count == 3 && model.subtitleUndoCount == 1)
        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.count == 2)
        #expect((60..<180).contains(model.videoState.currentFrame))
        expectHistoryPosition(model, frame: model.videoState.currentFrame)
        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles.count == 3)
        #expect((60..<180).contains(model.videoState.currentFrame))
        expectHistoryPosition(model, frame: model.videoState.currentFrame)

        model.mergeSubtitleSegments(leftSegmentID: model.subtitles[0].id,
                                    rightSegmentID: model.subtitles[1].id)
        #expect(model.subtitles.count == 2 && model.subtitleUndoCount == 2)
        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.count == 3)
        #expect((60..<180).contains(model.videoState.currentFrame))
        expectHistoryPosition(model, frame: model.videoState.currentFrame)
        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles.count == 2)
        #expect((60..<180).contains(model.videoState.currentFrame))
        expectHistoryPosition(model, frame: model.videoState.currentFrame)
    }

    @Test func markerOnlyHistoryNavigatesForAddMoveMemoAndDelete() throws {
        let model = historyNavigationModel()
        let marker = try #require(model.createMarker(atFrame: 777))
        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        expectHistoryPosition(model, frame: 777)
        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        expectHistoryPosition(model, frame: 777)

        _ = model.moveMarker(id: marker.id, toFrame: 999)
        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        expectHistoryPosition(model, frame: 777)
        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        expectHistoryPosition(model, frame: 999)

        model.updateMarkerMemo(id: marker.id, memo: "Changed")
        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        expectHistoryPosition(model, frame: 999)
        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        expectHistoryPosition(model, frame: 999)

        model.removeMarker(id: marker.id)
        model.seek(toFrame: 1300)
        #expect(model.undoSubtitleEdit())
        expectHistoryPosition(model, frame: 999)
        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        expectHistoryPosition(model, frame: 999)
        #expect(model.timelineMarkers.markers.isEmpty)
    }

    @Test func canvasOnlyHistoryPreservesTheRecordedPositionAcrossPersistence() throws {
        let model = historyNavigationModel()
        let firstID = model.subtitles[0].id
        let initial = model.videoCanvasDisplaySettings
        var updated = initial
        updated.positionX = 0.18  // canvas fraction (CANVENC1201)
        model.commitVideoCanvasDisplaySettingsFromMenu(updated)
        #expect(model.subtitleUndoCount == 1)
        model.subtitleEditHistory = try JSONDecoder().decode(SubtitleEditHistory.self,
            from: JSONEncoder().encode(model.subtitleEditHistory))

        model.seek(toFrame: 1300)
        model.selectedSubtitleID = model.subtitles[1].id
        #expect(model.undoSubtitleEdit())
        expectHistoryPosition(model, frame: 90)
        #expect(model.selectedSubtitleID == firstID)
        #expect(model.videoCanvasDisplaySettings == initial)
        model.seek(toFrame: 1500)
        #expect(model.redoSubtitleEdit())
        expectHistoryPosition(model, frame: 90)
        #expect(model.videoCanvasDisplaySettings.positionX == 0.18)
    }

    @Test func emptyHistoryDoesNotMoveThePlayheadOrCreateEntries() {
        let model = historyNavigationModel()
        model.seek(toFrame: 1300)
        #expect(!model.undoSubtitleEdit())
        #expect(!model.redoSubtitleEdit())
        #expect(model.videoState.currentFrame == 1300)
        #expect(model.lastLivePlaybackPositionPublishFrame == 1300)
        #expect(model.subtitleEditHistoryFocusTarget == nil)
        #expect(model.subtitleUndoCount == 0 && model.subtitleRedoCount == 0)
    }
}
