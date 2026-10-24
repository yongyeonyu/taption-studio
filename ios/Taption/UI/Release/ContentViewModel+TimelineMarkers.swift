import AVFoundation
import Foundation
import FinalierProjectFormatKit

extension ContentViewModel {
    func currentProjectCutBoundariesForPersistence() -> [AISSProjectCutBoundary] {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(
            videoState.totalFrames,
            timelineCutBoundaryCandidates.totalFrames,
            timelineCutBoundaryCandidates.candidates.map(\.frame).max() ?? 0
        )
        guard totalFrames > 1 else { return [] }
        return timelineCutBoundaryCandidates.candidates.compactMap { candidate in
            let frame = FrameClockSync.clampedFrame(candidate.frame, totalFrames: totalFrames)
            guard frame > 0, frame < totalFrames else { return nil }
            let kind: AISSProjectCutBoundaryKind = candidate.kind == .exact ? .exact : .detected
            return AISSProjectCutBoundary(
                frame: frame,
                time: FrameClockSync.time(for: frame, fps: fps),
                fps: fps,
                kind: kind,
                source: candidate.origin.rawValue,
                detector: kind == .exact ? "timeline-cut-boundary-store" : "manual-vad-provisional-detection",
                status: kind == .exact ? "confirmed" : "provisional"
            )
        }
    }

    // MARK: - Owner-approved commercial-NLE UX candidate: user timeline markers

    /// Serializes the in-memory marker store to the persisted project shape.
    func currentProjectMarkersForPersistence() -> [TaptionProjectMarkerRecord] {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(1, videoState.totalFrames)
        return timelineMarkers.markers.map { marker in
            let frame = FrameClockSync.clampedFrame(marker.frame, totalFrames: totalFrames)
            return TaptionProjectMarkerRecord(
                id: marker.id,
                frame: frame,
                time: FrameClockSync.time(for: frame, fps: fps),
                fps: fps,
                label: marker.label,
                color: marker.colorHex,
                kind: marker.kind.rawValue,
                chapterTitle: marker.chapterTitle
            )
        }
    }

    /// Rebuilds the in-memory marker store from a loaded project.
    func applyLoadedProjectMarkers(_ markers: [TaptionProjectMarkerRecord]) {
        timelineMarkers = TimelineMarkerStore(
            markers: markers.map { marker in
                TimelineMarker(
                    id: marker.id,
                    frame: marker.frame,
                    label: marker.label,
                    colorHex: marker.color.isEmpty ? TimelineMarker.defaultColorHex : marker.color,
                    chapterTitle: marker.chapterTitle,
                    kind: TimelineMarkerKind(rawValueOrMemo: marker.kind)
                )
            }
        )
    }

    /// Adds a marker at an explicit frame (e.g. a segment start) if one is not
    /// already there. Used by the segment context menu.
    func addMarker(atFrame frame: Int) {
        _ = createMarker(atFrame: frame, source: "segment_context_menu")
    }

    /// The marker gesture and the release commit both resolve through this
    /// one frozen candidate set. Candidate construction is intentionally kept
    /// outside the per-frame model mutation path; the ruler requests it once
    /// when a marker drag begins and the model repeats the same pure lookup on
    /// release as a safety net for non-ruler callers (keyboard/context menu).
    private func markerSnapCandidates() -> [SubtitleBoundarySnapCandidate] {
        let magneticCutCandidates = timelineMagneticCutBoundaryCandidates()
        return SubtitleBoundarySnapping.candidates(
            from: subtitles,
            fps: videoState.normalizedFPS,
            totalFrames: max(
                videoState.totalFrames,
                magneticCutCandidates.totalFrames
            ),
            excluding: UUID(),
            speechRanges: waveformSpeechRanges,
            cutCandidates: magneticCutCandidates
        )
    }

