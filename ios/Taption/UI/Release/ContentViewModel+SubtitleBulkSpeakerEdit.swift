import Foundation
import SwiftUI

// MARK: - Bulk speaker edit (FEAT-028 Phase 3 speaker review, ADR BYOA1213P3)
//
// One transaction installs a reviewed list of per-row speaker changes: the
// speaker counterpart of `applySubtitleBulkTextEdits`. Text, timing, ids and
// row order never change.

nonisolated struct SubtitleBulkSpeakerEdit: Equatable, Sendable {
    let id: UUID
    /// The speaker the plan saw; the row is skipped if it changed since.
    let beforeSpeaker: String?
    let afterSpeaker: String
}

extension ContentViewModel {
    /// Applies `edits` as ONE edit (one Undo step).
    ///
    /// - A row is changed only while its speaker still equals `beforeSpeaker`
    ///   and it carries one speaker for the whole row; otherwise it is skipped.
    /// - Gap rows, unknown ids, repeated ids and no-op edits are skipped.
    /// - Nothing is published and no Undo entry exists when nothing applies.
    @discardableResult
    func applySubtitleBulkSpeakerEdits(_ edits: [SubtitleBulkSpeakerEdit]) -> SubtitleBulkTextEditOutcome {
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
            let target = SpeakerPresentation.normalizedStoredSpeaker(edit.afterSpeaker)
            let expected = SpeakerPresentation.normalizedStoredSpeaker(edit.beforeSpeaker)
            guard seenIDs.insert(edit.id).inserted,
                  let target, target != expected,
                  let index = indexByID[edit.id] else {
                skipped += 1
                continue
            }
            let current = before[index]
            guard !current.isGap,
                  SpeakerPresentation.normalizedStoredSpeaker(current.speaker) == expected,
                  current.hasSingleSpeakerForAllLines else {
                skipped += 1
                continue
            }
            after[index] = current.updatingSpeaker(target)
            changedIDs.insert(edit.id)
        }
        logAutomation(
            "subtitle_bulk_speaker_edit",
            fields: [
                "applied_segment_count": .int(changedIDs.count),
                "skipped_segment_count": .int(skipped),
                "status": .string(changedIDs.isEmpty ? "nothing_applied" : "ok")
            ]
        )
        guard !changedIDs.isEmpty else {
            return SubtitleBulkTextEditOutcome(appliedCount: 0, skippedCount: skipped)
        }
        subtitles = after
        registerSubtitleEdit(before: before, changedSegmentIDs: changedIDs)
        statusMessage = AppUIStrings.subtitleSpeakerAssignedMessage
        return SubtitleBulkTextEditOutcome(appliedCount: changedIDs.count, skippedCount: skipped)
    }
}

extension SubtitleSegment {
    /// True when every line carries the row's speaker (or no per-line
    /// assignment exists), so changing the row's speaker loses nothing.
    nonisolated var hasSingleSpeakerForAllLines: Bool {
        guard let speakerLineAssignments, !speakerLineAssignments.isEmpty else { return true }
        let row = SpeakerPresentation.normalizedStoredSpeaker(speaker)
        return speakerLineAssignments.allSatisfy { SpeakerPresentation.normalizedStoredSpeaker($0) == row }
    }
}

// MARK: - Editor panel bridge

/// The seam the AI settings panel uses to apply speaker changes without
/// holding the view model; injected by the document host like
/// `SubtitleBulkTextEditBridge`.
struct SubtitleBulkSpeakerEditBridge {
    let isAvailable: Bool
    private let applyEdits: @MainActor ([SubtitleBulkSpeakerEdit]) -> SubtitleBulkTextEditOutcome

    static let unavailable = SubtitleBulkSpeakerEditBridge(isAvailable: false) { _ in .none }

    init(
        isAvailable: Bool = true,
        apply: @escaping @MainActor ([SubtitleBulkSpeakerEdit]) -> SubtitleBulkTextEditOutcome
    ) {
        self.isAvailable = isAvailable
        self.applyEdits = apply
    }

    @MainActor
    init(model: ContentViewModel, isLocked: @escaping @MainActor () -> Bool = { false }) {
        self.init(isAvailable: true) { [weak model] edits in
            guard let model, !isLocked() else { return .none }
            return model.applySubtitleBulkSpeakerEdits(edits)
        }
    }

    @MainActor
    @discardableResult
    func apply(_ edits: [SubtitleBulkSpeakerEdit]) -> SubtitleBulkTextEditOutcome {
        guard isAvailable else { return .none }
        return applyEdits(edits)
    }
}

private struct SubtitleBulkSpeakerEditBridgeKey: EnvironmentKey {
    static let defaultValue = SubtitleBulkSpeakerEditBridge.unavailable
}

extension EnvironmentValues {
    var subtitleBulkSpeakerEdit: SubtitleBulkSpeakerEditBridge {
        get { self[SubtitleBulkSpeakerEditBridgeKey.self] }
        set { self[SubtitleBulkSpeakerEditBridgeKey.self] = newValue }
    }
}
