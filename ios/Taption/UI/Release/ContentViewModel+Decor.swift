import FinalierDecorKit
import Foundation

/// TXTDCR1205 bridge: the only place the app-wide model touches decoration.
/// Every committed change is one step of the shared Undo history and marks the
/// project unsaved. Subtitle text and timing are never changed here.
extension ContentViewModel {
    /// Frames per second decoration is timed on: the project's frame grid.
    var decorFPS: Double {
        FrameClockSync.normalizeFPS(
            videoState.totalFrames > 0 ? videoState.normalizedFPS : nleTimelinePrimaryFPS
        )
    }

    /// What the player needs to show decoration and commit an on-video edit.
    var decorCanvasBinding: DecorCanvasBinding {
        DecorCanvasBinding(decor: decor) { [weak self] item in
            self?.updateDecorItem(item.id) { $0 = item }
        }
    }

    /// What the Decoration tab needs: each closure is one undoable edit.
    var decorTabBinding: DecorTabBinding {
        DecorTabBinding(
            decor: decor,
            add: { [weak self] template in self?.addDecorTemplateAtPlayhead(template) },
            update: { [weak self] id, change in self?.updateDecorItem(id, change) },
            remove: { [weak self] id in self?.removeDecorItem(id) },
            duplicate: { [weak self] id in self?.duplicateDecorItem(id) },
            restack: { [weak self] id, move in self?.restackDecorItem(id, move) },
            library: DecorLibraryStore.shared,
            addFromSubtitle: { [weak self] in self?.addDecorStickerFromSubtitleAtPlayhead() != nil },
            addDrawing: { [weak self] drawing in self?.addDecorDrawingAtPlayhead(drawing) },
            setDrawingEffect: { [weak self] id, playback, speed in
                self?.setDecorDrawingEffect(id, playback: playback, speed: speed)
            },
            addBubble: { [weak self] in self?.addDecorStickerFromSubtitleAtPlayhead(asBubble: true) != nil },
            sequenceInk: { [weak self] id, together in
                guard let self else { return }
                self.commitDecor(DecorStudioPolicy.sequence(self.decor.document, selectedID: id, together: together))
            }
        )
    }

    /// A new sticker starts at the playhead and stays three seconds, or to the
    /// end of the video when that comes first.
    @discardableResult
    func addDecorTemplateAtPlayhead(_ template: DecorTemplate) -> String {
        addDecorItem(
            content: template.content,
            animation: template.animation,
            startFrame: videoState.currentFrame,
            frameCount: max(1, Int((decorFPS * 3).rounded()))
        )
    }

    /// The decoration an export burns in: nil when nothing would be drawn.
    var decorExportData: Data? {
        let visible = DecorDocument(items: decor.document.items.filter { !$0.isHidden && $0.frameCount > 0 })
        guard !visible.items.isEmpty else { return nil }
        return try? DecorDocumentCodec.encode(visible)
    }

