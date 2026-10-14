import Foundation

nonisolated struct SubtitleSegmentSplitPreview: Equatable, Sendable {
    let segmentID: UUID
    let previewRightSegmentID: UUID
    let splitFrame: Int
    let leftText: String
    let rightText: String

    static func rows(
        from subtitles: [SubtitleSegment],
        preview: SubtitleSegmentSplitPreview?,
        fps: Double
    ) -> [SubtitleSegment] {
        guard let preview,
              let index = subtitles.firstIndex(where: { $0.id == preview.segmentID && !$0.isGap }) else {
            return subtitles
        }

        let leadingIsSilence = preview.leftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let trailingIsSilence = preview.rightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard !leadingIsSilence || !trailingIsSilence else { return subtitles }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let current = subtitles[index]
        let startFrame = FrameClockSync.frame(for: current.start, fps: normalizedFPS, mode: .floor)
        let endFrame = max(startFrame + 1, FrameClockSync.frame(for: current.end, fps: normalizedFPS, mode: .ceil))
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil))
        guard let split = SubtitleSegmentInteractionEngineAdapter.splitRange(
            SubtitleBoundaryFrameRange(
                startFrame: startFrame,
                endFrame: endFrame
            ),
            at: preview.splitFrame,
            minimumSideFrames: minimumFrames,
            leadingIsSilence: leadingIsSilence,
            trailingIsSilence: trailingIsSilence
        ) else {
            return subtitles
        }

        let left = SubtitleSegment(
            id: current.id,
            index: current.index,
            start: FrameClockSync.time(for: startFrame, fps: normalizedFPS),
            end: FrameClockSync.time(
                for: split.leading.endFrame,
                fps: normalizedFPS
            ),
            text: preview.leftText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
            isGap: leadingIsSilence,
            source: current.source
        )
        let right = SubtitleSegment(
            id: preview.previewRightSegmentID,
            index: current.index + 1,
            start: FrameClockSync.time(
                for: split.trailing.startFrame,
                fps: normalizedFPS
            ),
            end: FrameClockSync.time(for: endFrame, fps: normalizedFPS),
            text: preview.rightText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
            isGap: trailingIsSilence,
            source: current.source
        )

        var rows = subtitles
        rows[index] = left
        rows.insert(right, at: index + 1)
        return SubtitleTimelineRows.renumber(rows)
    }
}
