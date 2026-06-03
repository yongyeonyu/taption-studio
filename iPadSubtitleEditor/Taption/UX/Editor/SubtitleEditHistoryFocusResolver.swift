import Foundation

struct SubtitleEditHistoryFocusTarget: Equatable, Sendable {
    let token: UUID
    let frame: Int
    let selectedSubtitleID: UUID?
}

enum SubtitleEditHistoryFocusResolver {
    private struct FocusCandidate: Sendable {
        let segmentID: UUID?
        let lowerFrame: Int
        let upperFrame: Int
    }

    static func resolve(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        preferredSelectedSubtitleID: UUID? = nil
    ) -> SubtitleEditHistoryFocusTarget? {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let beforeRows = before.filter { !$0.isGap }
        let afterRows = after.filter { !$0.isGap }
        let beforeByID = Dictionary(uniqueKeysWithValues: beforeRows.map { ($0.id, $0) })
        let afterByID = Dictionary(uniqueKeysWithValues: afterRows.map { ($0.id, $0) })

        var focusCandidates: [FocusCandidate] = []
        var changedAfterIDs = Set<UUID>()

        for afterRow in afterRows {
            guard let beforeRow = beforeByID[afterRow.id] else {
                focusCandidates.append(candidate(for: afterRow, fps: normalizedFPS))
                changedAfterIDs.insert(afterRow.id)
                continue
            }

            guard hasMeaningfulDifference(beforeRow, afterRow) else { continue }
            focusCandidates.append(candidate(for: beforeRow, fps: normalizedFPS))
            focusCandidates.append(candidate(for: afterRow, fps: normalizedFPS))
            changedAfterIDs.insert(afterRow.id)
        }

        for beforeRow in beforeRows where afterByID[beforeRow.id] == nil {
            focusCandidates.append(candidate(for: beforeRow, fps: normalizedFPS))
        }

        guard let minimumFrame = focusCandidates.map(\.lowerFrame).min(),
              let maximumFrame = focusCandidates.map(\.upperFrame).max() else {
            return nil
        }

        let resolvedTotalFrames = max(
            totalFrames,
            maximumFrame,
            FrameClockSync.maxUpperFrame(for: afterRows.isEmpty ? beforeRows : afterRows, fps: normalizedFPS)
        )
        let targetFrame = FrameClockSync.clampedFrame(
            minimumFrame + ((maximumFrame - minimumFrame) / 2),
            totalFrames: resolvedTotalFrames
        )

        let selectedSubtitleID = resolvedSelectedSubtitleID(
            in: afterRows,
            changedAfterIDs: changedAfterIDs,
            preferredSelectedSubtitleID: preferredSelectedSubtitleID,
            focusCandidates: focusCandidates,
            frame: targetFrame,
            fps: normalizedFPS
        )

        return SubtitleEditHistoryFocusTarget(
            token: UUID(),
            frame: targetFrame,
            selectedSubtitleID: selectedSubtitleID
        )
    }

    private static func resolvedSelectedSubtitleID(
        in afterRows: [SubtitleSegment],
        changedAfterIDs: Set<UUID>,
        preferredSelectedSubtitleID: UUID?,
        focusCandidates: [FocusCandidate],
        frame: Int,
        fps: Double
    ) -> UUID? {
        guard !afterRows.isEmpty else { return nil }

        if let preferredSelectedSubtitleID,
           changedAfterIDs.contains(preferredSelectedSubtitleID),
           afterRows.contains(where: { $0.id == preferredSelectedSubtitleID }) {
            return preferredSelectedSubtitleID
        }

        let changedAfterRows = afterRows.filter { changedAfterIDs.contains($0.id) }
        if let nearestChangedRow = changedAfterRows.min(
            by: { lhs, rhs in
                compareDistanceToFrame(lhs, rhs, frame: frame, fps: fps)
            }
        ) {
            return nearestChangedRow.id
        }

        if let frameFocusedID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: afterRows,
            frame: frame,
            fps: fps
        ) {
            return frameFocusedID
        }

        return nearestCandidateSegmentID(
            focusCandidates: focusCandidates,
            afterRows: afterRows,
            frame: frame,
            fps: fps
        )
    }

    private static func nearestCandidateSegmentID(
        focusCandidates: [FocusCandidate],
        afterRows: [SubtitleSegment],
        frame: Int,
        fps: Double
    ) -> UUID? {
        let afterIDs = Set(afterRows.map(\.id))
        let candidateIDs = focusCandidates.compactMap(\.segmentID).filter { afterIDs.contains($0) }
        guard !candidateIDs.isEmpty else { return nil }
        let candidateRows = afterRows.filter { candidateIDs.contains($0.id) }
        return candidateRows.min(
            by: { lhs, rhs in
                compareDistanceToFrame(lhs, rhs, frame: frame, fps: fps)
            }
        )?.id
    }

    private static func compareDistanceToFrame(
        _ lhs: SubtitleSegment,
        _ rhs: SubtitleSegment,
        frame: Int,
        fps: Double
    ) -> Bool {
        let lhsDistance = distance(from: frame, to: lhs, fps: fps)
        let rhsDistance = distance(from: frame, to: rhs, fps: fps)
        if lhsDistance == rhsDistance {
            let lhsRange = FrameClockSync.segmentFrameRange(for: lhs, fps: fps)
            let rhsRange = FrameClockSync.segmentFrameRange(for: rhs, fps: fps)
            if lhsRange.lowerBound == rhsRange.lowerBound {
                return lhs.index < rhs.index
            }
            return lhsRange.lowerBound < rhsRange.lowerBound
        }
        return lhsDistance < rhsDistance
    }

    private static func distance(from frame: Int, to segment: SubtitleSegment, fps: Double) -> Int {
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        if frame < range.lowerBound {
            return range.lowerBound - frame
        }
        if frame >= range.upperBound {
            return frame - max(range.lowerBound, range.upperBound - 1)
        }
        return 0
    }

    private static func candidate(for segment: SubtitleSegment, fps: Double) -> FocusCandidate {
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        return FocusCandidate(
            segmentID: segment.id,
            lowerFrame: range.lowerBound,
            upperFrame: max(range.lowerBound + 1, range.upperBound)
        )
    }

    private static func hasMeaningfulDifference(_ lhs: SubtitleSegment, _ rhs: SubtitleSegment) -> Bool {
        lhs.start != rhs.start ||
        lhs.end != rhs.end ||
        lhs.text != rhs.text ||
        lhs.speaker != rhs.speaker ||
        lhs.speakerLineAssignments != rhs.speakerLineAssignments ||
        lhs.isGap != rhs.isGap ||
        lhs.source != rhs.source
    }
}
