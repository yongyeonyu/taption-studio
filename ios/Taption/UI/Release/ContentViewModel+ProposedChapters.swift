import Foundation
import SwiftUI

// MARK: - Proposed chapter markers (FEAT-028 Phase 4 publishing)
//
// One transaction installs reviewed chapter titles as timeline chapter
// markers, the same marker owner the ruler and the YouTube chapter export use.
// Subtitles, timing and existing chapter titles never change.

nonisolated struct ProposedChapterMarker: Equatable, Sendable {
    /// Timeline seconds; snapped to the project frame grid here.
    let start: TimeInterval
    let title: String
}

/// A plain memo marker proposed by an AI task (for example a Shorts span
/// start or end). Memos never feed the chapter export.
nonisolated struct ProposedMemoMarker: Equatable, Sendable {
    let time: TimeInterval
    let memo: String
}

extension ContentViewModel {
    /// Applies `chapters` as ONE marker edit (one Undo step). A frame that
    /// already carries a chapter title is left alone; a plain memo marker on
    /// that frame gets the title; otherwise a new marker is added. Returns how
    /// many markers gained a chapter title.
    @discardableResult
    func applyProposedChapterMarkers(_ chapters: [ProposedChapterMarker]) -> Int {
        let fps = videoState.normalizedFPS
        // The timeline reaches at least the last subtitle, even before media
        // reports its length.
        let subtitleFrames = FrameClockSync.frame(for: subtitles.map(\.end).max() ?? 0, fps: fps, mode: .nearest) + 1
        let totalFrames = max(1, videoState.totalFrames, timelineCutBoundaryCandidates.totalFrames, subtitleFrames)
        let before = timelineMarkers.markers
        var store = timelineMarkers
        var applied = 0
        var seenFrames = Set<Int>()
        for chapter in chapters {
            let title = String(chapter.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
            let frame = FrameClockSync.clampedFrame(
                FrameClockSync.frame(for: max(0, chapter.start), fps: fps, mode: .nearest),
                totalFrames: totalFrames
            )
            guard !title.isEmpty, seenFrames.insert(frame).inserted else { continue }
            if let existing = store.nearestMarker(to: frame, maximumDistance: 0) {
                guard !existing.hasChapterTitle else { continue }
                store = store.updatingMemo(id: existing.id, memo: existing.label, chapterTitle: title)
            } else {
                let id = "marker-\(UUID().uuidString.lowercased())"
                store = store.adding(frame: frame, id: id, totalFrames: totalFrames)
                    .updatingMemo(id: id, memo: "", chapterTitle: title)
            }
            applied += 1
        }
        logAutomation(
            "proposed_chapter_markers_applied",
            fields: [
                "requested_count": .int(chapters.count),
                "applied_count": .int(applied),
                "status": .string(applied > 0 ? "ok" : "nothing_applied")
            ]
        )
        guard applied > 0 else { return 0 }
        timelineMarkers = store
        registerMarkerEdit(before: before)
        refreshMarkerUnsavedChanges()
        return applied
    }

    /// Applies `memos` as ONE marker edit (one Undo step). A frame whose
    /// marker already has a memo is left alone; an empty marker gets the memo;
    /// otherwise a new marker is added. Returns how many markers gained a memo.
    @discardableResult
    func applyProposedMemoMarkers(_ memos: [ProposedMemoMarker]) -> Int {
        let fps = videoState.normalizedFPS
        let subtitleFrames = FrameClockSync.frame(for: subtitles.map(\.end).max() ?? 0, fps: fps, mode: .nearest) + 1
        let totalFrames = max(1, videoState.totalFrames, timelineCutBoundaryCandidates.totalFrames, subtitleFrames)
        let before = timelineMarkers.markers
        var store = timelineMarkers
        var applied = 0
        var seenFrames = Set<Int>()
        for item in memos {
            let memo = String(item.memo.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2_000))
            let frame = FrameClockSync.clampedFrame(
                FrameClockSync.frame(for: max(0, item.time), fps: fps, mode: .nearest),
                totalFrames: totalFrames
            )
            guard !memo.isEmpty, seenFrames.insert(frame).inserted else { continue }
            if let existing = store.nearestMarker(to: frame, maximumDistance: 0) {
                guard existing.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                store = store.updatingMemo(id: existing.id, memo: memo)
            } else {
                let id = "marker-\(UUID().uuidString.lowercased())"
                store = store.adding(frame: frame, id: id, label: memo, totalFrames: totalFrames)
            }
            applied += 1
        }
        logAutomation(
            "proposed_memo_markers_applied",
            fields: [
                "requested_count": .int(memos.count),
                "applied_count": .int(applied),
                "status": .string(applied > 0 ? "ok" : "nothing_applied")
            ]
        )
        guard applied > 0 else { return 0 }
        timelineMarkers = store
        registerMarkerEdit(before: before)
        refreshMarkerUnsavedChanges()
        return applied
    }
}

