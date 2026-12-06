import Foundation

/// The hands-on tutorial's hold on the editor: a throwaway copy of the bundled sample,
/// the settings its long presses change, and an exit that saves nothing. Sequencing and
/// the card belong to `HelpPracticeOverlay`.
extension ContentViewModel {
    /// The open media is the tutorial's sample copy. Recent history, autosave backups and
    /// the Home-exit project save consult this so the sample leaves no record behind. It
    /// is a path check, not a flag, so it needs no state and cannot go stale.
    var isHelpPracticeSession: Bool {
        HelpPracticeSampleLocation.contains(selectedVideoURL)
            || HelpPracticeSampleLocation.contains(activeSRTSaveURL)
    }

    /// Opens a fresh copy, so nothing the reader does reaches the bundle or a project.
    /// Returns false, and leaves the editor as it was, when the sample cannot be staged;
    /// the status line says so.
    func openHelpPracticeSample() -> Bool {
        guard let video = HelpTutorialSampleMedia.bundledVideoURL(),
              let subtitles = HelpTutorialSampleMedia.bundledReferenceSubtitleURL() else {
            statusMessage = AppUIStrings.srtLoadFailed(
                "\(HelpTutorialSampleMedia.videoResourceName).\(HelpTutorialSampleMedia.videoExtension)"
            )
            return false
        }
        let directory = HelpPracticeSampleLocation.directory()
        do {
            if FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let copies = [video, subtitles].map { directory.appendingPathComponent($0.lastPathComponent) }
            try FileManager.default.copyItem(at: video, to: copies[0])
            try FileManager.default.copyItem(at: subtitles, to: copies[1])
            handleImportedFiles(copies)
            seedHelpPracticeSampleSpeakers()
            return true
        } catch {
            statusMessage = AppUIStrings.srtLoadFailed(error.localizedDescription)
            return false
        }
    }

