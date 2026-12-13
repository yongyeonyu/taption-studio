import Foundation
import SwiftUI

// MARK: - Bulk text edit (CMP-001 Find and Replace, CMP-002 text clean-up)
//
// One transaction installs a prepared list of per-cue text edits. Both features
// plan their edits as pure values (`SubtitleBulkTextEdit`), so this is the only
// mutation seam: the same single-transaction shape as the word-correction
// install (`installWordCorrectionOutcome`), with stricter per-cue gating.

/// Which user action produced a bulk edit. Diagnostic only.
nonisolated enum SubtitleBulkTextEditKind: String, Equatable, Sendable {
    case findReplace = "find_replace"
    case textCleanup = "text_cleanup"
    case externalAIPolish = "external_ai_polish"
    case externalAISoundDescription = "external_ai_sound_description"
}

nonisolated struct SubtitleBulkTextEditOutcome: Equatable, Sendable {
    /// Cues whose text was rewritten.
    let appliedCount: Int
    /// Cues left untouched because they changed (text edited, composing,
    /// became a gap or were removed) after the plan was made.
    let skippedCount: Int

    static let none = SubtitleBulkTextEditOutcome(appliedCount: 0, skippedCount: 0)
}

extension ContentViewModel {
    /// Applies `edits` as ONE text transaction (one Undo step).
    ///
    /// - A cue is rewritten only while its current text still equals the edit's
    ///   `beforeText`; otherwise it is skipped and never overwritten.
    /// - Gap rows, rows being composed, unknown ids, repeated ids and no-op
    ///   edits are skipped. Timing, ids, speakers and row order never change.
    /// - Nothing is published and no Undo entry exists when nothing applies.
    /// - The edit is not learning evidence: it never stages a correction
    ///   suggestion (PRODUCT_DEFINITION: automatic/Undo edits are not evidence).
    @discardableResult
    func applySubtitleBulkTextEdits(
        _ edits: [SubtitleBulkTextEdit],
        kind: SubtitleBulkTextEditKind
    ) -> SubtitleBulkTextEditOutcome {
        guard !edits.isEmpty else { return .none }
        let before = subtitles
        var indexByID: [UUID: Int] = [:]
        indexByID.reserveCapacity(before.count)
        for (offset, segment) in before.enumerated() where indexByID[segment.id] == nil {
            indexByID[segment.id] = offset
        }

        var after = before
        var seenIDs = Set<UUID>()
        var changedIDs = Set<UUID>()
        var skipped = 0
        for edit in edits {
            guard seenIDs.insert(edit.id).inserted,
                  edit.afterText != edit.beforeText,
                  let index = indexByID[edit.id] else {
                skipped += 1
                continue
            }
            let current = before[index]
            guard !current.isGap,
                  current.text == edit.beforeText,
                  !SubtitleTextCompositionState.isComposing(current.id) else {
                skipped += 1
                continue
            }
            after[index] = preanalyzingSpeakerAvatarPerformance(
                in: current.updatingText(edit.afterText)
            )
            changedIDs.insert(edit.id)
        }
        guard !changedIDs.isEmpty else {
            logBulkTextEdit(kind: kind, applied: 0, skipped: skipped, status: "nothing_applied")
            return SubtitleBulkTextEditOutcome(appliedCount: 0, skippedCount: skipped)
        }

        suppressCorrectionSuggestionRecording = true
        defer { suppressCorrectionSuggestionRecording = false }
        subtitles = after
        // A deliberate human rewrite supersedes the recognizer's confidence.
        whisperLowConfidenceSegmentIDs.subtract(changedIDs)
        registerSubtitleEdit(before: before, changedSegmentIDs: changedIDs)
        logBulkTextEdit(kind: kind, applied: changedIDs.count, skipped: skipped, status: "ok")
        return SubtitleBulkTextEditOutcome(appliedCount: changedIDs.count, skippedCount: skipped)
    }

    private func logBulkTextEdit(
        kind: SubtitleBulkTextEditKind,
        applied: Int,
        skipped: Int,
        status: String
    ) {
        // Counts only: caption text never enters diagnostics.
        logAutomation(
            "subtitle_bulk_text_edit",
            fields: [
                "kind": .string(kind.rawValue),
                "applied_segment_count": .int(applied),
                "skipped_segment_count": .int(skipped),
                "status": .string(status)
            ]
        )
    }
}

// MARK: - Editor panel bridge

/// The seam the subtitle editor panel uses to apply a bulk text edit without
/// holding the view model. It is injected through the SwiftUI environment by
/// the document host; when it is not injected the panel simply does not offer
/// Replace or Clean Up (search itself is unaffected).
struct SubtitleBulkTextEditBridge {
    let isAvailable: Bool
    private let applyEdits: @MainActor ([SubtitleBulkTextEdit], SubtitleBulkTextEditKind) -> SubtitleBulkTextEditOutcome

    static let unavailable = SubtitleBulkTextEditBridge(isAvailable: false) { _, _ in .none }

    init(
        isAvailable: Bool = true,
        apply: @escaping @MainActor ([SubtitleBulkTextEdit], SubtitleBulkTextEditKind) -> SubtitleBulkTextEditOutcome
    ) {
        self.isAvailable = isAvailable
        self.applyEdits = apply
    }

    /// `isLocked` mirrors the document-lock guard every other editing callback
    /// uses (for example while a foreground queue run owns the document).
    @MainActor
    init(model: ContentViewModel, isLocked: @escaping @MainActor () -> Bool = { false }) {
        self.init(isAvailable: true) { [weak model] edits, kind in
            guard let model, !isLocked() else { return .none }
            return model.applySubtitleBulkTextEdits(edits, kind: kind)
        }
    }

    @MainActor
    @discardableResult
    func apply(
        _ edits: [SubtitleBulkTextEdit],
        kind: SubtitleBulkTextEditKind
    ) -> SubtitleBulkTextEditOutcome {
        guard isAvailable else { return .none }
        return applyEdits(edits, kind)
    }
}

private struct SubtitleBulkTextEditBridgeKey: EnvironmentKey {
    static let defaultValue = SubtitleBulkTextEditBridge.unavailable
}

extension EnvironmentValues {
    var subtitleBulkTextEdit: SubtitleBulkTextEditBridge {
        get { self[SubtitleBulkTextEditBridgeKey.self] }
        set { self[SubtitleBulkTextEditBridgeKey.self] = newValue }
    }
}
