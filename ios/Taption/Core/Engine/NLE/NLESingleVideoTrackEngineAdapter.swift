import Foundation
import TaptionCoreEngine

/// The only app-model seam for the packaged, UI-free NLE edit kernel.
///
/// Frame fields cross the package boundary. URLs, display metadata, canvas
/// size and media kind remain owned by the app and are reattached after a
/// successful immutable edit.
nonisolated enum NLESingleVideoTrackEngineAdapter {
    /// Package-typed seam for Core/Engine planners that already hold
    /// `NLETimelineClip` values (for example `SilenceCutEditPlanner`), so every
    /// packaged single-track edit still enters through this one adapter.
    nonisolated static func applyPackaged(
        _ command: NLESingleVideoTrackCommand,
        to clips: [NLETimelineClip],
        timelineFPS: Double
    ) -> Result<NLESingleVideoTrackOutcome, NLESingleVideoTrackFailure> {
        NLESingleVideoTrackEngine.apply(command, to: clips, timelineFPS: timelineFPS)
    }

    nonisolated static func apply(
        _ command: NLESingleVideoTrackEditor.Command,
        to clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        retainingTrimmedFootage: Bool = false
    ) -> Result<NLESingleVideoTrackEditor.Outcome, NLESingleVideoTrackEditor.Failure> {
        let packagedCommand = packageCommand(command)
        let packagedClips = clips.map(packageClip)
        switch NLESingleVideoTrackEngine.apply(
            packagedCommand,
            to: packagedClips,
            timelineFPS: timelineFPS,
            retainingTrimmedFootage: retainingTrimmedFootage
        ) {
        case .failure(let failure):
            return .failure(appFailure(failure))
        case .success(let outcome):
            guard let rebuilt = rebuild(
                outcome.clips,
                originals: clips,
                timelineFPS: timelineFPS,
                fallbackTemplateID: command.targetClipID,
                preserveTrimEndpoints: retainingTrimmedFootage
            ) else {
                return .failure(.outputInvariantViolation)
            }
            return .success(appOutcome(outcome, clips: rebuilt))
        }
    }

    private nonisolated static func packageCommand(
        _ command: NLESingleVideoTrackEditor.Command
    ) -> NLESingleVideoTrackCommand {
        switch command {
        case .trim(let id, let edge, let direction, let delta, let minimum):
            return .trim(
                clipID: id,
                edge: edge == .leading ? .leading : .trailing,
                direction: direction == .shorten ? .shorten : .lengthen,
                frameDelta: delta,
                minimumFrameCount: minimum
            )
        case .addCut(let id, let frame, let minimum):
            return .addCut(clipID: id, timelineFrame: frame, minimumSideFrames: minimum)
        case .move(let id, let direction):
            return .move(
                clipID: id,
                direction: direction == .previous ? .previous : .next
            )
        case .moveToIndex(let id, let index):
            return .moveToIndex(clipID: id, sameTrackIndex: index)
        case .delete(let id):
            return .delete(clipID: id)
        case .markDeleted(let id):
            return .markDeleted(clipID: id)
        case .restore(let id):
            return .restore(clipID: id)
        }
    }

    private nonisolated static func appOutcome(
        _ outcome: NLESingleVideoTrackOutcome,
        clips: [AISSProjectMappedClip]
    ) -> NLESingleVideoTrackEditor.Outcome {
        switch outcome {
        case .trimmed(let result):
            return .trimmed(.init(
                clipID: result.clipID,
                clips: clips,
                edge: result.edge == .leading ? .leading : .trailing,
                direction: result.direction == .shorten ? .shorten : .lengthen,
                appliedFrameDelta: result.appliedFrameDelta,
                timelineStartFrame: result.timelineStartFrame,
                timelineEndFrame: result.timelineEndFrame,
                timelineTotalFrames: result.timelineTotalFrames
            ))
        case .cutAdded(let result):
            return .cutAdded(.init(
                originalClipID: result.originalClipID,
                rightClipID: result.rightClipID,
                clips: clips,
                splitFrame: result.splitFrame,
                timelineTotalFrames: result.timelineTotalFrames
            ))
        case .moved(let result):
            return .moved(.init(
                movedClipID: result.movedClipID,
                displacedClipID: result.displacedClipID,
                direction: result.direction == .previous ? .previous : .next,
                fromIndex: result.fromIndex,
                toIndex: result.toIndex,
                clips: clips,
                timelineStartFrame: result.timelineStartFrame,
                timelineEndFrame: result.timelineEndFrame,
                timelineTotalFrames: result.timelineTotalFrames
            ))
        case .deleted(let result):
            return .deleted(.init(
                deletedClipID: result.deletedClipID,
                clips: clips,
                focusedClipID: result.focusedClipID,
                focusFrame: result.focusFrame,
                timelineTotalFrames: result.timelineTotalFrames
            ))
        case .visibilityChanged(let result):
            return .visibilityChanged(.init(
                clipID: result.clipID,
                clips: clips,
                isDeleted: result.isDeleted,
                timelineTotalFrames: result.timelineTotalFrames,
                visibleVideoClipCount: result.visibleVideoClipCount
            ))
        }
    }

    private nonisolated static func appFailure(
        _ failure: NLESingleVideoTrackFailure
    ) -> NLESingleVideoTrackEditor.Failure {
        switch failure {
        case .noVideoTrack: return .noVideoTrack
        case .multipleVideoTracks: return .multipleVideoTracks
        case .duplicateClipIdentifier: return .duplicateClipIdentifier
        case .targetIsNotVideoClip: return .targetIsNotVideoClip
        case .invalidClipRange: return .invalidClipRange
        case .overlappingClips: return .overlappingClips
        case .operationUnavailable: return .operationUnavailable
        case .outputInvariantViolation: return .outputInvariantViolation
        }
    }

    nonisolated static func rebuild(
        _ packagedClips: [NLETimelineClip],
        originals: [AISSProjectMappedClip],
        splitTemplateID: String,
        timelineFPS: Double
    ) -> [AISSProjectMappedClip]? {
        rebuild(
            packagedClips,
            originals: originals,
            timelineFPS: timelineFPS,
            fallbackTemplateID: splitTemplateID
        )
    }

    nonisolated static func rebuild(
        _ packagedClips: [NLETimelineClip],
        originals: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> [AISSProjectMappedClip]? {
        rebuild(packagedClips, originals: originals, timelineFPS: timelineFPS, fallbackTemplateID: nil)
    }

    private nonisolated static func rebuild(
        _ packagedClips: [NLETimelineClip],
        originals: [AISSProjectMappedClip],
        timelineFPS: Double,
        fallbackTemplateID: String?,
        preserveTrimEndpoints: Bool = false
    ) -> [AISSProjectMappedClip]? {
        var originalsByID: [String: AISSProjectMappedClip] = [:]
        originalsByID.reserveCapacity(originals.count)
        for original in originals {
            guard originalsByID.updateValue(original, forKey: original.id) == nil else {
                return nil
            }
        }
        let fallbackTemplate = fallbackTemplateID.flatMap { originalsByID[$0] }
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        var rebuilt: [AISSProjectMappedClip] = []
        rebuilt.reserveCapacity(packagedClips.count)
        for clip in packagedClips {
            let original = originalsByID[clip.id]
            if let original, packageClip(original) == clip {
                rebuilt.append(original)
                continue
            }
            var template = original
            if template == nil {
                for candidate in originals where
                    candidate.sourceInstanceID == clip.sourceInstanceID &&
                    candidate.timelineTrackID == clip.trackID &&
                    candidate.isVideoTimelineClip == clip.isVideo &&
                    candidate.sourceStartFrame <= clip.sourceStartFrame &&
                    candidate.sourceEndFrame >= clip.sourceEndFrame {
                    if template != nil {
                        template = fallbackTemplate
                        break
                    }
                    template = candidate
                }
            }
            guard let template = template ?? fallbackTemplate else { return nil }
            let sourceFPS = FrameClockSync.normalizeFPS(clip.sourceFPS)
            let sourceFrameCount = max(1, clip.sourceEndFrame - clip.sourceStartFrame)
            // A retained trim splits and rejoins the same source. Reuse
            // exact metadata at surviving edges, even when start + duration
            // and an absolute frame conversion differ by one floating-point bit.
            func inheritedEndpoint(start: Bool) -> TimeInterval? {
                guard preserveTrimEndpoints else { return nil }
                func matches(_ prior: AISSProjectMappedClip) -> Bool {
                    guard prior.sourceInstanceID == clip.sourceInstanceID,
                          prior.timelineTrackID == clip.trackID, prior.fps == clip.sourceFPS else { return false }
                    return start
                        ? prior.sourceStartFrame == clip.sourceStartFrame && prior.timelineStartFrame == clip.timelineStartFrame
                        : prior.sourceEndFrame == clip.sourceEndFrame && prior.timelineEndFrame == clip.timelineEndFrame
                }
                guard let prior = matches(template) ? template : originals.first(where: matches) else { return nil }
                return start ? prior.sourceStart : prior.sourceEnd
            }
            rebuilt.append(AISSProjectMappedClip(
                id: clip.id,
                timelineTrackID: clip.trackID,
                timelineTrackType: clip.trackType,
                timelineTrackOrder: clip.trackOrder,
                order: clip.order,
                kind: template.kind,
                sourceURL: template.sourceURL,
                displayName: template.displayName,
                timelineStartFrame: clip.timelineStartFrame,
                timelineEndFrame: clip.timelineEndFrame,
                timelineStart: FrameClockSync.time(
                    for: clip.timelineStartFrame,
                    fps: normalizedTimelineFPS
                ),
                timelineEnd: FrameClockSync.time(
                    for: clip.timelineEndFrame,
                    fps: normalizedTimelineFPS
                ),
                sourceFrameCount: sourceFrameCount,
                sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: sourceFPS),
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: clip.sourceEndFrame,
                // The final frame edge can differ from the raw media end by a
                // fraction of a frame. A cut must not change source identity.
                sourceStart: inheritedEndpoint(start: true),
                sourceEnd: inheritedEndpoint(start: false) ?? (
                    clip.sourceEndFrame == template.sourceMediaFrameCount
                        ? template.sourceMediaDuration
                        : FrameClockSync.time(for: clip.sourceEndFrame, fps: sourceFPS)
                ),
                sourceMediaFrameCount: clip.sourceMediaFrameCount,
                sourceMediaDuration: template.sourceMediaDuration,
                fps: clip.sourceFPS,
                sourceSize: template.sourceSize,
                sourceInstanceID: clip.sourceInstanceID,
                // The one field the rebuild exists to carry across an edit. A
                // rebuilt clip is a new value; if this is dropped, hiding a clip
                // and then trimming its neighbour would restore the hidden one.
                isDeleted: clip.isDeleted
            ))
        }
        return rebuilt
    }
}

