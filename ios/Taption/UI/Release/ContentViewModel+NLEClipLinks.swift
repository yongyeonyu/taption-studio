import Foundation
import TaptionCoreEngine
import FinalierDecorKit

enum NLELinkedEdit {
    case reorder
    case trim(String)
    case visibility
}

extension ContentViewModel {
    var clipLinkLayout: NLEClipLinkLayout {
        NLEClipLinkLayout(nleTimelineClips, fps: nleTimelinePrimaryFPS, owners: clipLinks.trims)
    }

    func linkedCaptionsAfterMove(
        from entry: NLETimelineEditSnapshot, rows: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        let movedClips = nleTimelineClips
        let analysis = transcriptStore.snapshot.analysis
        func remap(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
            NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: entry.nleTimelineClips, updatedClips: movedClips,
                subtitles: segments, fps: entry.nleTimelinePrimaryFPS,
                speechTimelineAnalysis: analysis,
                vadSpeechRanges: entry.waveformSpeechRanges)
        }
        if entry.clipLinks.isEmpty && nleTrimClock.isIdentity {
            return remap(rows)
        }
        let old = NLEClipLinkLayout(entry.nleTimelineClips, fps: entry.nleTimelinePrimaryFPS,
                                    owners: entry.clipLinks.trims)
        return entry.clipLinks.movingCaptions(rows, from: old, to: clipLinkLayout, fallback: remap)
    }

    func previewLinkedDecor(
        from entry: NLETimelineEditSnapshot, rows: [SubtitleSegment], to clips: [AISSProjectMappedClip]
    ) {
        guard !decor.document.items.isEmpty || !entry.clipLinks.retained.isEmpty else { return }
        var draft = entry.clipLinks
        let fps = entry.nleTimelinePrimaryFPS
        let old = nleClipReorderPreviewLayoutPlan?.linkLayout
            ?? NLEClipLinkLayout(entry.nleTimelineClips, fps: fps, owners: draft.trims)
        let next = NLEClipLinkLayout(clips, fps: fps, owners: draft.trims)
        let attached = decor.document.items.contains { $0.attachment != nil }
        let cues = attached ? draft.movingCaptions(rows, from: old, to: next) { $0 } : []
        decor.previewReorder(draft.projecting(decor.document, from: old, to: next, subtitles: cues))
    }

    func applyLinkedEdit(_ edit: NLELinkedEdit, from entry: NLETimelineEditSnapshot) -> (before: Data, after: Data)? {
        decor.previewReorder(nil)
        var links = entry.clipLinks
        if case .trim(let id) = edit {
            links.recordTrim(of: id, before: entry.nleTimelineClips, after: nleTimelineClips)
        }
        let next = NLEClipLinkLayout(nleTimelineClips, fps: nleTimelinePrimaryFPS, owners: links.trims)
        if !links.pins.isEmpty {
            let pinned = links.applyingPins(subtitles, in: next)
            if pinned != subtitles { subtitles = pinned }
        }
        let old = NLEClipLinkLayout(entry.nleTimelineClips, fps: entry.nleTimelinePrimaryFPS,
                                    owners: entry.clipLinks.trims)
        let original = decor.document
        let updated = links.projecting(original, from: old, to: next, subtitles: subtitles)
        guard updated != original else {
            clipLinks = links
            return nil
        }
        guard let before = try? DecorDocumentCodec.encode(original),
              let after = try? DecorDocumentCodec.encode(updated) else { return nil }
        clipLinks = links
        decor.replace(updated)
        return (before, after)
    }
}

/// A row is an editable projection, never a second copy of subtitle text.
struct NLEClipLinkRow: Identifiable {
    let id: String
    let reference: String
    let subtitleID: UUID?
    let decorID: String?
    let text: String
    let symbol: String
    let offset: Int
    let playback: Range<Int>
    let duration: Int
    let pinned: Bool
}

extension ContentViewModel {
    func clipLinkRows(for id: String) -> [NLEClipLinkRow] {
        let layout = clipLinkLayout
        guard let clip = layout.clips.first(where: { $0.id == id }),
              let group = layout.groups[id] else { return [] }
        let head = clip.timelineStartFrame - group.lowerBound
        var result: [NLEClipLinkRow] = []
        func add(_ key: String, row: UUID?, sticker: String?, title: String, symbol: String, stored: Range<Int>) {
            let pin = clipLinks.pins[key]
            guard (pin?.reference ?? layout.owner(at: stored.lowerBound)) == id else { return }
            let drawn = layout.drawn(stored)
            guard !drawn.isEmpty else { return }
            let offset = pin.map { max(0, min($0.offset, group.count - 1)) - head }
                ?? (stored.lowerBound - clip.timelineStartFrame)
            result.append(.init(id: key, reference: id, subtitleID: row, decorID: sticker, text: title,
                                symbol: symbol, offset: offset, playback: drawn,
                                duration: pin?.length ?? stored.count, pinned: pin != nil))
        }
        for row in subtitles where !row.isGap && row.start >= 0 {
            add(NLEClipLinks.caption(row.id), row: row.id, sticker: nil, title: row.text,
                symbol: "captions.bubble", stored: layout.range(of: row))
        }
        for item in decor.document.items where item.attachment == nil {
            let span = item.startFrame..<item.endFrameExclusive
            let retained = clipLinks.retained[item.id]
            let stored = retained?.displayed == span ? retained?.stored : nil
            let title: String
            if case .text(let text) = item.content { title = text.text }
            else { title = "" }
            add(NLEClipLinks.sticker(item.id), row: nil, sticker: item.id, title: title,
                symbol: DecorEmoticonCanvasLayout.symbolName(for: DecorEmoticonCanvasLayout.kind(of: item.content)),
                stored: stored ?? layout.stored(span))
        }
        return result.sorted { ($0.playback.lowerBound, $0.id) < ($1.playback.lowerBound, $1.id) }
    }

