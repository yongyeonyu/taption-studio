import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit

struct NLETimelineEditSnapshot: Equatable, Codable {
    let nleTimelineClips: [AISSProjectMappedClip]
    let timelineFillerState: TaptionTimelineFillerState
    let clipLinks: NLEClipLinks
    let nleClipTransitions: [NLEClipTransition]
    let nleClipTransitionDetails: [NLEClipTransitionDetails]
    let nleClipTransitionSubtitleAdjustments: [NLEClipTransitionSubtitleAdjustment]
    let selectedNLEClipID: String?
    let nleTimelinePrimaryFPS: Double
    let waveformSpeechRanges: [WaveformSpeechRange]
    let cutBoundaries: [AISSProjectCutBoundary]
    let markers: [TaptionProjectMarkerRecord]

    init(
        nleTimelineClips: [AISSProjectMappedClip],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        clipLinks: NLEClipLinks = .init(),
        nleClipTransitions: [NLEClipTransition] = [],
        nleClipTransitionDetails: [NLEClipTransitionDetails] = [],
        nleClipTransitionSubtitleAdjustments: [NLEClipTransitionSubtitleAdjustment] = [],
        selectedNLEClipID: String?,
        nleTimelinePrimaryFPS: Double,
        waveformSpeechRanges: [WaveformSpeechRange],
        cutBoundaries: [AISSProjectCutBoundary] = [],
        markers: [TaptionProjectMarkerRecord] = []
    ) {
        self.nleTimelineClips = nleTimelineClips
        self.timelineFillerState = timelineFillerState
        self.clipLinks = clipLinks
        self.nleClipTransitions = nleClipTransitions
        self.nleClipTransitionDetails = nleClipTransitionDetails
        self.nleClipTransitionSubtitleAdjustments =
            nleClipTransitionSubtitleAdjustments
        self.selectedNLEClipID = selectedNLEClipID
        self.nleTimelinePrimaryFPS = nleTimelinePrimaryFPS
        self.waveformSpeechRanges = waveformSpeechRanges
        self.cutBoundaries = cutBoundaries
        self.markers = markers
    }

    private enum CodingKeys: String, CodingKey {
        case nleTimelineClips
        case timelineFillerState
        case clipLinks
        case nleClipTransitions
        case nleClipTransitionDetails
        case nleClipTransitionSubtitleAdjustments
        case selectedNLEClipID
        case nleTimelinePrimaryFPS
        case waveformSpeechRanges
        case cutBoundaries
        case markers
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        nleTimelineClips = try container.decode(
            [AISSProjectMappedClip].self,
            forKey: .nleTimelineClips
        )
        clipLinks = try container.decodeIfPresent(NLEClipLinks.self, forKey: .clipLinks) ?? .init()
        timelineFillerState = try container.decodeIfPresent(
            TaptionTimelineFillerState.self,
            forKey: .timelineFillerState
        ) ?? .empty
        nleClipTransitions = try container.decodeIfPresent(
            [NLEClipTransition].self,
            forKey: .nleClipTransitions
        ) ?? []
        nleClipTransitionDetails = try container.decodeIfPresent(
            [NLEClipTransitionDetails].self,
            forKey: .nleClipTransitionDetails
        ) ?? []
        nleClipTransitionSubtitleAdjustments = try container.decodeIfPresent(
            [NLEClipTransitionSubtitleAdjustment].self,
            forKey: .nleClipTransitionSubtitleAdjustments
        ) ?? []
        selectedNLEClipID = try container.decodeIfPresent(
            String.self,
            forKey: .selectedNLEClipID
        )
        nleTimelinePrimaryFPS = try container.decode(
            Double.self,
            forKey: .nleTimelinePrimaryFPS
        )
        waveformSpeechRanges = try container.decodeIfPresent(
            [WaveformSpeechRange].self,
            forKey: .waveformSpeechRanges
        ) ?? []
        cutBoundaries = try container.decodeIfPresent(
            [AISSProjectCutBoundary].self,
            forKey: .cutBoundaries
        ) ?? []
        markers = try container.decodeIfPresent(
            [TaptionProjectMarkerRecord].self,
            forKey: .markers
        ) ?? []
    }
}

