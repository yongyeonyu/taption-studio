import FinalierDecorKit
import Foundation

/// Canvas time is always in displayed project frames, with an exclusive end.
nonisolated enum DecorStudioPolicy {
    static func setExit(_ effect: DecorAnimation.Entrance, on item: inout DecorItem) {
        item.animation.exit = effect
        if effect != .none, item.animation.exitFrames < 1 {
            item.animation.exitFrames = 12
        }
    }

    struct ClipMove {
        let original: Range<Int>
        let newStart: Int
    }

    enum TimeEdit {
        case cut([Range<Int>])
        case reorder([ClipMove])
        case insert(at: Int, count: Int)
        case closeGap(gap: Range<Int>, clipEnd: Int)

        static func trim(
            original: Range<Int>, updated: Range<Int>, leading: Bool,
            nextStart: Int?, updatedNextStart: Int?
        ) -> TimeEdit? {
            let removed = original.count - updated.count
            if removed > 0 {
                let start = leading ? original.lowerBound : original.upperBound - removed
                return .cut([start..<(start + removed)])
            }
            // A leading extension first consumes free space on the left. Only
            // the part beyond it shifts existing media inside the clip.
            if leading, updated.upperBound > original.upperBound {
                return .insert(at: original.lowerBound, count: updated.upperBound - original.upperBound)
            }
            if !leading, let nextStart, let updatedNextStart, updatedNextStart > nextStart {
                return .insert(at: nextStart, count: updatedNextStart - nextStart)
            }
            return nil
        }

        func apply(to document: DecorDocument) -> DecorDocument {
            switch self {
            case .reorder(let moves):
                let clips = moves.sorted { $0.original.lowerBound < $1.original.lowerBound }
                var copy = document
                // Only unambiguous, single-clip graphics travel with the source.
                // Search the original, non-overlapping single video track.
                for index in document.items.indices {
                    let item = document.items[index]
                    var low = 0
                    var high = clips.count
                    while low < high {
                        let middle = (low + high) / 2
                        if clips[middle].original.lowerBound <= item.startFrame { low = middle + 1 }
                        else { high = middle }
                    }
                    guard low > 0 else { continue }
                    let move = clips[low - 1]
                    guard item.endFrameExclusive <= move.original.upperBound else { continue }
                    let delta = move.newStart - move.original.lowerBound
                    copy.items[index].startFrame += delta
                    copy.items[index].endFrameExclusive += delta
                }
                return copy
            case .cut(let ranges):
                let removed = ranges.map {
                    DecorFrameRange(startFrame: $0.lowerBound, endFrameExclusive: $0.upperBound)
                }
                var copy = DecorTimeline.removingRanges(removed, from: document).document
                for index in copy.items.indices { DecorStudioPolicy.fitReplayIfNeeded(&copy.items[index]) }
                return copy
            case .insert(let frame, let count):
                return DecorTimeline.insertingGap(atFrame: frame, frames: count, into: document)
            case .closeGap(let gap, let end):
                // Only the selected clip moved. A graphic spanning the next
                // edit stays anchored to its original project time.
                guard !gap.isEmpty, gap.upperBound < end else { return document }
                var copy = document
                copy.items = document.items.compactMap { item in
                    guard item.endFrameExclusive <= end, item.endFrameExclusive > gap.lowerBound
                    else { return item }
                    var shifted = item
                    shifted.startFrame = min(item.startFrame, max(gap.lowerBound, item.startFrame - gap.count))
                    shifted.endFrameExclusive = max(gap.lowerBound, item.endFrameExclusive - gap.count)
                    guard shifted.frameCount > 0 else { return nil }
                    DecorStudioPolicy.fitReplayIfNeeded(&shifted)
                    return shifted
                }
                return copy
            }
        }
    }

    /// A later trim must not cut off the last stroke or leave its audio
    /// clock running beyond the last frame of a fitted layer.
    static func fitReplayIfNeeded(_ item: inout DecorItem) {
        guard case .drawing(let drawing) = item.content, drawing.playback == .fitEntrance else { return }
        item.animation.entranceFrames = min(item.animation.entranceFrames, max(1, item.frameCount))
    }

    /// Keep the caption itself editable. Speaker labels identify a placement
    /// chosen on this project's canvas, never a guessed face or voice position.
    static func bubble(
        text: String, speaker: String?, at frame: Int, in document: DecorDocument
    ) -> (sticker: DecorTextSticker, transform: DecorTransform) {
        let label = speaker?.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = label?.isEmpty == false ? label : nil
        var transform = DecorTransform(centerX: 0.5, centerY: 0.34)
        var tail = 90.0
        if let key {
            var bestStart = -1
            for item in document.items where !item.isHidden && item.startFrame <= frame && item.startFrame >= bestStart {
                guard case .text(let previous) = item.content, previous.captionBubble?.speaker == key else { continue }
                bestStart = item.startFrame
                transform.centerX = item.transform.centerX
                transform.centerY = item.transform.centerY
                tail = previous.backdrop?.tailAngleDegrees ?? 90
            }
        }
        var sticker = DecorTextSticker(
            text: text, fontSize: 144, fill: .solid("#131821"),
            backdrop: .init(shape: .bubbleRound, fillHex: "#FFFFFF", strokeHex: "#131821",
                            strokeWidth: 9, paddingX: 98, paddingY: 60, tailAngleDegrees: tail))
        sticker.captionBubble = .init(speaker: key)
        return (sticker, transform)
    }

    /// Never save a project's speaker label to the shared sticker shelf.
    static func templateContent(_ content: DecorContent) -> DecorContent {
        guard case .text(var sticker) = content else { return content }
        sticker.captionBubble?.speaker = nil
        return .text(sticker)
    }

    enum BubbleStyle: Hashable {
        case off, auto, round, square, thought, shout

        static func read(_ sticker: DecorTextSticker) -> Self {
            if sticker.captionBubble?.automaticShape == true { return .auto }
            switch sticker.backdrop?.shape {
            case .bubbleRound: return .round
            case .bubbleSquare: return .square
            case .bubbleThought: return .thought
            case .bubbleShout: return .shout
            default: return .off
            }
        }

        func apply(to sticker: inout DecorTextSticker) {
            guard self != .off else {
                if Self.read(sticker) != .off { sticker.backdrop = nil }
                sticker.captionBubble = nil
                return
            }
            var bubble = sticker.captionBubble ?? .init()
            bubble.automaticShape = self == .auto
            sticker.captionBubble = bubble
            var background = sticker.backdrop ?? DecorBackdrop(
                shape: .bubbleRound, fillHex: "#18202BE6", paddingX: 96, paddingY: 60)
            background.shape = switch self {
            case .square: .bubbleSquare
            case .thought: .bubbleThought
            case .shout: .bubbleShout
            default: .bubbleRound
            }
            if background.tailAngleDegrees == nil { background.tailAngleDegrees = 90 }
            sticker.backdrop = background
        }
    }

    static func canSequence(_ document: DecorDocument, selected: DecorItem) -> Bool {
        guard !selected.isLocked, !selected.isHidden, case .drawing(let ink) = selected.content,
              !ink.strokes.isEmpty else { return false }
        var count = 0
        var frames = selected.frameCount
        for item in document.items where item.startFrame == selected.startFrame && !item.isLocked && !item.isHidden {
            guard case .drawing(let drawing) = item.content, !drawing.strokes.isEmpty else { continue }
            count += 1
            frames = min(frames, item.frameCount)
        }
        return count >= 2 && frames >= count
    }

    /// A single edit either fits the selected ink to its bar or plays all
    /// visible, unlocked drawings starting together in stable back-to-front order.
    static func sequence(_ document: DecorDocument, selectedID: String, together: Bool) -> DecorDocument {
        guard let selected = document.items.first(where: { $0.id == selectedID }),
              case .drawing = selected.content, !selected.isLocked, !selected.isHidden else { return document }
        let start = selected.startFrame
        let indices = document.items.indices.filter { i in
            let item = document.items[i]
            guard case .drawing(let drawing) = item.content, !drawing.strokes.isEmpty,
                  !item.isLocked, !item.isHidden, item.startFrame == start else { return false }
            return together || item.id == selectedID
        }.sorted { (document.items[$0].layer, $0) < (document.items[$1].layer, $1) }
        guard indices.contains(where: { document.items[$0].id == selectedID }),
              !together || indices.count >= 2,
              let end = indices.map({ document.items[$0].endFrameExclusive }).min(),
              end - start >= indices.count else { return document }
        let weights = indices.map { index -> Double in
            guard case .drawing(let drawing) = document.items[index].content else { return 1 }
            return max(1, Double(DecorDrawingPlayback.inkTimes(drawing).totalMS) / max(0.1, drawing.speed))
        }
        // Reserve a frame per drawing before distributing the rest. Give the
        // finished composition a short hold, and keep each original out point.
        let available = end - start
        let extra = max(0, available - available / 8 - indices.count)
        let total = weights.reduce(0, +)
        var elapsed = 0.0
        var cursor = start
        var lastBoundary = start
        var next = document
        for (offset, index) in indices.enumerated() {
            guard case .drawing(var ink) = document.items[index].content else { continue }
            elapsed += weights[offset]
            let boundary = start + offset + 1 + Int((Double(extra) * elapsed / total).rounded())
            ink.playback = .fitEntrance
            next.items[index].content = .drawing(ink)
            next.items[index].startFrame = cursor
            next.items[index].animation.entranceFrames = min(600, boundary - lastBoundary)
            lastBoundary = boundary
            cursor += next.items[index].animation.entranceFrames
        }
        return next
    }
}
