import CoreMedia
import Foundation

/// Flattens independently-timed child cuts onto one exact rational timeline.
/// Each child is validated by SmartCut's native-frame mapper before its clips
/// are offset; child boundaries are never quantized to a shared output FPS.
nonisolated enum CollectionCutTimelinePlanner {
    struct ChildInput {
        let id: UUID
        let clips: [AISSProjectMappedClip]
        let timelineFPS: Double
    }

    struct ClipReference {
        let childID: UUID
        let clipID: String
        let sourceRange: CMTimeRange
        let outputRange: CMTimeRange
    }

    struct Plan {
        let clips: [ClipReference]
        let duration: CMTime
    }

    enum Rejection: Error, Equatable {
        case noChildren
        case duplicateChildID(UUID)
        case invalidChildTimeline(UUID)
        case duplicateClipID(childID: UUID, clipID: String)
        case invalidClipTime(childID: UUID, clipID: String)
        case timeOverflow
    }

    static func plan(children: [ChildInput]) throws -> Plan {
        guard !children.isEmpty else { throw Rejection.noChildren }

        var childIDs = Set<UUID>()
        var references: [ClipReference] = []
        var accumulatedDuration = CMTime.zero

        for child in children {
            guard childIDs.insert(child.id).inserted else {
                throw Rejection.duplicateChildID(child.id)
            }

            let ranges: [SmartCutTimelineRequestBuilder.ClipRange]
            do {
                ranges = try SmartCutTimelineRequestBuilder.clipRanges(
                    clips: child.clips,
                    timelineFPS: child.timelineFPS
                )
            } catch {
                throw Rejection.invalidChildTimeline(child.id)
            }

            var clipIDs = Set<String>()
            var childNativeDuration = CMTime.zero
            var childOutputEnd = CMTime.zero
            for range in ranges {
                guard !range.clipID.isEmpty else {
                    throw Rejection.invalidClipTime(childID: child.id, clipID: range.clipID)
                }
                guard clipIDs.insert(range.clipID).inserted else {
                    throw Rejection.duplicateClipID(childID: child.id, clipID: range.clipID)
                }
                guard range.sourceStart.isNumeric, range.sourceEnd.isNumeric,
                      range.outputStart.isNumeric, range.outputEnd.isNumeric,
                      CMTimeCompare(range.sourceStart, .zero) >= 0,
                      CMTimeCompare(range.sourceEnd, range.sourceStart) > 0,
                      CMTimeCompare(range.outputEnd, range.outputStart) > 0 else {
                    throw Rejection.invalidClipTime(childID: child.id, clipID: range.clipID)
                }

                let sourceDuration = CMTimeSubtract(range.sourceEnd, range.sourceStart)
                guard sourceDuration.isNumeric, sourceDuration > .zero else {
                    throw Rejection.invalidClipTime(childID: child.id, clipID: range.clipID)
                }
                childNativeDuration = CMTimeAdd(childNativeDuration, sourceDuration)
                guard childNativeDuration.isNumeric, !childNativeDuration.flags.contains(.hasBeenRounded) else { throw Rejection.timeOverflow }

                let outputStart = CMTimeAdd(accumulatedDuration, range.outputStart)
                let outputEnd = CMTimeAdd(accumulatedDuration, range.outputEnd)
                guard outputStart.isNumeric, outputEnd.isNumeric,
                      !outputStart.flags.contains(.hasBeenRounded), !outputEnd.flags.contains(.hasBeenRounded) else {
                    throw Rejection.timeOverflow
                }
                guard CMTimeCompare(outputEnd, outputStart) > 0 else {
                    throw Rejection.invalidClipTime(childID: child.id, clipID: range.clipID)
                }

                references.append(ClipReference(
                    childID: child.id,
                    clipID: range.clipID,
                    sourceRange: CMTimeRange(start: range.sourceStart, end: range.sourceEnd),
                    outputRange: CMTimeRange(start: outputStart, end: outputEnd)
                ))
                childOutputEnd = range.outputEnd
            }

            guard CMTimeCompare(childNativeDuration, childOutputEnd) == 0 else {
                throw Rejection.invalidChildTimeline(child.id)
            }
            accumulatedDuration = CMTimeAdd(accumulatedDuration, childNativeDuration)
            guard accumulatedDuration.isNumeric, !accumulatedDuration.flags.contains(.hasBeenRounded) else { throw Rejection.timeOverflow }
        }

        return Plan(clips: references, duration: accumulatedDuration)
    }
}