/// Translated-text change of one translation track, changed cues only
/// (`FEAT-028` Phase 3 review apply). `before` is the text the track holds
/// when the edit is applied and `after` the text it installs; Undo applies
/// `reversed`. Source subtitles, cue IDs and timing are never part of it.
struct SubtitleTranslationTextEdit: Equatable, Codable {
    struct Change: Equatable, Codable {
        let cueID: UUID
        let before: String
        let after: String
    }

    let trackID: UUID
    let changes: [Change]

    var reversed: SubtitleTranslationTextEdit {
        SubtitleTranslationTextEdit(
            trackID: trackID,
            changes: changes.map { Change(cueID: $0.cueID, before: $0.after, after: $0.before) }
        )
    }
}

/// Where an undo/redo splice landed: `currentRange` in the document before the
/// restore, `restoredRange` in the restored document. Rows outside both ranges
/// are identical, so the owner can publish a bounded replacement.
struct SubtitleEditHistoryReplacement: Equatable {
    let currentRange: Range<Int>
    let restoredRange: Range<Int>
}

struct SubtitleEditHistoryRestore: Equatable {
    let navigationAnchor: SubtitleEditHistoryNavigationAnchor?
    let subtitles: [SubtitleSegment]
    /// Bounded splice of this restore; nil when the caller cannot know it.
    let subtitleReplacement: SubtitleEditHistoryReplacement?
    /// False when the restored document equals the current one.
    let changesSubtitles: Bool
    let nleSnapshot: NLETimelineEditSnapshot?
    /// Marker document to restore, when the entry captured a marker change
    /// (owner: marker add/remove must be undoable). nil = leave markers alone.
    let markers: [TimelineMarker]?
    /// Source-subtitle overlay tables to restore, when the entry captured an
    /// overlay revision (new-structure projects only). nil = leave overlays
    /// alone, which is every legacy entry.
    let sourceOverlays: [String: NLESourceSubtitleOverlay]?
    /// Project presentation state to restore for avatar/default-style edits.
    /// nil keeps legacy subtitle-only entries byte-compatible.
    let subtitleStyle: SubtitleStyleSettings?
    /// Canvas presentation state to restore for canvas setting edits. nil keeps
    /// legacy history entries unchanged.
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings?
    /// Typing-effect line selection to restore (JAM1125A01). nil leaves it
    /// alone, which is every older entry.
    let typingEffect: SubtitleTypingEffectSettings?
    let emphasis: SubtitleEmphasis?
    /// Encoded decoration document to restore (TXTDCR1205). nil leaves it
    /// alone, which is every entry that did not edit decoration.
    let decor: Data?
    /// Translated text to install, already oriented for this restore. nil
    /// leaves translation tracks alone, which is every other entry.
    let translationTextEdit: SubtitleTranslationTextEdit?

    init(
        subtitles: [SubtitleSegment],
        nleSnapshot: NLETimelineEditSnapshot?,
        markers: [TimelineMarker]?,
        sourceOverlays: [String: NLESourceSubtitleOverlay]? = nil,
        subtitleStyle: SubtitleStyleSettings? = nil,
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings? = nil,
        typingEffect: SubtitleTypingEffectSettings? = nil,
        emphasis: SubtitleEmphasis? = nil,
        decor: Data? = nil,
        translationTextEdit: SubtitleTranslationTextEdit? = nil,
        subtitleReplacement: SubtitleEditHistoryReplacement? = nil,
        changesSubtitles: Bool = true,
        navigationAnchor: SubtitleEditHistoryNavigationAnchor? = nil
    ) {
        self.subtitles = subtitles
        self.navigationAnchor = navigationAnchor
        self.subtitleReplacement = subtitleReplacement
        self.changesSubtitles = changesSubtitles
        self.nleSnapshot = nleSnapshot
        self.markers = markers
        self.sourceOverlays = sourceOverlays
        self.subtitleStyle = subtitleStyle
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.typingEffect = typingEffect
        self.emphasis = emphasis
        self.decor = decor
        self.translationTextEdit = translationTextEdit
    }
}

