import Foundation

extension ContentViewModel {
    func remappedSpeechRangesAfterNLETimelineClipMapping(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard !currentRanges.isEmpty else {
            return ([], 0, 0)
        }
        let previousOrderedClips = previousClips.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        let updatedOrderedClips = updatedClips.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        let updatedClipsByID = Dictionary(grouping: updatedOrderedClips, by: \.id)
        let updatedClipCoverage = updatedOrderedClips.map { clip in
            (
                start: nleTimelineTime(for: clip.timelineStartFrame),
                end: nleTimelineTime(for: clip.timelineEndFrame)
            )
        }
        var remappedRanges: [WaveformSpeechRange] = []
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0

        for range in currentRanges {
            let rangeStart = max(0, range.start)
            let rangeEnd = max(rangeStart, range.end)
            guard rangeEnd > rangeStart else {
                removedSpeechRangeCount += 1
                continue
            }
            var rangePieces: [WaveformSpeechRange] = []
            var oldClipCoverage: [(start: TimeInterval, end: TimeInterval)] = []

            for previousClip in previousOrderedClips {
                let previousStart = nleTimelineTime(for: previousClip.timelineStartFrame)
                let previousEnd = nleTimelineTime(for: previousClip.timelineEndFrame)
                let overlapStart = max(rangeStart, previousStart)
                let overlapEnd = min(rangeEnd, previousEnd)
                guard overlapEnd > overlapStart else { continue }
                oldClipCoverage.append((overlapStart, overlapEnd))

                let sourceOverlapStart = previousClip.sourceStart + (overlapStart - previousStart)
                let sourceOverlapEnd = previousClip.sourceStart + (overlapEnd - previousStart)
                let sameIDUpdatedClips = updatedClipsByID[previousClip.id] ?? []
                let candidateUpdatedClips = sameIDUpdatedClips.isEmpty
                    ? updatedOrderedClips.filter { nleClipsShareSpeechRangeSource(previousClip, $0) }
                    : sameIDUpdatedClips
                for updatedClip in candidateUpdatedClips {
                    let mappedSourceStart = max(sourceOverlapStart, updatedClip.sourceStart)
                    let mappedSourceEnd = min(sourceOverlapEnd, updatedClip.sourceEnd)
                    guard mappedSourceEnd > mappedSourceStart else { continue }
                    let updatedStart = nleTimelineTime(for: updatedClip.timelineStartFrame)
                    rangePieces.append(
                        WaveformSpeechRange(
                            start: updatedStart + (mappedSourceStart - updatedClip.sourceStart),
                            end: updatedStart + (mappedSourceEnd - updatedClip.sourceStart)
                        )
                    )
                }
            }

            let oldGapSegments = subtractNLETimeSegments(
                [(start: rangeStart, end: rangeEnd)],
                removing: oldClipCoverage
            )
            for gapSegment in oldGapSegments {
                let retainedGapSegments = subtractNLETimeSegments([gapSegment], removing: updatedClipCoverage)
                for retained in retainedGapSegments where retained.end > retained.start {
                    rangePieces.append(WaveformSpeechRange(start: retained.start, end: retained.end))
                }
            }

            let normalizedPieces = snapAndMergeSpeechRanges(
                from: rangePieces,
                fps: nleTimelinePrimaryFPS
            )
            if normalizedPieces.isEmpty {
                removedSpeechRangeCount += 1
            } else {
                let unchanged = normalizedPieces.count == 1
                    && abs(normalizedPieces[0].start - range.start) < 0.001
                    && abs(normalizedPieces[0].end - range.end) < 0.001
                if !unchanged {
                    shiftedSpeechRangeCount += 1
                }
                remappedRanges.append(contentsOf: normalizedPieces)
            }
        }

        return (
            snapAndMergeSpeechRanges(from: remappedRanges, fps: nleTimelinePrimaryFPS),
            removedSpeechRangeCount,
            shiftedSpeechRangeCount
        )
    }

    @discardableResult
    func applyNLETimelineSpeechRangeRemap(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        let speechRangeRemap = remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: previousClips,
            updatedClips: updatedClips,
            from: waveformSpeechRanges
        )
        waveformSpeechRanges = speechRangeRemap.ranges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        return speechRangeRemap
    }

    func nleClipsShareSpeechRangeSource(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        lhs.kind == rhs.kind &&
            lhs.timelineTrackID == rhs.timelineTrackID &&
            lhs.timelineTrackType == rhs.timelineTrackType &&
            lhs.timelineTrackOrder == rhs.timelineTrackOrder &&
            lhs.sourceURL == rhs.sourceURL &&
            lhs.displayName == rhs.displayName &&
            lhs.sourceMediaFrameCount == rhs.sourceMediaFrameCount &&
            FrameClockSync.normalizeFPS(lhs.fps) == FrameClockSync.normalizeFPS(rhs.fps)
    }

    func nleTimelineTime(for frame: Int) -> TimeInterval {
        FrameClockSync.time(for: max(0, frame), fps: nleTimelinePrimaryFPS)
    }

    func subtractNLETimeSegments(
        _ segments: [(start: TimeInterval, end: TimeInterval)],
        removing removals: [(start: TimeInterval, end: TimeInterval)]
    ) -> [(start: TimeInterval, end: TimeInterval)] {
        var remaining = segments
        for removal in removals where removal.end > removal.start {
            remaining = remaining.flatMap { segment -> [(start: TimeInterval, end: TimeInterval)] in
                guard removal.end > segment.start, removal.start < segment.end else {
                    return [segment]
                }
                var pieces: [(start: TimeInterval, end: TimeInterval)] = []
                let leadingEnd = min(removal.start, segment.end)
                if leadingEnd > segment.start {
                    pieces.append((segment.start, leadingEnd))
                }
                let trailingStart = max(removal.end, segment.start)
                if trailingStart < segment.end {
                    pieces.append((trailingStart, segment.end))
                }
                return pieces
            }
        }
        return remaining.filter { $0.end - $0.start > 0.0005 }
    }

    @discardableResult
    func splitWaveformSpeechRanges(atTimelineFrame splitFrame: Int) -> Int {
        guard !waveformSpeechRanges.isEmpty else { return 0 }
        let splitTime = FrameClockSync.time(for: splitFrame, fps: nleTimelinePrimaryFPS)
        let minimumDuration = 1.0 / max(FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS), 1)
        var splitRanges: [WaveformSpeechRange] = []
        splitRanges.reserveCapacity(waveformSpeechRanges.count + 1)
        for range in waveformSpeechRanges {
            guard range.start + minimumDuration < splitTime,
                  splitTime + minimumDuration < range.end else {
                splitRanges.append(range)
                continue
            }
            splitRanges.append(WaveformSpeechRange(start: range.start, end: splitTime))
            splitRanges.append(WaveformSpeechRange(start: splitTime, end: range.end))
        }
        waveformSpeechRanges = splitRanges
        waveformSpeechRegionLoadState = splitRanges.isEmpty
            ? .idle
            : .loaded(requestID: UUID(), rangeCount: splitRanges.count, detectorLabel: "Reused VAD")
        return splitRanges.count
    }
}
