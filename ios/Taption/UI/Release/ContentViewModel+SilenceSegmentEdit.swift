import Foundation

// MARK: - Silence Segment Edit Extension
extension ContentViewModel {
    private enum SilenceSegmentDeleteResolution {
        case absorbBetweenSubtitles(
            leftIndex: Int,
            rightIndex: Int,
            midpointTime: TimeInterval,
            midpointFrame: Int
        )
        case absorbIntoNextSubtitle(rightIndex: Int)
        case absorbIntoPreviousSubtitle(leftIndex: Int)
    }

    private func resolveSilenceSegmentDeleteResolution(
        for silence: SubtitleSegment
    ) -> SilenceSegmentDeleteResolution? {
        guard silence.isGap,
              let neighbors = timelineNeighbors(around: silence.id) else {
            return nil
        }

        switch (neighbors.previous, neighbors.next) {
        case let (left?, right?) where !left.isGap && !right.isGap:
            guard let leftIndex = subtitleIndex(for: left.id),
                  let rightIndex = subtitleIndex(for: right.id) else {
                return nil
            }
            let fps = canvasVideoState.normalizedFPS
            let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest))
            guard endFrame > startFrame else { return nil }
            let midpointFrame = startFrame + max(0, (endFrame - startFrame) / 2)
            let midpointTime = FrameClockSync.time(for: midpointFrame, fps: fps)
            return .absorbBetweenSubtitles(
                leftIndex: leftIndex,
                rightIndex: rightIndex,
                midpointTime: midpointTime,
                midpointFrame: midpointFrame
            )

        case let (nil, right?) where !right.isGap:
            guard let rightIndex = subtitleIndex(for: right.id) else { return nil }
            return .absorbIntoNextSubtitle(rightIndex: rightIndex)

        case let (left?, nil) where !left.isGap:
            guard let leftIndex = subtitleIndex(for: left.id) else { return nil }
            return .absorbIntoPreviousSubtitle(leftIndex: leftIndex)