/// Minimal reversible splice between two ordered subtitle documents. A normal
/// text/timing edit stores one removed and one inserted row instead of retaining
/// two 1,000-row arrays. Structural edits store only the changed contiguous
/// region; unchanged prefix/suffix rows stay in the live document.
struct SubtitleEditHistoryDelta: Equatable, Codable {
    let prefixCount: Int
    let removed: [SubtitleSegment]
    let inserted: [SubtitleSegment]

    static func make(
        before: [SubtitleSegment],
        after: [SubtitleSegment]
    ) -> SubtitleEditHistoryDelta {
        let commonLimit = min(before.count, after.count)
        var prefixCount = 0
        while prefixCount < commonLimit, before[prefixCount] == after[prefixCount] {
            prefixCount += 1
        }

        var suffixCount = 0
        while suffixCount < commonLimit - prefixCount,
              before[before.count - suffixCount - 1] == after[after.count - suffixCount - 1] {
            suffixCount += 1
        }

        return SubtitleEditHistoryDelta(
            prefixCount: prefixCount,
            removed: Array(before[prefixCount..<(before.count - suffixCount)]),
            inserted: Array(after[prefixCount..<(after.count - suffixCount)])
        )
    }

    static func make(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        beforeRange: Range<Int>,
        afterRange: Range<Int>
    ) -> SubtitleEditHistoryDelta? {
        guard beforeRange.lowerBound == afterRange.lowerBound,
              beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= before.count,
              afterRange.upperBound <= after.count else {
            return nil
        }
        return SubtitleEditHistoryDelta(
            prefixCount: beforeRange.lowerBound,
            removed: Array(before[beforeRange]),
            inserted: Array(after[afterRange])
        )
    }

    var storedSubtitleCount: Int {
        removed.count + inserted.count
    }

    var changesSubtitles: Bool { removed != inserted }

    /// Undo replaces the inserted rows with the removed rows.
    var revertReplacement: SubtitleEditHistoryReplacement {
        SubtitleEditHistoryReplacement(
            currentRange: prefixCount..<(prefixCount + inserted.count),
            restoredRange: prefixCount..<(prefixCount + removed.count)
        )
    }

    /// Redo replaces the removed rows with the inserted rows.
    var applyReplacement: SubtitleEditHistoryReplacement {
        SubtitleEditHistoryReplacement(
            currentRange: prefixCount..<(prefixCount + removed.count),
            restoredRange: prefixCount..<(prefixCount + inserted.count)
        )
    }

    func reverting(_ current: [SubtitleSegment]) -> [SubtitleSegment]? {
        replacing(inserted, with: removed, in: current)
    }

    func applying(_ current: [SubtitleSegment]) -> [SubtitleSegment]? {
        replacing(removed, with: inserted, in: current)
    }

    private func replacing(
        _ expected: [SubtitleSegment],
        with replacement: [SubtitleSegment],
        in source: [SubtitleSegment]
    ) -> [SubtitleSegment]? {
        let upperBound = prefixCount + expected.count
        guard prefixCount >= 0, upperBound <= source.count else { return nil }
        let range = prefixCount..<upperBound
        guard source[range].elementsEqual(expected) else { return nil }
        var result = source
        result.replaceSubrange(range, with: replacement)
        return result
    }
}