    /// Turns the caption under the playhead into a sticker with the same words
    /// over the same frames. The caption itself is left exactly as it is.
    /// Returns nil when no caption with text is under the playhead.
    @discardableResult
    func addDecorStickerFromSubtitleAtPlayhead(asBubble: Bool = false) -> String? {
        let fps = decorFPS
        let frame = videoState.currentFrame
        let rows = nleTimelineDisplay.isCompressed ? timelineSubtitlesOnDrawnTimeline : subtitles
        guard let segment = rows.first(where: { segment in
            guard !segment.isGap else { return false }
            let start = Int((segment.start * fps).rounded())
            let end = Int((segment.end * fps).rounded())
            return frame >= start && frame < max(start + 1, end)
        }) else { return nil }
        let words = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return nil }
        let start = Int((segment.start * fps).rounded())
        let end = max(start + 1, Int((segment.end * fps).rounded()))
        if asBubble {
            let bubble = DecorStudioPolicy.bubble(
                text: words, speaker: segment.speaker, at: start, in: decor.document)
            return addDecorItem(content: .text(bubble.sticker), startFrame: start,
                                frameCount: end - start, transform: bubble.transform)
        }
        var sticker = DecorTextSticker(text: words)
        if case .text(let preset)? = DecorBuiltInPresets.textTemplates.first?.content {
            sticker = preset
            sticker.text = words
        }
        return addDecorItem(content: .text(sticker), startFrame: start, frameCount: end - start)
    }

    /// Handwriting starts at the playhead and stays long enough to be written
    /// out and then read: its replay plus two seconds, at least three seconds.
    @discardableResult
    func addDecorDrawingAtPlayhead(_ drawing: DecorDrawing) -> String {
        let fps = decorFPS
        let replay = drawing.playback == .none
            ? 0 : DecorDrawingPlayback.replayFrames(drawing, framesPerSecond: fps)
        return addDecorItem(
            content: .drawing(drawing),
            startFrame: videoState.currentFrame,
            frameCount: max(Int((fps * 3).rounded()), replay + Int((fps * 2).rounded()))
        )
    }

    /// HWFX1213: the writing effect of a handwriting sticker, like the typing
    /// effect of a caption: on or off, at one of the four speeds. A slower
    /// replay that would outlast the sticker lengthens it so the writing ends
    /// on screen, with one second to read it; it never shortens it.
    func setDecorDrawingEffect(_ id: String, playback: DecorDrawing.Playback, speed: Double) {
        let fps = decorFPS
        let total = videoState.totalFrames > 0 ? videoState.totalFrames : Int.max
        updateDecorItem(id) { item in
            guard case .drawing(var drawing) = item.content else { return }
            drawing.playback = playback
            drawing.speed = speed
            item.content = .drawing(drawing)
            guard playback != .none else { return }
            let needed = DecorDrawingPlayback.replayFrames(drawing.normalized(), framesPerSecond: fps)
                + Int(fps.rounded())
            if item.frameCount < needed {
                item.endFrameExclusive = min(total, item.startFrame + needed)
            }
        }
    }

    /// The NLE edit owns the undo entry and autosave. Never push a second
    /// entry, or restore a partial snapshot on a failed encode.
    func applyDecorTimeEdit(_ edit: DecorStudioPolicy.TimeEdit?) -> (before: Data, after: Data)? {
        guard let edit, !decor.document.items.isEmpty else { return nil }
        let original = decor.document
        let updated = edit.apply(to: original)
        guard updated != original,
              let before = try? DecorDocumentCodec.encode(original),
              let after = try? DecorDocumentCodec.encode(updated) else { return nil }
        decor.replace(updated)
        return (before, after)
    }

    /// Commits a new decoration document as one undoable edit.
    func commitDecor(_ next: DecorDocument) {
        let before = decor.document
        guard next != before else {
            decor.cancelPreview()
            return
        }
        decor.replace(next)
        subtitleEditHistory.registerChange(
            before: subtitles,
            after: subtitles,
            beforeDecor: try? DecorDocumentCodec.encode(before),
            afterDecor: try? DecorDocumentCodec.encode(next),
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        scheduleAutosaveBackupIfNeeded()
    }

    /// Undo and Redo hand back the encoded document an entry captured.
    func restoreDecorFromHistory(_ data: Data) {
        guard let document = try? DecorDocumentCodec.decode(data) else { return }
        decor.replace(document)
    }

    /// Changes one item and commits it. Does nothing when the id is unknown.
    func updateDecorItem(_ id: String, _ change: (inout DecorItem) -> Void) {
        var next = decor.document
        guard let index = next.items.firstIndex(where: { $0.id == id }) else { return }
        let priorCount = next.items[index].frameCount
        change(&next.items[index])
        if next.items[index].frameCount < priorCount {
            DecorStudioPolicy.fitReplayIfNeeded(&next.items[index])
        }
        next.items[index] = next.items[index].normalized()
        commitDecor(next)
    }

    /// Adds an item on top of the others and selects it.
    @discardableResult
    func addDecorItem(
        content: DecorContent, animation: DecorAnimation = .none, startFrame: Int, frameCount: Int,
        transform: DecorTransform = .centered
    ) -> String {
        var next = decor.document
        let id = UUID().uuidString.lowercased()
        // Without a loaded video there is no end to clamp to; the caption's
        // own frames still decide where the item ends.
        let total = videoState.totalFrames > 0 ? videoState.totalFrames : Int.max
        let start = min(max(0, startFrame), total - 1)
        let item = DecorItem(
            id: id,
            startFrame: start,
            endFrameExclusive: min(total, start + max(1, frameCount)),
            layer: DecorTimeline.frontLayer(in: next),
            transform: transform,
            animation: animation,
            content: content
        ).normalized()
        next.items.append(item)
        commitDecor(next)
        decor.selectedItemID = id
        return id
    }

    func removeDecorItem(_ id: String) {
        var next = decor.document
        next.items.removeAll { $0.id == id }
        commitDecor(next)
    }

    @discardableResult
    func duplicateDecorItem(_ id: String) -> String? {
        guard var copy = decor.document.items.first(where: { $0.id == id }) else { return nil }
        var next = decor.document
        copy.id = UUID().uuidString.lowercased()
        copy.layer = DecorTimeline.frontLayer(in: next)
        copy.transform.centerX += 0.03
        copy.transform.centerY += 0.03
        copy.isLocked = false
        next.items.append(copy.normalized())
        commitDecor(next)
        decor.selectedItemID = copy.id
        return copy.id
    }

    func restackDecorItem(_ id: String, _ move: DecorTimeline.StackMove) {
        commitDecor(DecorTimeline.restacked(id, move, in: decor.document))
    }
}