    /// Both the clip-wide and single-item actions enter history exactly once.
    /// Resolve current IDs again so a stale sheet cannot restore a deleted item.
    func changeClipLinks(
        _ keys: Set<String>, on reference: String, target: String?, offset: Int? = nil
    ) {
        guard !isNLEClipReorderPreviewSessionActive, !isSubtitleVideoExportInProgress else { return }
        let layout = clipLinkLayout
        let entries = clipLinkRows(for: reference).filter { keys.contains($0.id) }
        guard !entries.isEmpty else { return }
        let before = currentNLETimelineEditSnapshot()
        let original = decor.document
        let oldRows = subtitles
        var rows = oldRows, document = original, links = clipLinks
        let indices = Dictionary(oldRows.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        let itemIndices = Dictionary(original.items.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        let destination = layout.clips.first { $0.id == target }
        for entry in entries {
            if target == nil {
                if !entry.pinned, let group = layout.groups[reference],
                   let clip = layout.clips.first(where: { $0.id == reference }) {
                    let fullOffset = clip.timelineStartFrame - group.lowerBound + entry.offset
                    links.pins[entry.id] = .init(reference: reference, offset: fullOffset,
                                                 playback: entry.playback, length: entry.duration)
                    if let id = entry.decorID { links.retained[id] = nil }
                }
                continue
            }
            guard let clip = destination, let group = layout.groups[clip.id] else { return }
            if !entry.pinned && clip.id == reference && offset == nil { continue }
            let stored: Range<Int>
            if offset == nil, let pin = links.pins[entry.id], pin.reference == clip.id {
                guard let original = pin.reconnect(in: group) else { continue }
                stored = original
            } else {
                let last = clip.timelineEndFrame - clip.timelineStartFrame - 1
                let start = clip.timelineStartFrame + max(0, min(last, offset ?? entry.offset))
                guard entry.duration > 0 else { continue }
                stored = start..<(start + min(group.upperBound - start, entry.duration))
            }
            let drawn = layout.drawn(stored)
            links.pins.removeValue(forKey: entry.id)
            if let id = entry.subtitleID, let index = indices[id] {
                rows[index] = rows[index].updatingTiming(startFrame: stored.lowerBound, endFrame: stored.upperBound, fps: layout.fps)
            } else if let id = entry.decorID, let index = itemIndices[id] {
                if drawn.isEmpty {
                    links.retained[id] = .init(stored: stored, displayed: nil, position: index,
                                                concealed: document.items[index])
                } else {
                    document.items[index].startFrame = drawn.lowerBound
                    document.items[index].endFrameExclusive = drawn.upperBound
                    links.retained[id] = layout.stored(drawn) == stored ? nil :
                        .init(stored: stored, displayed: drawn, position: index, concealed: nil)
                }
            }
        }
        document.items.removeAll { links.retained[$0.id]?.concealed != nil }
        guard rows != oldRows || links != clipLinks || document != original else { return }
        var beforeDecor: Data?, afterDecor: Data?
        if document != original {
            guard let first = try? DecorDocumentCodec.encode(original),
                  let last = try? DecorDocumentCodec.encode(document) else { return }
            beforeDecor = first
            afterDecor = last
            decor.replace(document)
        }
        clipLinks = links
        let oldOverlays = usesSourceSubtitleStructure ? normalizedSourceSubtitleOverlays : nil
        if rows != oldRows {
            subtitles = rows.sorted { ($0.start, $0.index) < ($1.start, $1.index) }
            _ = applySourceSubtitleWriteBackIfNeeded(before: oldRows)
        }
        let newOverlays = usesSourceSubtitleStructure ? normalizedSourceSubtitleOverlays : nil
        subtitleEditHistory.registerChange(
            before: oldRows, after: subtitles, beforeNLE: before, afterNLE: currentNLETimelineEditSnapshot(),
            beforeSourceOverlays: oldOverlays == newOverlays ? nil : oldOverlays,
            afterSourceOverlays: oldOverlays == newOverlays ? nil : newOverlays,
            beforeDecor: beforeDecor, afterDecor: afterDecor, navigationAnchor: subtitleHistoryNavigationAnchor)
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        refreshSubtitleUnsavedChanges()
        refreshNLETimelineUnsavedChanges()
    }
}