private struct SubtitleEditHistoryEntry: Equatable, Codable {
    let delta: SubtitleEditHistoryDelta
    let beforeNLE: NLETimelineEditSnapshot?
    let afterNLE: NLETimelineEditSnapshot?
    // Optional so previously persisted histories decode as nil (no markers).
    var beforeMarkers: [TimelineMarker]?
    var afterMarkers: [TimelineMarker]?
    // Source-subtitle overlay snapshots (new-structure projects only). Optional
    // so previously persisted histories decode as nil (no overlay change).
    var beforeSourceOverlays: [String: NLESourceSubtitleOverlay]?
    var afterSourceOverlays: [String: NLESourceSubtitleOverlay]?
    var beforeSubtitleStyle: SubtitleStyleSettings?
    var afterSubtitleStyle: SubtitleStyleSettings?
    var beforeVideoCanvasDisplaySettings: VideoCanvasDisplaySettings?
    var afterVideoCanvasDisplaySettings: VideoCanvasDisplaySettings?
    // Optional so older persisted histories decode as nil (JAM1125A01).
    var beforeTypingEffect: SubtitleTypingEffectSettings?
    var beforeEmphasis: SubtitleEmphasis?
    var afterTypingEffect: SubtitleTypingEffectSettings?
    var afterEmphasis: SubtitleEmphasis?
    // Optional so older persisted histories decode as nil (TXTDCR1205).
    var beforeDecor: Data?
    var afterDecor: Data?
    // Optional so older persisted histories decode as nil.
    var translationTextEdit: SubtitleTranslationTextEdit?
    /// Optional for older project histories. Undo/Redo carry the same edit
    /// location across both stacks rather than capturing later navigation.
    var navigationAnchor: SubtitleEditHistoryNavigationAnchor?
}

struct SubtitleEditHistory: Equatable, Codable {
    private var undoEntries: [SubtitleEditHistoryEntry] = []
    private var redoEntries: [SubtitleEditHistoryEntry] = []
    /// Row whose newest entry was committed mid-IME-composition, so the next
    /// text commit of that row folds into it. Session state, never persisted.
    private(set) var compositionEntrySegmentID: UUID?
    let limit: Int?

    init(limit: Int? = nil) {
        if let limit {
            let resolvedLimit = max(1, limit)
            self.limit = resolvedLimit
            // Undo registration is part of the synchronous edit callback.
            // Reserve the bounded stack once so edits 1/2/4/8/... do not
            // intermittently grow and copy the entry buffer on an input frame.
            undoEntries.reserveCapacity(resolvedLimit)
            redoEntries.reserveCapacity(resolvedLimit)
        } else {
            self.limit = nil
        }
    }

    var canUndo: Bool {
        !undoEntries.isEmpty
    }

    var canRedo: Bool {
        !redoEntries.isEmpty
    }

    var undoCount: Int {
        undoEntries.count
    }

    var redoCount: Int {
        redoEntries.count
    }

    var storedSubtitleCount: Int {
        undoEntries.reduce(0) { $0 + $1.delta.storedSubtitleCount }
            + redoEntries.reduce(0) { $0 + $1.delta.storedSubtitleCount }
    }

