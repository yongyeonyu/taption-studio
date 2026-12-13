import Foundation

/// EMPHDS1213 bridge: adds and removes inline emphasis through the shared
/// Undo history and dirty state. The caption text, timing and speakers are
/// never changed.
extension ContentViewModel {
    func subtitleEmphasisSpans(for segmentID: UUID) -> [SubtitleEmphasisSpan] {
        subtitleEmphasis.spans(for: segmentID)
    }

    /// Adds every span it can as ONE Undo step and returns how many were
    /// added. A span whose words are not in the caption, or that crosses
    /// another span, is skipped.
    @discardableResult
    func addSubtitleEmphasis(_ spans: [(segmentID: UUID, span: SubtitleEmphasisSpan)]) -> Int {
        var next = subtitleEmphasis
        var added = 0
        for item in spans {
            guard let segment = subtitle(for: item.segmentID), !segment.isGap else { continue }
            let candidate = next.adding(item.span, to: segment.id, text: segment.text)
            if candidate != next {
                next = candidate
                added += 1
            }
        }
        logAutomation(
            "subtitle_emphasis_added",
            fields: [
                "requested_count": .int(spans.count),
                "added_count": .int(added),
                "status": .string(added > 0 ? "ok" : "nothing_added")
            ]
        )
        commitSubtitleEmphasis(next)
        return added
    }

    func removeSubtitleEmphasis(_ span: SubtitleEmphasisSpan, from segmentID: UUID) {
        commitSubtitleEmphasis(subtitleEmphasis.removing(span, from: segmentID))
    }

    func removeAllSubtitleEmphasis(from segmentID: UUID) {
        commitSubtitleEmphasis(subtitleEmphasis.removingAll(from: segmentID))
    }

    /// Keeps emphasis on the captions a split or merge creates. Not an Undo
    /// step of its own: undoing the edit restores the original caption, and
    /// spans that no longer match are dropped at save.
    func inheritSubtitleEmphasis(
        from before: some Collection<SubtitleSegment>,
        into after: some Collection<SubtitleSegment>
    ) {
        guard !subtitleEmphasis.isEmpty else { return }
        let next = subtitleEmphasis.inheriting(from: before, into: after)
        if next != subtitleEmphasis {
            subtitleEmphasis = next
            refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
        }
    }

    /// The emphasis a video export draws: only captions still in `rows`,
    /// whose words are still there, and never a typing-effect line (its rows
    /// type the words out, so there is nothing fixed to emphasise).
    func subtitleEmphasisForExport(_ rows: [SubtitleSegment]) -> SubtitleEmphasis {
        var result = subtitleEmphasis.pruned(to: rows)
        for id in subtitleTypingEffect.lineIDs {
            result = result.removingAll(from: id)
        }
        return result
    }

    /// EMPHDS1213 stage 6: an imported SRT's emphasis becomes the document's,
    /// as its saved state (the file already holds it). Import may rebuild the
    /// rows, so a caption is found by its ID, else by the same text in order.
    func adoptImportedSubtitleEmphasis(_ imported: SubtitleEmphasis, parsed: [SubtitleSegment]) {
        var next = SubtitleEmphasis.empty
        let rows = subtitles.filter { !$0.isGap }
        var searchFrom = 0
        for source in parsed {
            let spans = imported.spans(for: source.id)
            guard !spans.isEmpty else { continue }
            let found = rows.firstIndex { $0.id == source.id }
                ?? rows[searchFrom...].firstIndex { $0.text == source.text }
            guard let found else { continue }
            searchFrom = max(searchFrom, found + 1)
            let target = rows[found]
            for span in spans {
                next = next.adding(span, to: target.id, text: target.text)
            }
        }
        subtitleEmphasis = next
        savedSubtitleEmphasis = next
        refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
        logAutomation(
            "subtitle_emphasis_imported",
            fields: [
                "caption_count": .int(next.spansByLineID.count),
                "status": .string("ok")
            ]
        )
    }

    func refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: Bool = true) {
        hasUnsavedSubtitleEmphasisChanges =
            subtitleEmphasis.pruned(to: subtitles) != savedSubtitleEmphasis.pruned(to: subtitles)
        if scheduleAutosave {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    private func commitSubtitleEmphasis(_ next: SubtitleEmphasis) {
        let before = subtitleEmphasis
        guard next != before else { return }
        subtitleEmphasis = next
        subtitleEditHistory.registerChange(
            before: subtitles,
            after: subtitles,
            beforeEmphasis: before,
            afterEmphasis: next,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        refreshSubtitleEmphasisUnsavedChanges()
    }
}
