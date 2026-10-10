import Foundation

struct SubtitleEditHistoryFocusTarget: Equatable, Sendable {
    let token: UUID
    let frame: Int
    let selectedSubtitleID: UUID?
}

/// Navigation metadata belongs to the history entry, not to the current
/// transport. It is optional so existing saved histories remain readable.
struct SubtitleEditHistoryNavigationAnchor: Equatable, Codable, Sendable {
    let frame: Int
    let fps: Double
    let selectedSubtitleID: UUID?

    func frame(at restoredFPS: Double) -> Int {
        FrameClockSync.frame(
            for: FrameClockSync.time(for: max(0, frame), fps: fps),
            fps: restoredFPS
        )
    }
}

enum SubtitleEditHistoryFocusResolver {
    static func resolve(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        preferredSelectedSubtitleID: UUID? = nil,
        preferredFrame: Int? = nil
    ) -> SubtitleEditHistoryFocusTarget? {
        let beforeByID = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        let afterByID = Dictionary(uniqueKeysWithValues: after.map { ($0.id, $0) })
        let changedAfter = after.filter { row in
            beforeByID[row.id].map { hasMeaningfulDifference($0, row) } ?? true
        }
        let changedBefore = before.filter { row in
            afterByID[row.id].map { hasMeaningfulDifference(row, $0) } ?? true
        }
        // Resolve in the restored document. Averaging the old and new ranges
        // of a moved caption can land in an unrelated gap between them.
        let candidates = changedAfter.isEmpty ? changedBefore : changedAfter
        guard let chosen = candidates.first(where: { $0.id == preferredSelectedSubtitleID })
            ?? nearestRow(in: candidates, to: preferredFrame, fps: fps) else { return nil }
        let range = FrameClockSync.segmentFrameRange(for: chosen, fps: fps)
        let frame = preferredFrame.flatMap { contains($0, in: range) ? $0 : nil }
            ?? range.lowerBound
        let limit = totalFrames > 0 ? totalFrames : FrameClockSync.maxUpperFrame(for: before + after, fps: fps)
        return target(frame: frame, rows: after, fps: fps, totalFrames: limit,
                      preferredID: changedAfter.isEmpty ? nil : chosen.id)
    }

    static func resolveRestore(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        selectionRows: [SubtitleSegment],
        beforeNLE: NLETimelineEditSnapshot,
        restoredNLE: NLETimelineEditSnapshot?,
        beforeMarkers: [TimelineMarker],
        restoredMarkers: [TimelineMarker]?,
        anchor: SubtitleEditHistoryNavigationAnchor?,
        fallbackFrame: Int,
        fps: Double,
        totalFrames: Int
    ) -> SubtitleEditHistoryFocusTarget {
        let anchorFrame = anchor?.frame(at: fps)
        if let subtitleTarget = resolve(
            before: before, after: after, fps: fps, totalFrames: totalFrames,
            preferredSelectedSubtitleID: anchor?.selectedSubtitleID,
            preferredFrame: anchorFrame
        ) {
            return target(frame: subtitleTarget.frame, rows: selectionRows, fps: fps,
                          totalFrames: totalFrames, preferredID: subtitleTarget.selectedSubtitleID)
        }

        if let restoredMarkers {
            let beforeByID = Dictionary(uniqueKeysWithValues: beforeMarkers.map { ($0.id, $0) })
            let afterByID = Dictionary(uniqueKeysWithValues: restoredMarkers.map { ($0.id, $0) })
            let changed = restoredMarkers.filter { beforeByID[$0.id] != $0 }
            let removed = beforeMarkers.filter { afterByID[$0.id] == nil }
            if let frame = nearestFrame((changed.isEmpty ? removed : changed).map(\.frame), to: anchorFrame) {
                return target(frame: frame, rows: selectionRows, fps: fps, totalFrames: totalFrames)
            }
        }

        if let restoredNLE {
            let beforeByID = Dictionary(uniqueKeysWithValues: beforeNLE.nleTimelineClips.map { ($0.id, $0) })
            let afterByID = Dictionary(uniqueKeysWithValues: restoredNLE.nleTimelineClips.map { ($0.id, $0) })
            let changed = restoredNLE.nleTimelineClips.filter { beforeByID[$0.id] != $0 }
            let removed = beforeNLE.nleTimelineClips.filter { afterByID[$0.id] == nil }
            let candidates = changed.isEmpty ? removed : changed
            if let clip = candidates.first(where: { $0.id == restoredNLE.selectedNLEClipID })
                ?? candidates.min(by: { lhs, rhs in
                    let reference = anchorFrame ?? 0
                    let lhsDistance = distance(reference, lower: lhs.timelineStartFrame, upper: lhs.timelineEndFrame)
                    let rhsDistance = distance(reference, lower: rhs.timelineStartFrame, upper: rhs.timelineEndFrame)
                    return lhsDistance == rhsDistance
                        ? lhs.timelineStartFrame < rhs.timelineStartFrame : lhsDistance < rhsDistance
                }) {
                let frame = anchorFrame.flatMap {
                    $0 >= clip.timelineStartFrame && $0 < clip.timelineEndFrame ? $0 : nil
                } ?? clip.timelineStartFrame
                return target(frame: frame, rows: selectionRows, fps: fps, totalFrames: totalFrames)
            }
            let changedCuts = Set(beforeNLE.cutBoundaries.map(\.frame))
                .symmetricDifference(Set(restoredNLE.cutBoundaries.map(\.frame)))
            if let frame = nearestFrame(Array(changedCuts), to: anchorFrame) {
                return target(frame: frame, rows: selectionRows, fps: fps, totalFrames: totalFrames)
            }
        }

        // Global presentation/overlay-only snapshots still return to their
        // recorded location. Old entries without an anchor cannot recover a
        // historical playhead that was never saved; keep their current frame.
        if restoredNLE == nil, let anchor,
           let row = selectionRows.first(where: { $0.id == anchor.selectedSubtitleID }) {
            let range = FrameClockSync.segmentFrameRange(for: row, fps: fps)
            let frame = anchorFrame.flatMap { contains($0, in: range) ? $0 : nil } ?? range.lowerBound
            return target(frame: frame, rows: selectionRows, fps: fps,
                          totalFrames: totalFrames, preferredID: row.id)
        }
        return target(frame: anchorFrame ?? fallbackFrame, rows: selectionRows, fps: fps,
                      totalFrames: totalFrames, preferredID: anchor?.selectedSubtitleID)
    }