    mutating func registerChange(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        beforeNLE: NLETimelineEditSnapshot? = nil,
        afterNLE: NLETimelineEditSnapshot? = nil,
        beforeMarkers: [TimelineMarker]? = nil,
        afterMarkers: [TimelineMarker]? = nil,
        beforeSourceOverlays: [String: NLESourceSubtitleOverlay]? = nil,
        afterSourceOverlays: [String: NLESourceSubtitleOverlay]? = nil,
        beforeSubtitleStyle: SubtitleStyleSettings? = nil,
        afterSubtitleStyle: SubtitleStyleSettings? = nil,
        beforeVideoCanvasDisplaySettings: VideoCanvasDisplaySettings? = nil,
        afterVideoCanvasDisplaySettings: VideoCanvasDisplaySettings? = nil,
        beforeTypingEffect: SubtitleTypingEffectSettings? = nil,
        beforeEmphasis: SubtitleEmphasis? = nil,
        afterTypingEffect: SubtitleTypingEffectSettings? = nil,
        afterEmphasis: SubtitleEmphasis? = nil,
        beforeDecor: Data? = nil,
        afterDecor: Data? = nil,
        translationTextEdit: SubtitleTranslationTextEdit? = nil,
        navigationAnchor: SubtitleEditHistoryNavigationAnchor? = nil
    ) {
        guard before != after
                || beforeNLE != afterNLE
                || beforeMarkers != afterMarkers
                || beforeSourceOverlays != afterSourceOverlays
                || beforeSubtitleStyle != afterSubtitleStyle
                || beforeVideoCanvasDisplaySettings != afterVideoCanvasDisplaySettings
                || beforeTypingEffect != afterTypingEffect
                || beforeEmphasis != afterEmphasis
                || beforeDecor != afterDecor
                || translationTextEdit?.changes.isEmpty == false else { return }
        registerChange(
            delta: SubtitleEditHistoryDelta.make(before: before, after: after),
            beforeNLE: beforeNLE,
            afterNLE: afterNLE,
            beforeMarkers: beforeMarkers,
            afterMarkers: afterMarkers,
            beforeSourceOverlays: beforeSourceOverlays,
            afterSourceOverlays: afterSourceOverlays,
            beforeSubtitleStyle: beforeSubtitleStyle,
            afterSubtitleStyle: afterSubtitleStyle,
            beforeVideoCanvasDisplaySettings: beforeVideoCanvasDisplaySettings,
            afterVideoCanvasDisplaySettings: afterVideoCanvasDisplaySettings,
            beforeTypingEffect: beforeTypingEffect,
            beforeEmphasis: beforeEmphasis,
            afterTypingEffect: afterTypingEffect,
            afterEmphasis: afterEmphasis,
            beforeDecor: beforeDecor,
            afterDecor: afterDecor,
            translationTextEdit: translationTextEdit,
            navigationAnchor: navigationAnchor
        )
    }

    mutating func registerChange(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        beforeRange: Range<Int>,
        afterRange: Range<Int>,
        beforeNLE: NLETimelineEditSnapshot? = nil,
        afterNLE: NLETimelineEditSnapshot? = nil,
        navigationAnchor: SubtitleEditHistoryNavigationAnchor? = nil
    ) {
        if let boundedDelta = SubtitleEditHistoryDelta.make(
            before: before,
            after: after,
            beforeRange: beforeRange,
            afterRange: afterRange
        ) {
            // IMPORTANT!! A bounded timing edit already supplies its exact
            // splice. Comparing both complete documents before using it made a
            // late-project `I` press walk all 643 rows on the input frame.
            guard boundedDelta.removed != boundedDelta.inserted
                    || beforeNLE != afterNLE else {
                return
            }
            registerChange(
                delta: boundedDelta,
                beforeNLE: beforeNLE,
                afterNLE: afterNLE,
                beforeMarkers: nil,
                afterMarkers: nil,
                beforeSourceOverlays: nil,
                afterSourceOverlays: nil,
                beforeSubtitleStyle: nil,
                afterSubtitleStyle: nil,
                navigationAnchor: navigationAnchor
            )
            return
        }

        // Fail open for callers whose ranges cannot describe the documents.
        guard before != after || beforeNLE != afterNLE else { return }
        let delta = SubtitleEditHistoryDelta.make(before: before, after: after)
        registerChange(
            delta: delta,
            beforeNLE: beforeNLE,
            afterNLE: afterNLE,
            beforeMarkers: nil,
            afterMarkers: nil,
            beforeSourceOverlays: nil,
            afterSourceOverlays: nil,
            beforeSubtitleStyle: nil,
            afterSubtitleStyle: nil,
            navigationAnchor: navigationAnchor
        )
    }

    /// Exact structural-edit registration for an owner that already retains
    /// the replacement rows. This avoids retaining/passing a second full
    /// post-edit document after `subtitles` has synchronously committed it.
    mutating func registerChange(
        before: [SubtitleSegment],
        beforeRange: Range<Int>,
        inserted: [SubtitleSegment],
        beforeNLE: NLETimelineEditSnapshot? = nil,
        afterNLE: NLETimelineEditSnapshot? = nil,
        navigationAnchor: SubtitleEditHistoryNavigationAnchor? = nil
    ) {
        guard beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= before.count else {
            return
        }
        let delta = SubtitleEditHistoryDelta(
            prefixCount: beforeRange.lowerBound,
            removed: Array(before[beforeRange]),
            inserted: inserted
        )
        guard delta.removed != delta.inserted
                || beforeNLE != afterNLE else {
            return
        }
        registerChange(
            delta: delta,
            beforeNLE: beforeNLE,
            afterNLE: afterNLE,
            beforeMarkers: nil,
            afterMarkers: nil,
            beforeSourceOverlays: nil,
            afterSourceOverlays: nil,
            beforeSubtitleStyle: nil,
            afterSubtitleStyle: nil,
            navigationAnchor: navigationAnchor
        )
    }

