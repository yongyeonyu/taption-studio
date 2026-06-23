import Foundation

struct PlaybackSubtitleRangeIndex: Equatable, Sendable {
    struct Entry: Equatable, Sendable {
        let id: UUID
        let sourceIndex: Int
        let startFrame: Int
        let endFrame: Int
        let isGap: Bool
    }

    let entries: [Entry]
    let isOrderedNonOverlapping: Bool
    private let entryIDs: Set<UUID>

    init(subtitles: [SubtitleSegment], fps: Double) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var resolvedEntries: [Entry] = []
        resolvedEntries.reserveCapacity(subtitles.count)
        var orderedNonOverlapping = true
        var previousEndFrame: Int?

        for (sourceIndex, subtitle) in subtitles.enumerated() {
            let startFrame = FrameClockSync.frame(for: subtitle.start, fps: normalizedFPS, mode: .floor)
            let endFrame = FrameClockSync.frame(for: subtitle.end, fps: normalizedFPS, mode: .ceil)
            guard endFrame > startFrame else { continue }
            if let previousEndFrame, startFrame < previousEndFrame {
                orderedNonOverlapping = false
            }
            previousEndFrame = max(previousEndFrame ?? endFrame, endFrame)
            resolvedEntries.append(Entry(
                id: subtitle.id,
                sourceIndex: sourceIndex,
                startFrame: startFrame,
                endFrame: endFrame,
                isGap: subtitle.isGap
            ))
        }

        entries = resolvedEntries
        isOrderedNonOverlapping = orderedNonOverlapping
        entryIDs = Set(resolvedEntries.map(\.id))
    }

    func activeSubtitleID(
        currentFrame: Int,
        fallbackSubtitles: [SubtitleSegment],
        fps: Double
    ) -> UUID? {
        guard isOrderedNonOverlapping else {
            return PlaybackSubtitleSync.activeSubtitleID(
                in: fallbackSubtitles,
                currentFrame: currentFrame,
                fps: fps
            )
        }
        return activeEntry(currentFrame: currentFrame)?.id
    }

    func activeEntry(currentFrame: Int) -> Entry? {
        guard isOrderedNonOverlapping, !entries.isEmpty else {
            return nil
        }
        let normalizedFrame = max(0, currentFrame)
        if let first = entries.first, normalizedFrame < first.startFrame {
            return first
        }
        if let last = entries.last, normalizedFrame >= last.endFrame {
            return last
        }
        var low = 0
        var high = entries.count - 1
        var candidate: Entry?

        while low <= high {
            let mid = (low + high) / 2
            let entry = entries[mid]
            if normalizedFrame < entry.startFrame {
                high = mid - 1
            } else {
                candidate = entry
                low = mid + 1
            }
        }

        guard let candidate,
              normalizedFrame >= candidate.startFrame,
              normalizedFrame < candidate.endFrame else {
            return nil
        }
        return candidate
    }

    func contains(id: UUID, fallbackSubtitles: [SubtitleSegment]) -> Bool {
        guard isOrderedNonOverlapping else {
            return fallbackSubtitles.contains(where: { $0.id == id })
        }
        return entryIDs.contains(id)
    }
}

enum PlaybackSubtitleSync {
    static func activeSubtitleID(
        in subtitles: [SubtitleSegment],
        currentFrame: Int,
        fps: Double
    ) -> UUID? {
        return FrameClockSync.activeSegmentID(
            in: subtitles,
            currentFrame: currentFrame,
            fps: fps
        )
    }

    static func resolvedActiveSubtitleID(
        in subtitles: [SubtitleSegment],
        currentFrame: Int,
        fps: Double,
        selectedSubtitleID: UUID?,
        isPlaying: Bool
    ) -> UUID? {
        let playbackID = activeSubtitleID(in: subtitles, currentFrame: currentFrame, fps: fps)
        guard !isPlaying,
              let selectedSubtitleID,
              subtitles.contains(where: { $0.id == selectedSubtitleID }) else {
            return playbackID
        }
        return selectedSubtitleID
    }

    static func resolvedActiveSubtitleID(
        rangeIndex: PlaybackSubtitleRangeIndex,
        fallbackSubtitles: [SubtitleSegment],
        currentFrame: Int,
        fps: Double,
        selectedSubtitleID: UUID?,
        isPlaying: Bool
    ) -> UUID? {
        let playbackID = rangeIndex.activeSubtitleID(
            currentFrame: currentFrame,
            fallbackSubtitles: fallbackSubtitles,
            fps: fps
        )
        guard !isPlaying,
              let selectedSubtitleID,
              rangeIndex.contains(id: selectedSubtitleID, fallbackSubtitles: fallbackSubtitles) else {
            return playbackID
        }
        return selectedSubtitleID
    }


    static func activeSubtitleText(
        in subtitles: [SubtitleSegment],
        activeSubtitleID: UUID?
    ) -> String {
        guard let activeSubtitleID,
              let active = subtitles.first(where: { $0.id == activeSubtitleID && !$0.isGap }) else {
            return ""
        }

        return SubtitleLineDisplayPolicy.activeSubtitleText(for: active)
    }
}