    /// Keeps the example project in recent projects, at the top so its row is on screen,
    /// and returns its entry. Nil, with the status line set, when it cannot be staged.
    @discardableResult
    func prepareHelpExampleProject(displayName: String) -> RecentProjectEntry? {
        guard let video = HelpTutorialSampleMedia.bundledVideoURL(),
              let subtitles = HelpTutorialSampleMedia.bundledReferenceSubtitleURL(),
              let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            statusMessage = AppUIStrings.srtLoadFailed(HelpExampleProjectLocation.subtitleFileName)
            return nil
        }
        do {
            let staged = try HelpExampleProjectLocation.stage(video: video, subtitles: subtitles, in: base)
            let existing = recentProjects.first { HelpExampleProjectLocation.isExample(path: $0.path) }
            if let existing, existing.path != staged.subtitles.path {
                recentProjects = recentProjectStore.removeProject(id: existing.id)
            }
            recentProjects = recentProjectStore.recordMediaSession(
                subtitleURL: staged.subtitles,
                videoURL: staged.video,
                photoLibraryVideoIdentifier: nil,
                displayName: displayName,
                autosaveContext: existing?.autosaveContext,
                lastTemporarySaveAt: existing?.lastTemporarySaveAt
            )
            return recentProjects.first { HelpExampleProjectLocation.isExample(path: $0.path) }
        } catch {
            statusMessage = AppUIStrings.srtLoadFailed(error.localizedDescription)
            return nil
        }
    }

    /// Opens the example project through the same path as its recent row.
    func openHelpExampleProject(displayName: String) -> Bool {
        guard let entry = prepareHelpExampleProject(displayName: displayName) else { return false }
        openRecentProject(entry)
        return true
    }

    /// Read-only: every value is taken from what the editor already publishes, or from
    /// `HelpPracticeSignalLedger`, which the editor writes where it already acts.
    func helpPracticeObservation(isKeyboardVisible: Bool) -> HelpPracticeObservation {
        let rows = subtitles.filter { !$0.isGap && !$0.isBlankSubtitle }
        let fps = videoState.normalizedFPS
        let ledger = HelpPracticeSignalLedger.shared
        var content = Hasher()
        for row in rows {
            content.combine(row.text)
            content.combine(String(describing: row.speakerAvatarLinePerformances))
        }
        return HelpPracticeObservation(
            playheadFrame: videoState.currentFrame,
            zoomScale: timelineInteraction.zoomState.scale,
            subtitleCount: rows.count,
            subtitleBoundaries: rows.flatMap { row -> [Int] in
                let range = FrameClockSync.segmentFrameRange(for: row, fps: fps)
                return [range.lowerBound, range.upperBound]
            },
            subtitleContentSignature: content.finalize(),
            clipCount: nleTimelineClips.count,
            visibleClipCount: nleTimelineDrawnClips.count,
            clipOrder: nleTimelineClips.filter(\.isVideoTimelineClip).map(\.id),
            transitionCount: nleClipTransitions.count,
            undoDepth: subtitleUndoCount,
            redoDepth: subtitleRedoCount,
            searchMode: "\(TimelinePlayheadKnobModeStore.shared.playbackSearchMode)",
            playbackRate: Double(PlaybackRateStore.shared.rate),
            sliceTarget: "\(editorInterfaceSettings.playheadSliceAction)",
            eraserTarget: "\(editorInterfaceSettings.playheadEraserTarget)",
            isKeyboardVisible: isKeyboardVisible,
            selectedSubtitleID: selectedSubtitleID?.uuidString ?? "",
            selectedClipID: selectedNLEClipID ?? "",
            isPlaying: isPlaying,
            isLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive,
            markerCount: timelineMarkers.markers.count,
            controlColumnSide: editorInterfaceSettings.trackpadToolColumnSide.rawValue,
            repositionTarget: EditorWidgetRepositionController.shared.activeTarget?.rawValue ?? "",
            trackpadGestureCount: ledger.trackpadGestureCount,
            lastTrackpadGesture: ledger.lastTrackpadGesture,
            lastTrackpadRoute: ledger.lastTrackpadRoute,
            editCount: ledger.editCount,
            lastEditSource: ledger.lastEditSource,
            subtitleMoveModeActivationCount: ledger.subtitleMoveModeActivationCount,
            subtitleStepCount: ledger.subtitleStepCount,
            shortcutCount: ledger.shortcutCount,
            lastShortcutActionID: ledger.lastShortcutActionID,
            selectionActionCount: ledger.selectionActionCount,
            lastSelectionActionSource: ledger.lastSelectionActionSource,
            softwareKeyboardToolbarActionCount: ledger.softwareKeyboardToolbarActionCount
        )
    }

    /// Leaves without saving: the sample is not the reader's project. The exit's
    /// autosave flush and recent-history record are refused by `isHelpPracticeSession`
    /// while the sample is still the open media, so the copy is deleted only afterwards.
    /// Two speakers with built-in avatars, set as the sample's starting state: no undo
    /// entry, no unsaved mark and no edit count, so `.noEdit` and undo steps are unaffected.
    private func seedHelpPracticeSampleSpeakers() {
        subtitles = HelpPracticeSampleSpeakers.seeded(subtitles)
        subtitleStyleSettings = HelpPracticeSampleSpeakers.seeded(subtitleStyleSettings)
        analyzeCurrentSpeakerAvatarPerformancesIfNeeded()
        resetSubtitleSaveBaseline()
    }

    /// Every reader starts the cutting steps from the same scissors and eraser targets
    /// (the factory clip target), whatever they saved (owner 2026-11-07). The caller's
    /// settings snapshot puts their own targets back in `endHelpPractice`.
    func resetHelpPracticeToolTargets() {
        HelpPracticeSettingsRecovery.save(editorInterfaceSettings)
        let defaults = EditorInterfaceSettings()
        let settings = editorInterfaceSettings
            .updatingPlayheadSliceAction(defaults.playheadSliceAction)
            .updatingPlayheadEraserTarget(defaults.playheadEraserTarget)
        guard settings != editorInterfaceSettings else { return }
        applyEditorInterfaceSettings(settings)
    }

    func endHelpPractice(
        restoring settings: EditorInterfaceSettings,
        searchMode: PlaybackSearchMode,
        style: SubtitleStyleSettings
    ) {
        TimelinePlayheadKnobModeStore.shared.setPlaybackSearchMode(searchMode)
        // The speed tried in the tutorial does not follow the reader out of it.
        PlaybackRateStore.shared.resetToNormal()
        PlaybackRateStore.shared.hideSlider()
        applyEditorInterfaceSettings(settings)
        exitEditorSession()
        // The sample's speakers, avatars and any expression chosen stay out of the next project.
        subtitleStyleSettings = style
        try? FileManager.default.removeItem(at: HelpPracticeSampleLocation.directory())
        HelpPracticeSettingsRecovery.clear()
    }

    /// A practice the app never finished (killed or crashed mid-tour) left the factory
    /// tool targets saved; the next launch puts the reader's own settings back and drops
    /// the sample copy. Returns whether anything was restored.
    @discardableResult
    func recoverInterruptedHelpPracticeIfNeeded() -> Bool {
        guard !isHelpPracticeSession, let settings = HelpPracticeSettingsRecovery.pending() else { return false }
        HelpPracticeSettingsRecovery.clear()
        try? FileManager.default.removeItem(at: HelpPracticeSampleLocation.directory())
        applyEditorInterfaceSettings(settings)
        return true
    }
}

/// The reader's settings from before the practice changed them, kept on disk only while
/// a practice is open, so a practice the app never finishes cannot leave them changed.
@MainActor
enum HelpPracticeSettingsRecovery {
    static let storageKey = "help.practice.pendingSettingsRestore"

    static func save(_ settings: EditorInterfaceSettings, defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(settings.normalized) else { return }
        defaults.set(data, forKey: storageKey)
    }

    static func pending(defaults: UserDefaults = .standard) -> EditorInterfaceSettings? {
        defaults.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode(EditorInterfaceSettings.self, from: $0) }?
            .normalized
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