        default:
            return nil
        }
    }

    @discardableResult
    private func deleteSilenceSegmentByResolvingNeighborGap(_ silence: SubtitleSegment) -> Bool {
        guard let resolution = resolveSilenceSegmentDeleteResolution(for: silence) else {
            return false
        }

        let before = subtitles
        var updated = subtitles

        var mode = "absorb_neighbors"
        var rippleDeltaFrames: Int?
        switch resolution {
        case let .absorbBetweenSubtitles(leftIndex, rightIndex, _, _):
            // Owner-directed: 무음 세그먼트를 삭제할 때 양옆에 자막이 모두 있으면
            // 리플(ripple)로 갭을 닫는다. 왼쪽 자막은 그대로 두고, 오른쪽 자막과
            // 그 이후의 모든 세그먼트를 무음 길이만큼 앞으로 당겨 오른쪽 자막의
            // 시작이 왼쪽 자막의 끝에 붙게 한다(타임라인 전체 길이가 줄어들고,
            // 이후 세그먼트 사이 간격은 그대로 유지된다). 흡수(양쪽 늘리기)와
            // 달리 타이밍을 이동만 하므로 자막 텍스트/길이는 보존된다.
            let leftNeighbor = updated[leftIndex]
            let rightNeighbor = updated[rightIndex]
            let delta = max(0, rightNeighbor.start - leftNeighbor.end)
            if delta > 0.0001 {
                for shiftIndex in rightIndex..<updated.count {
                    let segment = updated[shiftIndex]
                    updated[shiftIndex] = segment.updatingTiming(
                        start: max(0, segment.start - delta),
                        end: max(0, segment.end - delta)
                    )
                }
            }
            rippleDeltaFrames = FrameClockSync.frameCount(duration: delta, fps: videoState.normalizedFPS)
            mode = "ripple_right_to_left"

        case let .absorbIntoNextSubtitle(rightIndex):
            let rightNeighbor = updated[rightIndex]
            updated[rightIndex] = rightNeighbor.updatingTiming(
                start: silence.start,
                end: rightNeighbor.end
            )
            mode = "absorb_next_subtitle"

        case let .absorbIntoPreviousSubtitle(leftIndex):
            let leftNeighbor = updated[leftIndex]
            updated[leftIndex] = leftNeighbor.updatingTiming(
                start: leftNeighbor.start,
                end: silence.end
            )
            mode = "absorb_previous_subtitle"
        }

        if let rawGapIndex = updated.firstIndex(where: { $0.id == silence.id }) {
            updated.remove(at: rawGapIndex)
        }

        let countBefore = before.count
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        subtitles = renumberSubtitleSegments(updated)
        clearSubtitleTransientState(for: silence.id)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentDeletedMessage
        logAutomation(
            "silence_segment_merged",
            fields: [
                "action": .string("delete"),
                "surface": .string("silence_segment_row"),
                "segment_id": .string(silence.id.uuidString),
                "index": .int(silence.index),
                "count_before": .int(countBefore),
                "count_after": .int(subtitles.count),
                "start_frame": .int(startFrame),
                "end_frame": .int(endFrame),
                "midpoint_frame": .int(-1),
                "ripple_delta_frames": .int(rippleDeltaFrames ?? -1),
                "remaining_count": .int(subtitles.count),
                "mode": .string(mode),
                "status": .string("ok")
            ]
        )
        return true
    }

    func splitSilenceSegment(_ silence: SubtitleSegment, splitFrame requestedSplitFrame: Int? = nil) {
        guard silence.isGap else { return }
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        guard endFrame - startFrame >= 2 else { return }

        let splitFrame: Int
        if let requestedSplitFrame,
           requestedSplitFrame > startFrame,
           requestedSplitFrame < endFrame {
            splitFrame = requestedSplitFrame
        } else if videoState.currentFrame > startFrame, videoState.currentFrame < endFrame {
            splitFrame = videoState.currentFrame
        } else {
            splitFrame = startFrame + max(1, (endFrame - startFrame) / 2)
        }

        let before = subtitles
        let left = SubtitleTimelineRows.silenceSegment(
            startFrame: startFrame,
            endFrame: splitFrame,
            fps: fps,
            index: silence.index
        )
        let right = SubtitleTimelineRows.silenceSegment(
            startFrame: splitFrame,
            endFrame: endFrame,
            fps: fps,
            index: silence.index + 1
        )

        if let existingIndex = subtitles.firstIndex(where: { $0.id == silence.id }) {
            subtitles.remove(at: existingIndex)
        }
        subtitles.append(contentsOf: [left, right])
        subtitles = renumberSubtitleSegments(subtitles)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentSplitMessage
        logAutomation(
            "silence_segment_split",
            fields: [
                "action": .string("split"),
                "surface": .string("silence_segment_row"),
                "segment_id": .string(silence.id.uuidString),
                "count_before": .int(before.count),
                "count_after": .int(subtitles.count),
                "start_frame": .int(startFrame),
                "split_frame": .int(splitFrame),
                "end_frame": .int(endFrame),
                "status": .string("ok")
            ]
        )
    }

    func deleteSilenceSegment(_ silence: SubtitleSegment) {
        guard silence.isGap else { return }
        // Generated timeline-only gaps have no persisted row to remove, so deleting
        // them must collapse the silence into neighboring real subtitles.
        guard let index = subtitles.firstIndex(where: { $0.id == silence.id }) else {
            _ = deleteSilenceSegmentByResolvingNeighborGap(silence)
            return
        }

        let precedingGap = (index > 0 && subtitles[index - 1].isGap) ? subtitles[index - 1] : nil
        let succeedingGap = (index + 1 < subtitles.count && subtitles[index + 1].isGap) ? subtitles[index + 1] : nil

        guard precedingGap != nil || succeedingGap != nil else {
            return
        }

        let before = subtitles
        var updated = subtitles

        if let prec = precedingGap, let succ = succeedingGap {
            let mergedGap = SubtitleSegment(
                id: prec.id,
                index: prec.index,
                start: prec.start,
                end: succ.end,
                text: "",
                speaker: nil,
                speakerLineAssignments: nil,
                isGap: true,
                source: prec.source
            )
            updated.remove(at: index + 1)
            updated.remove(at: index)
            updated[index - 1] = mergedGap
        } else if let prec = precedingGap {
            let mergedGap = SubtitleSegment(
                id: prec.id,
                index: prec.index,
                start: prec.start,
                end: silence.end,
                text: "",
                speaker: nil,
                speakerLineAssignments: nil,
                isGap: true,
                source: prec.source
            )
            updated.remove(at: index)
            updated[index - 1] = mergedGap
        } else if let succ = succeedingGap {
            let mergedGap = SubtitleSegment(
                id: silence.id,
                index: silence.index,
                start: silence.start,
                end: succ.end,
                text: "",
                speaker: nil,
                speakerLineAssignments: nil,
                isGap: true,
                source: silence.source
            )
            updated.remove(at: index + 1)
            updated[index] = mergedGap
        }

        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        subtitles = renumberSubtitleSegments(updated)
        clearSubtitleTransientState(for: silence.id)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentDeletedMessage
        logAutomation(
            "silence_segment_merged",
            fields: [
                "action": .string("delete"),
                "surface": .string("silence_segment_row"),
                "segment_id": .string(silence.id.uuidString),
                "index": .int(silence.index),
                "count_before": .int(before.count),
                "count_after": .int(subtitles.count),
                "start_frame": .int(startFrame),
                "end_frame": .int(endFrame),
                "remaining_count": .int(subtitles.count),
                "status": .string("ok")
            ]
        )
    }

    func addSubtitleFromSilenceSegment(_ silence: SubtitleSegment) {
        guard silence.isGap else { return }
        let before = subtitles
        let newSegment = SubtitleSegment(
            index: silence.index,
            start: silence.start,
            end: silence.end,
            text: AppUIStrings.newSubtitleText
        )

        if let existingIndex = subtitles.firstIndex(where: { $0.id == silence.id }) {
            subtitles[existingIndex] = newSegment
        } else {
            subtitles.append(newSegment)
        }
        subtitles = renumberSubtitleSegments(subtitles)
        selectedSubtitleID = newSegment.id
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentAddedMessage
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        logAutomation(
            "silence_segment_added_as_subtitle",
            fields: [
                "action": .string("add"),
                "surface": .string("silence_segment"),
                "source_segment_id": .string(silence.id.uuidString),
                "created_segment_id": .string(newSegment.id.uuidString),
                "index": .int(silence.index),
                "count_before": .int(before.count),
                "count_after": .int(subtitles.count),
                "start_sec": .double(silence.start),
                "end_sec": .double(silence.end),
                "start_frame": .int(startFrame),
                "end_frame": .int(endFrame),
                "text_length": .int(newSegment.text.count),
                "status": .string("ok")
            ]
        )
    }
}
