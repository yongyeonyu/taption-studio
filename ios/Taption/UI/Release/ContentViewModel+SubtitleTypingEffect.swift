import Foundation

/// JAM1125A01 bridge: applies and removes the jamo typing effect per line
/// through the shared Undo history and dirty state. The caption text and
/// timing are never changed.
extension ContentViewModel {
    func isSubtitleTypingEffectEnabled(for segmentID: UUID) -> Bool {
        subtitleTypingEffect.contains(segmentID)
    }

    func setSubtitleTypingEffect(_ enabled: Bool, for segmentID: UUID) {
        let segment = subtitles.first(where: { $0.id == segmentID })
        // TYPEFX1128: one row per command, so a device log shows whether a
        // menu tap reached the model and what it changed.
        AutomationLogger.shared.log("subtitle_typing_effect_command", fields: [
            "enabled": .bool(enabled),
            "segment_found": .bool(segment != nil),
            "is_gap": .bool(segment?.isGap == true),
            "was_enabled": .bool(subtitleTypingEffect.contains(segmentID)),
            "line_count_before": .int(subtitleTypingEffect.lineIDs.count)
        ])
        guard let segment, !segment.isGap else { return }
        commitSubtitleTypingEffect(subtitleTypingEffect.setting(segmentID, enabled: enabled))
    }

    func setSubtitleTypingEffectSpeed(_ speed: Double) {
        commitSubtitleTypingEffect(subtitleTypingEffect.withSpeed(speed))
    }

    /// Keeps the effect on the new lines a split or merge creates. Not an Undo
    /// step of its own: undoing the edit brings back the original line, and
    /// an id that no longer exists is dropped at save.
    func inheritSubtitleTypingEffect(
        from before: some Collection<SubtitleSegment>,
        into after: some Collection<SubtitleSegment>
    ) {
        guard !subtitleTypingEffect.isEmpty else { return }
        let next = subtitleTypingEffect.inheriting(from: before, into: after)
        if next != subtitleTypingEffect {
            subtitleTypingEffect = next
            refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)
        }
    }

    func refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: Bool = true) {
        hasUnsavedSubtitleTypingEffectChanges =
            subtitleTypingEffect.pruned(to: subtitles) != savedSubtitleTypingEffect.pruned(to: subtitles)
        if scheduleAutosave {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    /// The frame grid the typing states are planned on. Preview and every
    /// export use it, so they show the same state on the same frame.
    var subtitleTypingEffectFPS: Double {
        FrameClockSync.normalizeFPS(
            videoState.totalFrames > 0 ? videoState.normalizedFPS : nleTimelinePrimaryFPS
        )
    }

    /// The overlay text of `segment` at `time` for the player preview.
    func subtitleTypingEffectDisplayedText(for segment: SubtitleSegment, at time: TimeInterval) -> String {
        SubtitleTypingEffectPresentation.displayedText(
            for: segment,
            at: time,
            fps: subtitleTypingEffectFPS,
            settings: subtitleTypingEffect
        )
    }

    /// Export rows (SRT, overlay, burned and smart-cut video): each line with
    /// the effect becomes one cue per typing state. Other rows are unchanged.
    func subtitlesApplyingTypingEffectForExport(
        _ subtitles: [SubtitleSegment],
        fps: Double? = nil
    ) -> [SubtitleSegment] {
        SubtitleTypingEffectPresentation.expandedForExport(
            subtitles,
            fps: fps.map(FrameClockSync.normalizeFPS) ?? subtitleTypingEffectFPS,
            settings: subtitleTypingEffect
        )
    }

    private func commitSubtitleTypingEffect(_ next: SubtitleTypingEffectSettings) {
        let before = subtitleTypingEffect
        guard next != before else { return }
        subtitleTypingEffect = next
        subtitleEditHistory.registerChange(
            before: subtitles,
            after: subtitles,
            beforeTypingEffect: before,
            afterTypingEffect: next,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        refreshSubtitleTypingEffectUnsavedChanges()
    }
}
