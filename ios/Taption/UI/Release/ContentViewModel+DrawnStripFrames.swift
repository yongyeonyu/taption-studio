import Foundation

/// FEAT-027 4b-iii, the drawing half's subtitle rows.
///
/// The strip and editor panel draw the drawn timeline — the clips are
/// projected, the waveform is projected and the length is the drawn one — so
/// the rows laid over them have to be projected too, or a subtitle that was
/// hidden with its clip stays on screen under the wrong footage.
/// `timelineSubtitles` stays stored, and write-backs (including timing-popup
/// edits and strip gestures) translate drawn frames back to stored frames.
///
/// The hard part is not the drawing, it is the return trip. The strip's gestures
/// speak drawn frames and every write is a stored frame, so each entry point has
/// to translate. The translation here is anchored on where the thing already is
/// rather than computed from the target alone: `FinalierTimelineMapping` has to
/// choose a side at a join, and that choice is a whole hidden clip wide. Taking
/// the same choice twice — once for the target, once for the anchor — cancels it,
/// so a gesture that moved nothing writes nothing, and one that crossed a delete
/// moves by the footage it crossed instead of by the drawn distance.
extension ContentViewModel {
    /// The timeline rows as they are drawn: a row inside a hidden clip is gone,
    /// one that crosses the edge is shortened, and every later row moves left with
    /// the footage under it.
    var timelineSubtitlesOnDrawnTimeline: [SubtitleSegment] {
        // Read first: a rebuild here replaces `timelineCache`, which drops the memo.
        let storedRows = timelineSubtitles
        let display = nleTimelineDisplay
        guard display.isCompressed else { return storedRows }
        if let cached = validDrawnTimelineRowsCache {
            return cached.rows
        }
#if DEBUG
        drawnTimelineProjectionCount += 1
#endif
        let rows = display.projectedSubtitles(storedRows)
        drawnTimelineRowsCache = DrawnTimelineRowsCache(
            clipsRevision: nleTimelineClipsRevision,
            displayFPS: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS),
            canvasFPS: canvasVideoState.normalizedFPS,
            rows: rows,
            frameIndex: nil
        )
        return rows
    }

    private var validDrawnTimelineRowsCache: DrawnTimelineRowsCache? {
        guard let cached = drawnTimelineRowsCache,
              cached.clipsRevision == nleTimelineClipsRevision,
              cached.displayFPS == FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS),
              cached.canvasFPS == canvasVideoState.normalizedFPS else {
            return nil
        }
        return cached
    }

    /// The playhead as a stored frame, for the gestures that search stored rows.
    ///
    /// `videoState.currentFrame` is drawn (FEAT-027): on a compressed timeline it
    /// counts only the footage on screen. The two boundary-alignment gestures build
    /// their lookup from `timelineSubtitles` and write stored frames, so searching
    /// with the drawn number picked the boundary nearest a frame that means
    /// something else — wrong by the whole length of the deletes before the
    /// playhead, and silently so.
    ///
    /// This inverse is a point conversion, not the anchored one the drag path uses,
    /// because there is no edge to hold in place: a playhead sitting exactly on a
    /// join resolves to one side, and both sides are the same pixel.
    var storedPlayheadFrame: Int {
        let drawn = videoState.currentFrame
        let display = nleTimelineDisplay
        guard display.isCompressed else { return drawn }
        return display.timelineFrame(forDisplayFrame: drawn)
    }

    /// The stored frame of a drawn frame that lies on a clip the strip shows.
    ///
    /// Anchored on the clip's own start rather than point-inverted: a kept clip
    /// never contains a hole, so the offset into it is the same number of frames
    /// on both timelines and no join bias is involved. A clip that is not drawn
    /// (unknown or hidden) falls back to the point inverse.
    func storedNLEClipFrame(forDrawnFrame drawnFrame: Int, inClip clipID: String) -> Int {
        let display = nleTimelineDisplay
        guard display.isCompressed else { return drawnFrame }
        guard let stored = nleTimelineClips.first(where: { $0.id == clipID }),
              let drawn = nleTimelineDrawnClips.first(where: { $0.id == clipID }) else {
            return display.timelineFrame(forDisplayFrame: drawnFrame)
        }
        return stored.timelineStartFrame + (drawnFrame - drawn.timelineStartFrame)
    }

    /// The drawn playhead held inside a clip whose span is given in stored
    /// frames, as the drawn frame an edit should focus.
    ///
    /// Only the start is mapped; the end is the start plus the length, because
    /// a kept clip contains no hole and the point mapping at a join picks the
    /// far side of it.
    func drawnNLEFocusFrame(withinStoredStart storedStart: Int, storedEnd: Int) -> Int {
        let drawnStart = nleTimelineDisplay.displayFrame(forTimelineFrame: storedStart)
        let drawnEnd = drawnStart + max(0, storedEnd - storedStart)
        return min(
            max(videoState.currentFrame, drawnStart),
            max(drawnStart, drawnEnd - 1)
        )
    }

    /// The drawn cut-candidate store re-expressed in stored frames, for the
    /// comparisons that run against stored clip edges.
    func storedCutBoundaryCandidates(
        fromDrawn store: TimelineCutBoundaryCandidateStore
    ) -> TimelineCutBoundaryCandidateStore {
        let display = nleTimelineDisplay
        guard display.isCompressed else { return store }
        return TimelineCutBoundaryCandidateStore(
            candidates: store.candidates.map { candidate in
                TimelineCutBoundaryCandidate(
                    frame: display.timelineFrame(forDisplayFrame: candidate.frame),
                    kind: candidate.kind,
                    origin: candidate.origin
                )
            },
            totalFrames: max(store.totalFrames, display.timelineFrameCount)
        )
    }

    /// The strip's hit-test index, rebuilt for the drawn rows so a tap lands on
    /// the block it is over rather than on whatever the stored row's times point
    /// at. The projection keeps ids, so selection by id is unaffected.
    ///
    /// Rebuilt rather than patched: the cache's index belongs to the stored rows
    /// and is what the write-back and the panel read.
    var timelineSubtitleFrameIndexOnDrawnTimeline: FrameClockSegmentIndex {
        guard nleTimelineDisplay.isCompressed else {
            return timelineSubtitleFrameIndex
        }
        let rows = timelineSubtitlesOnDrawnTimeline
        if let index = drawnTimelineRowsCache?.frameIndex {
            return index
        }
        let index = FrameClockSegmentIndex(
            subtitles: rows,
            fps: canvasVideoState.normalizedFPS
        )
        drawnTimelineRowsCache?.frameIndex = index
        return index
    }

    var displayedSubtitleFrameIndexOnDrawnTimeline: FrameClockSegmentIndex {
        guard nleTimelineDisplay.isCompressed else {
            return displayedSubtitleFrameIndex
        }
        let rows = timelineSubtitlesOnDrawnTimeline
        if let index = drawnTimelineRowsCache?.displayedFrameIndex {
            return index
        }
        let index = FrameClockSegmentIndex(
            subtitles: rows.filter { !$0.isGap },
            fps: canvasVideoState.normalizedFPS
        )
        drawnTimelineRowsCache?.displayedFrameIndex = index
        return index
    }

    var playbackBoundarySnapshotOnDrawnTimeline: PlaybackSubtitleSync.PlaybackBoundarySnapshot {
        guard nleTimelineDisplay.isCompressed else {
            return timelineDerivedState().playbackBoundarySnapshot
        }
        let frameIndex = timelineSubtitleFrameIndexOnDrawnTimeline
        if let snapshot = drawnTimelineRowsCache?.playbackBoundarySnapshot {
            return snapshot
        }
        let snapshot = PlaybackSubtitleSync.PlaybackBoundarySnapshot(
            frameIndex: frameIndex
        )
        drawnTimelineRowsCache?.playbackBoundarySnapshot = snapshot
        return snapshot
    }

    var timelinePresentationSegmentsOnDrawnTimeline: [TimelineSnapshot.Segment] {
        guard nleTimelineDisplay.isCompressed else {
            return timelineDerivedState().timelinePresentationSegments
        }
        let rows = timelineSubtitlesOnDrawnTimeline
        if let segments = drawnTimelineRowsCache?.presentationSegments {
            return segments
        }
        let segments = TimelineSnapshot.presentationSegments(
            from: rows,
            normalizedFPS: canvasVideoState.normalizedFPS
        )
        drawnTimelineRowsCache?.presentationSegments = segments
        return segments
    }

    /// The stored frame a drawn strip frame is asking for.
    ///
    /// `drawnAnchor` and `storedAnchor` are the same edge as the strip draws it
    /// and as the document holds it. Both point inverses are taken with the same
    /// join bias, so the bias cancels and only the movement survives.
    func storedStripFrame(
        _ drawnFrame: Int,
        anchoredAt drawnAnchor: Int,
        storedAnchor: Int
    ) -> Int {
        let display = nleTimelineDisplay
        guard display.isCompressed else { return drawnFrame }
        let target = display.timelineFrame(forDisplayFrame: drawnFrame)
        let anchorInverse = display.timelineFrame(forDisplayFrame: drawnAnchor)
        // The cancellation above needs the anchor to sit on kept footage, where
        // the inverse returns it to within a rounding frame. A stored edge inside
        // a hidden stretch is drawn on the join and inverts to the far side of
        // the hole, so the difference would jump the edge by the hole's width (or
        // move it without the drawing changing). There the drawn frame alone is
        // the answer; an edge that has not moved stays exactly where it was.
        guard abs(anchorInverse - storedAnchor) <= 1 else {
            return drawnFrame == drawnAnchor ? storedAnchor : target
        }
        return storedAnchor + target - anchorInverse
    }

    /// The stored frame of one edge of a stored row, and the drawn frame the strip
    /// shows that edge at. `nil` when the row is unknown, which the callers treat
    /// as "drop the gesture" rather than "guess zero".
    func stripEdgeAnchors(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge
    ) -> (drawn: Int, stored: Int)? {
        let fps = FrameClockSync.normalizeFPS(canvasVideoState.normalizedFPS)
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let stored = edge == .start ? range.lowerBound : range.upperBound
        return (nleTimelineDisplay.displayFrame(forTimelineFrame: stored), stored)
    }

    /// A boundary drag's target, in stored frames.
    func storedStripBoundaryFrame(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        drawnFrame: Int
    ) -> Int? {
        guard let anchors = stripEdgeAnchors(segmentID: segmentID, edge: edge) else {
            return nil
        }
        return storedStripFrame(
            drawnFrame,
            anchoredAt: anchors.drawn,
            storedAnchor: anchors.stored
        )
    }

    /// A block move's target start, in stored frames.
    func storedStripStartFrame(segmentID: UUID, drawnStartFrame: Int) -> Int? {
        stripEdgeAnchors(segmentID: segmentID, edge: .start).map {
            storedStripFrame(
                drawnStartFrame,
                anchoredAt: $0.drawn,
                storedAnchor: $0.stored
            )
        }
    }

    /// A multi-row move's target start, in stored frames.
    ///
    /// The selection's own start is the drawn anchor; the stored anchor is the
    /// leftmost selected row's start, which is the same edge on the document's
    /// timeline. Both are the selection's leading edge, so the pair describes one
    /// point seen twice.
    func storedStripSelectionStartFrame(
        selection: SubtitleSegmentSelectionActionState,
        drawnStartFrame: Int
    ) -> Int? {
        let selected = Set(selection.selectedSegmentIDs)
        let fps = FrameClockSync.normalizeFPS(canvasVideoState.normalizedFPS)
        guard let storedAnchor = subtitles
            .filter({ selected.contains($0.id) })
            .map({ FrameClockSync.segmentFrameRange(for: $0, fps: fps).lowerBound })
            .min() else {
            return nil
        }
        return storedStripFrame(
            drawnStartFrame,
            anchoredAt: nleTimelineDisplay.displayFrame(forTimelineFrame: storedAnchor),
            storedAnchor: storedAnchor
        )
    }

    /// The stored row a strip action is describing.
    ///
    /// The panel hands a stored row and the strip hands a drawn one, and both mean
    /// the same row. A real row is found by id, which the projection keeps. A
    /// synthetic gap has no stored row of its own, so it is matched by its
    /// neighbours — the real rows either side keep their ids through the
    /// projection, and the stored list has exactly one gap between the same two.
    ///
    /// `nil` means "no stored counterpart", and the callers leave the passed row
    /// alone: it then fails the identity guards downstream instead of being
    /// written at drawn times.
    func storedStripRow(_ row: SubtitleSegment) -> SubtitleSegment? {
        guard nleTimelineDisplay.isCompressed else { return row }
        let storedRows = timelineSubtitles
        if let exact = storedRows.first(where: { $0.id == row.id }) {
            return exact
        }
        // A real row is always in the stored list; not finding it means the strip
        // is holding something the document has already dropped.
        guard row.isGap else { return nil }
        let drawnRows = timelineSubtitlesOnDrawnTimeline
        guard let drawnIndex = drawnRows.firstIndex(where: { $0.id == row.id }) else {
            return nil
        }
        let previousRealID = drawnRows[..<drawnIndex].last(where: { !$0.isGap })?.id
        let nextRealID = drawnRows[(drawnIndex + 1)...].first(where: { !$0.isGap })?.id
        let storedPrevious = storedRows.firstIndex { $0.id == previousRealID }
        let storedNext = storedRows.firstIndex { $0.id == nextRealID }
        let candidates: [SubtitleSegment]
        switch (storedPrevious, storedNext) {
        case let (previous?, next?):
            // Two rows that project to the same start can order differently in the
            // drawn and the stored list; an empty span then, not a reversed range.
            candidates = previous + 1 < next ? Array(storedRows[(previous + 1)..<next]) : []
        case let (previous?, nil):
            candidates = Array(storedRows[(previous + 1)...])
        case let (nil, next?):
            candidates = Array(storedRows[..<next])
        case (nil, nil):
            candidates = storedRows
        }
        // Several saved seams can share the same two neighbours. Only
        // a unique projection onto the requested interval is safe to edit.
        let fps = canvasVideoState.normalizedFPS
        let wanted = FrameClockSync.segmentFrameRange(for: row, fps: fps)
        let matching = candidates.filter { candidate in
            guard candidate.isGap else { return false }
            let span = FrameClockSync.segmentFrameRange(for: candidate, fps: fps)
            return nleTimelineDisplay.displayFrame(forTimelineFrame: span.lowerBound) == wanted.lowerBound
                && nleTimelineDisplay.displayFrame(forTimelineFrame: span.upperBound) == wanted.upperBound
        }
        return matching.count == 1 ? matching.first : nil
    }

    /// Translates drawn timing-edit popup frames back to stored document frames.
    func storedTimingEditFrames(
        for segmentID: UUID,
        drawnStartFrame: Int,
        drawnEndFrame: Int
    ) -> (startFrame: Int, endFrame: Int)? {
        guard nleTimelineDisplay.isCompressed else {
            return (drawnStartFrame, max(drawnStartFrame + 1, drawnEndFrame))
        }
        guard let startAnchors = stripEdgeAnchors(segmentID: segmentID, edge: .start),
              let endAnchors = stripEdgeAnchors(segmentID: segmentID, edge: .end) else {
            return nil
        }
        let storedStart = drawnStartFrame < 0
            ? drawnStartFrame
            : storedStripFrame(
                drawnStartFrame,
                anchoredAt: startAnchors.drawn,
                storedAnchor: startAnchors.stored
            )
        let storedEnd = drawnEndFrame < 0
            ? drawnEndFrame
            : storedStripFrame(
                drawnEndFrame,
                anchoredAt: endAnchors.drawn,
                storedAnchor: endAnchors.stored
            )
        return (storedStart, max(storedStart + 1, storedEnd))
    }
}