    private static func target(
        frame: Int, rows: [SubtitleSegment], fps: Double, totalFrames: Int,
        preferredID: UUID? = nil
    ) -> SubtitleEditHistoryFocusTarget {
        let frame = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        let containing = rows.filter { contains(frame, in: FrameClockSync.segmentFrameRange(for: $0, fps: fps)) }
        let selected = containing.first(where: { $0.id == preferredID })
            ?? containing.first(where: { !$0.isGap }) ?? containing.first
        return SubtitleEditHistoryFocusTarget(token: UUID(), frame: frame, selectedSubtitleID: selected?.id)
    }

    private static func nearestRow(in rows: [SubtitleSegment], to frame: Int?, fps: Double) -> SubtitleSegment? {
        rows.min { lhs, rhs in
            let left = FrameClockSync.segmentFrameRange(for: lhs, fps: fps)
            let right = FrameClockSync.segmentFrameRange(for: rhs, fps: fps)
            if let frame {
                let a = distance(frame, lower: left.lowerBound, upper: left.upperBound)
                let b = distance(frame, lower: right.lowerBound, upper: right.upperBound)
                if a != b { return a < b }
            }
            if left.lowerBound != right.lowerBound { return left.lowerBound < right.lowerBound }
            if lhs.index != rhs.index { return lhs.index < rhs.index }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private static func nearestFrame(_ frames: [Int], to reference: Int?) -> Int? {
        frames.min { lhs, rhs in
            if let reference, abs(lhs - reference) != abs(rhs - reference) {
                return abs(lhs - reference) < abs(rhs - reference)
            }
            return lhs < rhs
        }
    }

    private static func contains(_ frame: Int, in range: ClosedRange<Int>) -> Bool {
        frame >= range.lowerBound && frame < range.upperBound
    }

    private static func distance(_ frame: Int, lower: Int, upper: Int) -> Int {
        if frame < lower { return lower - frame }
        if frame >= upper { return frame - max(lower, upper - 1) }
        return 0
    }

    private static func hasMeaningfulDifference(_ lhs: SubtitleSegment, _ rhs: SubtitleSegment) -> Bool {
        lhs.start != rhs.start || lhs.end != rhs.end || lhs.text != rhs.text ||
        lhs.speaker != rhs.speaker || lhs.speakerLineAssignments != rhs.speakerLineAssignments ||
        lhs.speakerAvatarLinePerformances != rhs.speakerAvatarLinePerformances ||
        lhs.isGap != rhs.isGap || lhs.source != rhs.source
    }
}
