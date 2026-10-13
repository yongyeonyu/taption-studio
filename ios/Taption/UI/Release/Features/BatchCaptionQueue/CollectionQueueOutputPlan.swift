import AVFoundation
import CryptoKit
import Foundation

/// Immutable export projection. Source/project IDs and frame timing stay intact.
@MainActor
enum CollectionQueueOutputPlan {
    struct Plan {
        let duration: CMTime
        let segments: [SmartCutVideoSegment]
        let cues: [SmartCutSubtitleCue]
        let subtitles: [SubtitleSegment]
    }

    static func make(for batch: [CollectionCutExportCoordinator.PreparedChild]) throws -> Plan {
        var children: [UUID: CollectionCutExportCoordinator.PreparedChild] = [:]
        var clipIndexes: [UUID: [String: Int]] = [:]
        for child in batch {
            guard children.updateValue(child, forKey: child.id) == nil else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
            var indexes: [String: Int] = [:]
            for (index, clip) in child.clips.enumerated() {
                guard indexes.updateValue(index, forKey: clip.id) == nil else {
                    throw BatchCaptionQueueError.invalidSnapshot
                }
            }
            clipIndexes[child.id] = indexes
        }
        let timeline = try CollectionCutTimelinePlanner.plan(children: batch.map {
            .init(id: $0.id, clips: $0.clips, timelineFPS: $0.fps)
        })
        var segments: [SmartCutVideoSegment] = []
        var spans: [UUID: (start: CMTime, end: CMTime)] = [:]
        for reference in timeline.clips {
            guard let child = children[reference.childID],
                  let index = clipIndexes[reference.childID]?[reference.clipID],
                  child.assets.indices.contains(index) else {
                throw BatchCaptionQueueError.invalidSnapshot
            }
            segments.append(.init(asset: child.assets[index],
                sourceStart: reference.sourceRange.start, sourceEnd: reference.sourceRange.end,
                outputStart: reference.outputRange.start, outputEnd: reference.outputRange.end))
            spans[child.id] = (spans[child.id]?.start ?? reference.outputRange.start, reference.outputRange.end)
        }
        var cues: [SmartCutSubtitleCue] = []
        var subtitles: [SubtitleSegment] = []
        for child in batch {
            guard let span = spans[child.id] else { throw BatchCaptionQueueError.invalidSnapshot }
            let duration = CMTimeSubtract(span.end, span.start)
            cues += CollectionCutExportCoordinator.offsetCues(child.cues, duration: duration, offset: span.start)
            let offsetSeconds = CMTimeGetSeconds(span.start)
            let durationSeconds = CMTimeGetSeconds(duration)
            for (ordinal, subtitle) in child.subtitles.enumerated() {
                guard !subtitle.isGap, !subtitle.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                let start = max(0, min(durationSeconds, subtitle.start))
                let end = max(start, min(durationSeconds, subtitle.end))
                guard end > start else { continue }
                subtitles.append(SubtitleSegment(
                    id: projectedID(child: child.id, subtitle: subtitle.id, ordinal: ordinal),
                    index: subtitles.count + 1, start: offsetSeconds + start, end: offsetSeconds + end,
                    text: subtitle.text, speaker: subtitle.speaker,
                    speakerLineAssignments: subtitle.speakerLineAssignments,
                    speakerAvatarLinePerformances: subtitle.speakerAvatarLinePerformances,
                    source: subtitle.source))
            }
        }
        return Plan(duration: timeline.duration, segments: segments,
            cues: SmartCutSubtitleTrack.normalizedCues(cues, duration: timeline.duration), subtitles: subtitles)
    }

    /// Cloned projects can share cue UUIDs. Namespaced export-only identities
    /// remain stable across repeated plans without mutating editable truth.
    private static func projectedID(child: UUID, subtitle: UUID, ordinal: Int) -> UUID {
        let bytes = Array(SHA256.hash(data: Data("\(child):\(subtitle):\(ordinal)".utf8)).prefix(16))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