    /// Single-row edit registration without retaining or passing a full
    /// pre/post document array. Avoids Swift `Array` Copy-on-Write cloning on
    /// every keystroke in large subtitle documents.
    mutating func registerSingleRowChange(
        index: Int,
        previousRow: SubtitleSegment,
        updatedRow: SubtitleSegment,
        beforeSourceOverlays: [String: NLESourceSubtitleOverlay]? = nil,
        afterSourceOverlays: [String: NLESourceSubtitleOverlay]? = nil,
        navigationAnchor: SubtitleEditHistoryNavigationAnchor? = nil
    ) {
        guard index >= 0,
              previousRow != updatedRow || beforeSourceOverlays != afterSourceOverlays else {
            return
        }
        registerChange(
            delta: SubtitleEditHistoryDelta(
                prefixCount: index,
                removed: [previousRow],
                inserted: [updatedRow]
            ),
            beforeNLE: nil,
            afterNLE: nil,
            beforeMarkers: nil,
            afterMarkers: nil,
            beforeSourceOverlays: beforeSourceOverlays,
            afterSourceOverlays: afterSourceOverlays,
            beforeSubtitleStyle: nil,
            afterSubtitleStyle: nil,
            navigationAnchor: navigationAnchor
        )
    }

    /// Folds a one-row text edit into the newest entry instead of pushing a
    /// new one. Used while an IME composition (Hangul jamo) is in flight, so
    /// undo never lands on a half-composed syllable such as '소설ㄱ'. Refuses
    /// unless the newest entry is a text-only edit of the same row whose
    /// result is still the live row, and nothing was undone since.
    mutating func foldTextEditIntoNewest(
        previousRow: SubtitleSegment,
        updatedRow: SubtitleSegment,
        afterSourceOverlays: [String: NLESourceSubtitleOverlay]? = nil
    ) -> Bool {
        let overlaysMatch: Bool
        if let afterSourceOverlays {
            overlaysMatch = newestOverlayPairCompatible(afterSourceOverlays: afterSourceOverlays)
        } else {
            overlaysMatch = undoEntries.last?.beforeSourceOverlays == nil
                && undoEntries.last?.afterSourceOverlays == nil
        }
        guard compositionEntrySegmentID == updatedRow.id,
              redoEntries.isEmpty,
              overlaysMatch,
              let newest = undoEntries.last,
              newest.delta.removed.count == 1,
              newest.delta.inserted.count == 1,
              newest.delta.inserted[0] == previousRow,
              newest.delta.removed[0].id == updatedRow.id,
              newest.beforeNLE == nil, newest.afterNLE == nil,
              newest.beforeMarkers == nil, newest.afterMarkers == nil,
              newest.beforeSubtitleStyle == nil, newest.afterSubtitleStyle == nil,
              newest.beforeVideoCanvasDisplaySettings == nil,
              newest.afterVideoCanvasDisplaySettings == nil,
              newest.beforeTypingEffect == nil, newest.afterTypingEffect == nil,
              newest.beforeEmphasis == nil, newest.afterEmphasis == nil,
              newest.translationTextEdit == nil else {
            return false
        }
        undoEntries.removeLast()
        let original = newest.delta.removed[0]
        let originalOverlays = newest.beforeSourceOverlays
        guard original != updatedRow || originalOverlays != afterSourceOverlays else {
            compositionEntrySegmentID = nil
            return true
        }
        undoEntries.append(
            SubtitleEditHistoryEntry(
                delta: SubtitleEditHistoryDelta(
                    prefixCount: newest.delta.prefixCount,
                    removed: [original],
                    inserted: [updatedRow]
                ),
                beforeNLE: nil,
                afterNLE: nil,
                beforeSourceOverlays: originalOverlays,
                afterSourceOverlays: afterSourceOverlays,
                navigationAnchor: newest.navigationAnchor
            )
        )
        return true
    }