/// Thin package-backed adapter used by playback and selection synchronization.
nonisolated struct NLETimelineIndexAdapter: Equatable, Sendable {
    private let videoClips: [AISSProjectMappedClip]
    private let clipsByID: [String: AISSProjectMappedClip]
    private let index: NLETimelineIndex

    nonisolated init(clips: [AISSProjectMappedClip]) {
        let videoClips = clips.filter(\.isVideoTimelineClip)
        self.videoClips = videoClips
        var idMap: [String: AISSProjectMappedClip] = [:]
        idMap.reserveCapacity(videoClips.count)
        var hasDuplicateIdentifier = false
        for clip in videoClips {
            if idMap.updateValue(clip, forKey: clip.id) != nil {
                hasDuplicateIdentifier = true
            }
        }
        clipsByID = hasDuplicateIdentifier ? [:] : idMap
        index = NLETimelineIndex(clips: videoClips.map(packageClip))
    }

    nonisolated var clipCount: Int { index.videoClipCount }

    nonisolated func syncedClipID(at frame: Int) -> String? {
        index.videoClipID(at: frame)
    }

    nonisolated func clip(id: String) -> AISSProjectMappedClip? {
        clipsByID[id]
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.videoClips == rhs.videoClips
    }
}

nonisolated func packageClip(_ clip: AISSProjectMappedClip) -> NLETimelineClip {
    NLETimelineClip(
        id: clip.id,
        trackID: clip.timelineTrackID,
        trackType: clip.timelineTrackType,
        trackOrder: clip.timelineTrackOrder,
        order: clip.order,
        timelineStartFrame: clip.timelineStartFrame,
        timelineEndFrame: clip.timelineEndFrame,
        sourceStartFrame: clip.sourceStartFrame,
        sourceEndFrame: clip.sourceEndFrame,
        sourceMediaFrameCount: clip.sourceMediaFrameCount,
        sourceFPS: clip.fps,
        sourceInstanceID: clip.sourceInstanceID,
        isVideo: clip.isVideoTimelineClip,
        // Carried, not defaulted. The engine treats a tombstone as a hole, so
        // dropping the flag here would hand it footage where the project has a
        // delete to preserve — and the clip would come back playable.
        isDeleted: clip.isDeleted
    )
}
