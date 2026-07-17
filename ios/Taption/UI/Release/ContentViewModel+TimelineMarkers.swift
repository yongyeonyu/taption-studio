import AVFoundation
import Foundation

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
                source: "taption",
                detector: kind == .exact ? "timeline-cut-boundary-store" : "manual-vad-provisional-detection",
                status: kind == .exact ? "confirmed" : "provisional"
            )
        }
    }

    // MARK: - Owner-approved commercial-NLE UX candidate: user timeline markers

    /// Serializes the in-memory marker store to the persisted project shape.
    func currentProjectMarkersForPersistence() -> [AISSProjectMarker] {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(1, videoState.totalFrames)
        return timelineMarkers.markers.map { marker in
            let frame = FrameClockSync.clampedFrame(marker.frame, totalFrames: totalFrames)
            return AISSProjectMarker(
                id: marker.id,
                frame: frame,
                time: FrameClockSync.time(for: frame, fps: fps),
                fps: fps,
                label: marker.label,
                color: marker.colorHex,
                kind: marker.kind.rawValue
            )
        }
    }

    /// Rebuilds the in-memory marker store from a loaded project.
    func applyLoadedProjectMarkers(_ markers: [AISSProjectMarker]) {
        timelineMarkers = TimelineMarkerStore(
            markers: markers.map { marker in
                TimelineMarker(
                    id: marker.id,
                    frame: marker.frame,
                    label: marker.label,
                    colorHex: marker.color.isEmpty ? TimelineMarker.defaultColorHex : marker.color,
                    kind: TimelineMarkerKind(rawValueOrMemo: marker.kind)
                )
            }
        )
    }

    /// Drops a marker at the current playhead (or removes the one already
    /// sitting there — a toggle), then flags the edit for autosave.
    func toggleMarkerAtPlayhead() {
        let frame = videoState.currentFrame
        let totalFrames = max(1, videoState.totalFrames)
        let markersBeforeEdit = timelineMarkers.markers
        if let existing = timelineMarkers.nearestMarker(to: frame, maximumDistance: 0) {
            timelineMarkers = timelineMarkers.removing(id: existing.id)
            logAutomation("timeline_marker_removed", fields: ["frame": .int(frame)])
        } else {
            timelineMarkers = timelineMarkers.adding(
                frame: frame,
                id: "marker-\(UUID().uuidString.lowercased())",
                totalFrames: totalFrames
            )
            logAutomation("timeline_marker_added", fields: ["frame": .int(frame)])
        }
        registerMarkerEdit(before: markersBeforeEdit)
        refreshMarkerUnsavedChanges()
    }

    /// Adds a marker at an explicit frame (e.g. a segment start) if one is not
    /// already there. Used by the segment context menu.
    func addMarker(atFrame frame: Int) {
        _ = createMarker(atFrame: frame, source: "segment_context_menu")
    }

    @discardableResult
    func createMarker(atFrame frame: Int, source: String = "timeline_ruler") -> TimelineMarker? {
        let totalFrames = max(1, videoState.totalFrames)
        let clamped = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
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
            fields: ["frame": .int(clamped), "source": .string(source)]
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

    func updateMarkerMemo(id: String, memo: String, kind: TimelineMarkerKind? = nil) {
        guard let marker = timelineMarkers.marker(withID: id) else { return }
        let boundedMemo = String(memo.prefix(2_000))
        let resolvedKind = kind ?? marker.kind
        guard marker.label != boundedMemo || marker.kind != resolvedKind else { return }
        let markersBeforeEdit = timelineMarkers.markers
        timelineMarkers = timelineMarkers.updatingMemo(id: id, memo: boundedMemo, kind: resolvedKind)
        logAutomation(
            "timeline_marker_memo_updated",
            fields: [
                "marker_id": .string(id),
                "frame": .int(marker.frame),
                "memo_length": .int(boundedMemo.count),
                "kind": .string(resolvedKind.rawValue)
            ]
        )
        registerMarkerEdit(before: markersBeforeEdit)
        refreshMarkerUnsavedChanges()
    }

    func jumpToMarker(id: String) {
        guard let marker = timelineMarkers.marker(withID: id) else { return }
        jumpToFrame(marker.frame)
    }

    func jumpToAdjacentMarker(forward: Bool) {
        let frame = videoState.currentFrame
        let target = forward
            ? timelineMarkers.markerAfter(frame: frame)
            : timelineMarkers.markerBefore(frame: frame)
        guard let target else { return }
        jumpToFrame(target.frame)
    }
}