    private func newestOverlayPairCompatible(
        afterSourceOverlays _: [String: NLESourceSubtitleOverlay]
    ) -> Bool {
        guard let newest = undoEntries.last else { return false }
        return newest.beforeSourceOverlays != nil && newest.afterSourceOverlays != nil
    }

    /// Marks (or clears) the newest entry as an in-flight composition commit
    /// of `segmentID`; see `foldTextEditIntoNewest`.
    mutating func setCompositionEntrySegmentID(_ segmentID: UUID?) {
        compositionEntrySegmentID = undoEntries.isEmpty ? nil : segmentID
    }

    mutating func undo(current: [SubtitleSegment]) -> [SubtitleSegment]? {
        undo(current: current, currentNLE: nil)?.subtitles
    }

    mutating func undo(
        current: [SubtitleSegment],
        currentNLE: NLETimelineEditSnapshot?
    ) -> SubtitleEditHistoryRestore? {
        compositionEntrySegmentID = nil
        guard let entry = undoEntries.popLast() else { return nil }
        guard let previous = entry.delta.reverting(current) else {
            undoEntries.append(entry)
            return nil
        }
        redoEntries.append(entry)
        trimRedoEntries()
        return SubtitleEditHistoryRestore(
            subtitles: previous,
            nleSnapshot: entry.beforeNLE,
            markers: entry.beforeMarkers,
            sourceOverlays: entry.beforeSourceOverlays,
            subtitleStyle: entry.beforeSubtitleStyle,
            videoCanvasDisplaySettings: entry.beforeVideoCanvasDisplaySettings,
            typingEffect: entry.beforeTypingEffect,
            emphasis: entry.beforeEmphasis,
            decor: entry.beforeDecor,
            translationTextEdit: entry.translationTextEdit?.reversed,
            subtitleReplacement: entry.delta.revertReplacement,
            changesSubtitles: entry.delta.changesSubtitles,
            navigationAnchor: entry.navigationAnchor
        )
    }

    mutating func redo(current: [SubtitleSegment]) -> [SubtitleSegment]? {
        redo(current: current, currentNLE: nil)?.subtitles
    }

    mutating func redo(
        current: [SubtitleSegment],
        currentNLE: NLETimelineEditSnapshot?
    ) -> SubtitleEditHistoryRestore? {
        compositionEntrySegmentID = nil
        guard let entry = redoEntries.popLast() else { return nil }
        guard let next = entry.delta.applying(current) else {
            redoEntries.append(entry)
            return nil
        }
        undoEntries.append(entry)
        trimUndoEntries()
        return SubtitleEditHistoryRestore(
            subtitles: next,
            nleSnapshot: entry.afterNLE,
            markers: entry.afterMarkers,
            sourceOverlays: entry.afterSourceOverlays,
            subtitleStyle: entry.afterSubtitleStyle,
            videoCanvasDisplaySettings: entry.afterVideoCanvasDisplaySettings,
            typingEffect: entry.afterTypingEffect,
            emphasis: entry.afterEmphasis,
            decor: entry.afterDecor,
            translationTextEdit: entry.translationTextEdit,
            subtitleReplacement: entry.delta.applyReplacement,
            changesSubtitles: entry.delta.changesSubtitles,
            navigationAnchor: entry.navigationAnchor
        )
    }

    mutating func reset() {
        // A project/test reset begins another editing session with the same
        // bounded history. Keep its storage so the first edits stay allocation
        // stable instead of rebuilding the buffers on the input frame.
        undoEntries.removeAll(keepingCapacity: true)
        redoEntries.removeAll(keepingCapacity: true)
        compositionEntrySegmentID = nil
    }

