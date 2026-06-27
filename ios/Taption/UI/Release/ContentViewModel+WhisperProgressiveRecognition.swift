import Foundation

extension ContentViewModel {
    nonisolated static let whisperProgressiveRecognitionSourceLabel = "WhisperKit Progressive Draft"

    func applyWhisperProgressiveSnapshot(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String = ContentViewModel.whisperProgressiveRecognitionSourceLabel
    ) {
        let selectedBefore = selectedSubtitleID
        let playheadFrameBefore = videoState.currentFrame
        let protectedSegments = subtitles.filter { segment in
            whisperProgressiveProtectedRanges[segment.id] != nil
        }
        let protectedRanges = Array(whisperProgressiveProtectedRanges.values)
        let generatedSegments = Self.subtitleSegments(
            from: packet.snapshot,
            sourceLabel: sourceLabel
        )
        .filter { segment in
            guard whisperProgressiveProtectedRanges[segment.id] == nil else { return false }
            return !protectedRanges.contains { Self.rangesOverlap(segment, $0) }
        }
        let merged = SubtitleTimelineRows.renumber(
            (generatedSegments + protectedSegments).sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        )
        subtitles = merged
        if let selectedBefore,
           merged.contains(where: { $0.id == selectedBefore }) {
            selectedSubtitleID = selectedBefore
        } else {
            selectedSubtitleID = nil
        }
        statusMessage = Self.whisperProgressiveStatusMessage(
            progress: packet.progress,
            subtitleCount: merged.count
        )
        logAutomation(
            "whisper_progressive_review_snapshot",
            fields: [
                "window_sequence": .int(packet.sequence),
                "window_start": .double(packet.windowRange.start),
                "window_end": .double(packet.windowRange.end),
                "generated_through": .double(packet.snapshot.generatedThrough ?? 0),
                "progress_fraction": .double(packet.progress.fraction),
                "is_final": .bool(packet.isFinal),
                "stable_row_count": .int(generatedSegments.count),
                "protected_row_count": .int(protectedSegments.count),
                "subtitle_count": .int(merged.count),
                "selected_before": .string(selectedBefore?.uuidString ?? ""),
                "selected_after": .string(selectedSubtitleID?.uuidString ?? ""),
                "playhead_frame_before": .int(playheadFrameBefore),
                "playhead_frame_after": .int(videoState.currentFrame),
                "status": .string("ok")
            ]
        )
    }

    func markWhisperProgressiveSegmentEditedIfNeeded(segmentID: UUID) {
        guard let segment = subtitle(for: segmentID),
              segment.source == Self.whisperProgressiveRecognitionSourceLabel
        else {
            return
        }
        whisperProgressiveProtectedRanges[segmentID] = RecognitionTimeRange(
            start: segment.start,
            end: segment.end
        )
        logAutomation(
            "whisper_progressive_user_edit_protected",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "start_sec": .double(segment.start),
                "end_sec": .double(segment.end),
                "status": .string("ok")
            ]
        )
    }

    private static func subtitleSegments(
        from snapshot: WhisperRecognitionDraftTimelineSnapshot,
        sourceLabel: String
    ) -> [SubtitleSegment] {
        snapshot.rows
            .filter { row in
                switch row.state {
                case .stableDraft, .userEdited, .finalized:
                    return !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                case .pending, .recognizing, .failedRange:
                    return false
                }
            }
            .enumerated()
            .map { offset, row in
                SubtitleSegment(
                    id: row.id,
                    index: offset + 1,
                    start: max(0, row.start),
                    end: max(row.start + 0.1, row.end),
                    text: row.text,
                    source: sourceLabel
                )
            }
    }

    private static func rangesOverlap(
        _ segment: SubtitleSegment,
        _ range: RecognitionTimeRange
    ) -> Bool {
        segment.end > range.start && segment.start < range.end
    }

    private static func whisperProgressiveStatusMessage(
        progress: WhisperRecognitionProgressState,
        subtitleCount: Int
    ) -> String {
        let percent = Int((progress.fraction * 100).rounded())
        return "Recognition \(percent)% · \(subtitleCount) draft rows"
    }
}
