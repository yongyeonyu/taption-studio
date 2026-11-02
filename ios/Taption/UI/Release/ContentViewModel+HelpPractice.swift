import Foundation

/// The hands-on tutorial's hold on the editor: a throwaway copy of the bundled sample,
/// the settings its long presses change, and an exit that saves nothing. Sequencing and
/// the card belong to `HelpPracticeOverlay`.
extension ContentViewModel {
    /// Opens a fresh copy, so nothing the reader does reaches the bundle or a project.
    func openHelpPracticeSample() -> Bool {
        guard let video = HelpTutorialSampleMedia.bundledVideoURL(),
              let subtitles = HelpTutorialSampleMedia.bundledReferenceSubtitleURL() else {
            return false
        }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HelpPractice", isDirectory: true)
        do {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let copies = [video, subtitles].map { directory.appendingPathComponent($0.lastPathComponent) }
            try FileManager.default.copyItem(at: video, to: copies[0])
            try FileManager.default.copyItem(at: subtitles, to: copies[1])
            handleImportedFiles(copies)
            return true
        } catch {
            return false
        }
    }

    func helpPracticeObservation(isKeyboardVisible: Bool) -> HelpPracticeObservation {
        let rows = subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }
        let fps = videoState.normalizedFPS
        return HelpPracticeObservation(
            playheadFrame: videoState.currentFrame,
            zoomScale: timelineInteraction.zoomState.scale,
            subtitleCount: rows.count,
            subtitleBoundaries: rows.flatMap { row -> [Int] in
                let range = FrameClockSync.segmentFrameRange(for: row, fps: fps)
                return [range.lowerBound, range.upperBound]
            },
            clipCount: nleTimelineClips.count,
            visibleClipCount: nleTimelineDrawnClips.count,
            undoDepth: subtitleUndoCount,
            redoDepth: subtitleRedoCount,
            searchMode: "\(TimelinePlayheadKnobModeStore.shared.playbackSearchMode)",
            sliceTarget: "\(editorInterfaceSettings.playheadSliceAction)",
            isKeyboardVisible: isKeyboardVisible
        )
    }

    /// Leaves without saving: the sample is not the reader's project.
    func endHelpPractice(restoring settings: EditorInterfaceSettings, searchMode: PlaybackSearchMode) {
        TimelinePlayheadKnobModeStore.shared.setPlaybackSearchMode(searchMode)
        applyEditorInterfaceSettings(settings)
        exitEditorSession()
    }
}