/// The seam the AI settings panel uses to add chapter and memo markers, and
/// to move the playhead to a subtitle (transcript Q&A), without holding the
/// view model; injected by the document host. One bridge keeps the ContentView
/// environment chain short (device main-stack budget).
struct ProposedChapterMarkerBridge {
    let isAvailable: Bool
    private let applyChapters: @MainActor ([ProposedChapterMarker]) -> Int
    private let applyMemoMarkers: @MainActor ([ProposedMemoMarker]) -> Int
    private let jumpToSubtitleRow: @MainActor (UUID) -> Bool
    /// EMPHDS1213 stage 3: accepted AI emphasis, one Undo. Kept on this bridge
    /// so ContentView's environment chain does not grow (main-stack budget).
    private let applyEmphasisSpans: @MainActor ([(segmentID: UUID, span: SubtitleEmphasisSpan)]) -> Int
    /// EMPHDS1213 stage 5: the row menu's "remove emphasis", one Undo.
    private let removeEmphasisSpans: @MainActor (UUID) -> Bool

    static let unavailable = ProposedChapterMarkerBridge(isAvailable: false) { _ in 0 }

    init(
        isAvailable: Bool = true,
        applyMemos: @escaping @MainActor ([ProposedMemoMarker]) -> Int = { _ in 0 },
        jumpToSubtitle: @escaping @MainActor (UUID) -> Bool = { _ in false },
        applyEmphasis: @escaping @MainActor ([(segmentID: UUID, span: SubtitleEmphasisSpan)]) -> Int = { _ in 0 },
        removeEmphasis: @escaping @MainActor (UUID) -> Bool = { _ in false },
        apply: @escaping @MainActor ([ProposedChapterMarker]) -> Int
    ) {
        self.isAvailable = isAvailable
        self.applyChapters = apply
        self.applyMemoMarkers = applyMemos
        self.jumpToSubtitleRow = jumpToSubtitle
        self.applyEmphasisSpans = applyEmphasis
        self.removeEmphasisSpans = removeEmphasis
    }

    @MainActor
    init(model: ContentViewModel, isLocked: @escaping @MainActor () -> Bool = { false }) {
        self.init(
            isAvailable: true,
            applyMemos: { [weak model] memos in
                guard let model, !isLocked() else { return 0 }
                return model.applyProposedMemoMarkers(memos)
            },
            jumpToSubtitle: { [weak model] id in
                guard let model, model.subtitle(for: id) != nil else { return false }
                model.selectSubtitleAndSyncPlayback(id)
                return true
            },
            applyEmphasis: { [weak model] items in
                guard let model, !isLocked() else { return 0 }
                // A typing-effect line types its words out: no emphasis.
                let typing = Set(model.subtitleTypingEffect.lineIDs)
                return model.addSubtitleEmphasis(items.filter { !typing.contains($0.segmentID) })
            },
            removeEmphasis: { [weak model] id in
                guard let model, !isLocked(), !model.subtitleEmphasisSpans(for: id).isEmpty else { return false }
                model.removeAllSubtitleEmphasis(from: id)
                return true
            },
            apply: { [weak model] chapters in
                guard let model, !isLocked() else { return 0 }
                return model.applyProposedChapterMarkers(chapters)
            }
        )
    }

    @MainActor
    @discardableResult
    func applyMemos(_ memos: [ProposedMemoMarker]) -> Int {
        guard isAvailable else { return 0 }
        return applyMemoMarkers(memos)
    }

    /// Selects the subtitle and moves the playhead to it; false when the row
    /// no longer exists.
    @MainActor
    @discardableResult
    func jumpToSubtitle(_ id: UUID) -> Bool {
        guard isAvailable else { return false }
        return jumpToSubtitleRow(id)
    }

    /// Adds accepted emphasis as one Undo step; returns how many spans were
    /// really added.
    @MainActor
    @discardableResult
    func applyEmphasis(_ items: [(segmentID: UUID, span: SubtitleEmphasisSpan)]) -> Int {
        guard isAvailable else { return 0 }
        return applyEmphasisSpans(items)
    }

    /// Removes every emphasis of one caption as one Undo step.
    @MainActor
    @discardableResult
    func removeEmphasis(from segmentID: UUID) -> Bool {
        guard isAvailable else { return false }
        return removeEmphasisSpans(segmentID)
    }

    @MainActor
    @discardableResult
    func apply(_ chapters: [ProposedChapterMarker]) -> Int {
        guard isAvailable else { return 0 }
        return applyChapters(chapters)
    }
}

private struct ProposedChapterMarkerBridgeKey: EnvironmentKey {
    static let defaultValue = ProposedChapterMarkerBridge.unavailable
}

extension EnvironmentValues {
    var proposedChapterMarkers: ProposedChapterMarkerBridge {
        get { self[ProposedChapterMarkerBridgeKey.self] }
        set { self[ProposedChapterMarkerBridgeKey.self] = newValue }
    }
}