    private mutating func registerChange(
        delta: SubtitleEditHistoryDelta,
        beforeNLE: NLETimelineEditSnapshot?,
        afterNLE: NLETimelineEditSnapshot?,
        beforeMarkers: [TimelineMarker]? = nil,
        afterMarkers: [TimelineMarker]? = nil,
        beforeSourceOverlays: [String: NLESourceSubtitleOverlay]? = nil,
        afterSourceOverlays: [String: NLESourceSubtitleOverlay]? = nil,
        beforeSubtitleStyle: SubtitleStyleSettings? = nil,
        afterSubtitleStyle: SubtitleStyleSettings? = nil,
        beforeVideoCanvasDisplaySettings: VideoCanvasDisplaySettings? = nil,
        afterVideoCanvasDisplaySettings: VideoCanvasDisplaySettings? = nil,
        beforeTypingEffect: SubtitleTypingEffectSettings? = nil,
        beforeEmphasis: SubtitleEmphasis? = nil,
        afterTypingEffect: SubtitleTypingEffectSettings? = nil,
        afterEmphasis: SubtitleEmphasis? = nil,
        beforeDecor: Data? = nil,
        afterDecor: Data? = nil,
        translationTextEdit: SubtitleTranslationTextEdit? = nil,
        navigationAnchor: SubtitleEditHistoryNavigationAnchor? = nil
    ) {
        compositionEntrySegmentID = nil
        if let limit, undoEntries.count >= limit {
            // Trim before append so a full bounded buffer never expands to
            // `limit + 1` and reallocates merely to discard its oldest entry.
            undoEntries.removeFirst(undoEntries.count - limit + 1)
        }
        undoEntries.append(
            SubtitleEditHistoryEntry(
                delta: delta,
                beforeNLE: beforeNLE,
                afterNLE: afterNLE,
                beforeMarkers: beforeMarkers,
                afterMarkers: afterMarkers,
                beforeSourceOverlays: beforeSourceOverlays,
                afterSourceOverlays: afterSourceOverlays,
                beforeSubtitleStyle: beforeSubtitleStyle,
                afterSubtitleStyle: afterSubtitleStyle,
                beforeVideoCanvasDisplaySettings: beforeVideoCanvasDisplaySettings,
                afterVideoCanvasDisplaySettings: afterVideoCanvasDisplaySettings,
                beforeTypingEffect: beforeTypingEffect,
                beforeEmphasis: beforeEmphasis,
                afterTypingEffect: afterTypingEffect,
                afterEmphasis: afterEmphasis,
                beforeDecor: beforeDecor,
                afterDecor: afterDecor,
                translationTextEdit: translationTextEdit,
                navigationAnchor: navigationAnchor
            )
        )
        redoEntries.removeAll(keepingCapacity: true)
    }

    private mutating func trimUndoEntries() {
        guard let limit, undoEntries.count > limit else { return }
        undoEntries.removeFirst(undoEntries.count - limit)
    }

    private mutating func trimRedoEntries() {
        guard let limit, redoEntries.count > limit else { return }
        redoEntries.removeFirst(redoEntries.count - limit)
    }

    private enum CodingKeys: String, CodingKey {
        case undoEntries
        case redoEntries
        case limit
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        undoEntries = try container.decodeIfPresent([SubtitleEditHistoryEntry].self, forKey: .undoEntries) ?? []
        redoEntries = try container.decodeIfPresent([SubtitleEditHistoryEntry].self, forKey: .redoEntries) ?? []
        limit = try container.decodeIfPresent(Int.self, forKey: .limit).map { max(1, $0) }
        if let limit {
            // Persisted projects may restore a partially filled exact-capacity
            // array. Pay for the bounded capacity during decode, not on the
            // first user edit after opening the project.
            undoEntries.reserveCapacity(limit)
            redoEntries.reserveCapacity(limit)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(undoEntries, forKey: .undoEntries)
        try container.encode(redoEntries, forKey: .redoEntries)
        try container.encodeIfPresent(limit, forKey: .limit)
    }
}