    private func snappedMarkerFrame(_ frame: Int) -> Int {
        let magneticCutCandidates = timelineMagneticCutBoundaryCandidates()
        let totalFrames = max(
            1,
            videoState.totalFrames,
            magneticCutCandidates.totalFrames
        )
        let requested = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        return TimelineMarkerPlacementPolicy.snappedFrame(
            requestedFrame: requested,
            candidates: markerSnapCandidates(),
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames,
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
    }

    @discardableResult
    func createMarker(atFrame frame: Int, source: String = "timeline_ruler") -> TimelineMarker? {
        let totalFrames = max(
            1,
            videoState.totalFrames,
            timelineCutBoundaryCandidates.totalFrames
        )
        let requested = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        let clamped = snappedMarkerFrame(requested)
        if let existing = timelineMarkers.nearestMarker(to: clamped, maximumDistance: 0) {
            return existing
        }
        let marker = TimelineMarker(
            id: "marker-\(UUID().uuidString.lowercased())",
            frame: clamped
        )
        let markersBeforeEdit = timelineMarkers.markers
        timelineMarkers = timelineMarkers.adding(
            frame: clamped,
            id: marker.id,
            totalFrames: totalFrames
        )
        logAutomation(
            "timeline_marker_added",
            fields: [
                "frame": .int(clamped),
                "requested_frame": .int(requested),
                "snapped": .bool(requested != clamped),
                "source": .string(source)
            ]
        )
        registerMarkerEdit(before: markersBeforeEdit)
        refreshMarkerUnsavedChanges()
        return timelineMarkers.marker(withID: marker.id)
    }

    func removeMarker(id: String) {
        guard timelineMarkers.marker(withID: id) != nil else { return }
        let markersBeforeEdit = timelineMarkers.markers
        timelineMarkers = timelineMarkers.removing(id: id)
        logAutomation("timeline_marker_removed", fields: ["marker_id": .string(id)])
        registerMarkerEdit(before: markersBeforeEdit)
        refreshMarkerUnsavedChanges()
    }

    func updateMarkerMemo(id: String, memo: String, chapterTitle: String? = nil) {
        guard let marker = timelineMarkers.marker(withID: id) else { return }
        let boundedMemo = String(memo.prefix(2_000))
        let boundedChapter = chapterTitle.map { String($0.prefix(200)) } ?? marker.chapterTitle
        guard marker.label != boundedMemo || marker.chapterTitle != boundedChapter else { return }
        let markersBeforeEdit = timelineMarkers.markers
        timelineMarkers = timelineMarkers.updatingMemo(
            id: id,
            memo: boundedMemo,
            chapterTitle: boundedChapter
        )
        logAutomation(
            "timeline_marker_memo_updated",
            fields: [
                "marker_id": .string(id),
                "frame": .int(marker.frame),
                "memo_length": .int(boundedMemo.count),
                "chapter_title_length": .int(boundedChapter.count)
            ]
        )
        registerMarkerEdit(before: markersBeforeEdit)
        refreshMarkerUnsavedChanges()
    }

    /// Moves an existing marker without borrowing add-marker replacement
    /// behavior.  A destination collision is a visible refusal: neither the
    /// source marker nor the existing destination marker is deleted.
    @discardableResult
    func moveMarker(id: String, toFrame frame: Int) -> TimelineMarkerMoveResult {
        let totalFrames = max(
            1,
            videoState.totalFrames,
            timelineCutBoundaryCandidates.totalFrames
        )
        let requested = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        let destination = snappedMarkerFrame(requested)
        let markersBeforeEdit = timelineMarkers.markers
        let move = timelineMarkers.moving(
            id: id,
            toFrame: destination,
            totalFrames: totalFrames
        )
        guard move.result == .moved else {
            logAutomation(
                "timeline_marker_move_rejected",
                fields: [
                    "marker_id": .string(id),
                    "target_frame": .int(destination),
                    "requested_frame": .int(requested),
                    "result": .string(move.result.rawValue)
                ]
            )
            return move.result
        }
        timelineMarkers = move.store
        logAutomation(
            "timeline_marker_moved",
            fields: [
                "marker_id": .string(id),
                "target_frame": .int(destination),
                "requested_frame": .int(requested),
                "snapped": .bool(requested != destination),
                "result": .string(move.result.rawValue)
            ]
        )
        registerMarkerEdit(before: markersBeforeEdit)
        refreshMarkerUnsavedChanges()
        return move.result
    }

    func jumpToMarker(id: String) {
        guard let marker = timelineMarkers.marker(withID: id) else { return }
        jumpToFrame(marker.frame)
        announceMarkerContent(marker)
    }

    func jumpToAdjacentMarker(forward: Bool) {
        let frame = videoState.currentFrame
        let target = forward
            ? timelineMarkers.markerAfter(frame: frame)
            : timelineMarkers.markerBefore(frame: frame)
        guard let target else { return }
        jumpToFrame(target.frame)
        announceMarkerContent(target)
    }

    // MARK: - Owner (07-18 #9): marker content in the bottom status log

    /// "🏁 chapter · 📝 memo" (whichever fields are filled), or nil when the
    /// marker carries no text at all.
    nonisolated static func markerAnnouncementText(for marker: TimelineMarker) -> String? {
        var parts: [String] = []
        let chapter = marker.chapterTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !chapter.isEmpty {
            parts.append("🏁 " + chapter)
        }
        let memo = marker.label.trimmingCharacters(in: .whitespacesAndNewlines)
        if !memo.isEmpty {
            parts.append("📝 " + memo.replacingOccurrences(of: "\n", with: " "))
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    func announceMarkerContent(_ marker: TimelineMarker) {
        guard let text = Self.markerAnnouncementText(for: marker) else { return }
        statusMessage = text
    }

    /// Called from the playback subtitle sync tick: when the playhead crosses
    /// a marker frame while playing, its chapter/memo shows in the status
    /// log. Large jumps (seeks routed through the same tick) only move the
    /// baseline so a scrub does not spray every marker it flies over.
    func announcePlaybackMarkersIfCrossed(currentFrame: Int) {
        guard isPlaying else {
            lastMarkerAnnouncementCheckedFrame = nil
            return
        }
        let previous = lastMarkerAnnouncementCheckedFrame
        lastMarkerAnnouncementCheckedFrame = currentFrame
        guard let previous, currentFrame > previous else { return }
        let fps = max(1, videoState.normalizedFPS)
        guard currentFrame - previous <= FrameTimeQuantizer.frame(
            for: 2,
            fps: fps,
            mode: .nearest
        ) else { return }
        guard let crossed = timelineMarkers.lastMarker(
            after: previous,
            through: currentFrame
        ) else { return }
        announceMarkerContent(crossed)
    }
}
