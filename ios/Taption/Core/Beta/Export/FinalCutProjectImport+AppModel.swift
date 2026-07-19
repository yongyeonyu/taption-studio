import Foundation

/// Maps a parsed FCPXML project onto Taption's in-app clip/subtitle model so a
/// project saved as FCPXML can be reopened in the app (the "load" half of the
/// FCPXML-native round trip). Cut positions come straight from the spine (clip
/// adjacency); app-only edit status is layered on separately from the paired
/// edit-environment file (`TaptionEditEnvironment`).
extension FinalCutProjectImport {
    nonisolated struct ReconstructedProject: Equatable, Sendable {
        let clips: [AISSProjectMappedClip]
        let subtitles: [SubtitleSegment]
    }

    nonisolated static func reconstruct(_ project: ParsedProject) -> ReconstructedProject {
        let fps = project.fps
        func seconds(_ frame: Int) -> TimeInterval {
            FrameTimeQuantizer.time(for: frame, fps: fps)
        }

        let clips: [AISSProjectMappedClip] = project.clips.enumerated().map { index, clip in
            let timelineEndFrame = clip.timelineStartFrame + clip.durationFrame
            let sourceEndFrame = clip.sourceStartFrame + clip.durationFrame
            let sourceURL = project.assetSources[clip.assetRef].flatMap { URL(string: $0) }
            return AISSProjectMappedClip(
                id: "fcpxml_clip_\(index)",
                order: index,
                kind: .video,
                sourceURL: sourceURL,
                displayName: clip.name,
                timelineStartFrame: clip.timelineStartFrame,
                timelineEndFrame: timelineEndFrame,
                timelineStart: seconds(clip.timelineStartFrame),
                timelineEnd: seconds(timelineEndFrame),
                sourceFrameCount: clip.durationFrame,
                sourceDuration: seconds(clip.durationFrame),
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: sourceEndFrame,
                sourceStart: seconds(clip.sourceStartFrame),
                sourceEnd: seconds(sourceEndFrame),
                fps: fps,
                sourceSize: nil,
                // FCPXML carries no Taption lineage (owner decision KPD-154 #5):
                // each imported spine clip is an independent instance, so mint a
                // fresh token per element. Split siblings exported to FCPXML and
                // re-imported therefore no longer cross-place — an accepted
                // consequence of the FCPXML-only interchange.
                sourceInstanceID: UUID().uuidString
            )
        }

        let subtitles: [SubtitleSegment] = project.captions.enumerated().map { index, caption in
            // Sequence position = owning clip's timeline start + the title's
            // clip-local offset. A caption authored in a gap (no owning clip)
            // uses its offset directly.
            let clipTimelineStart: Int
            if let clipIndex = caption.ownerClipIndex, project.clips.indices.contains(clipIndex) {
                clipTimelineStart = project.clips[clipIndex].timelineStartFrame
            } else {
                clipTimelineStart = 0
            }
            let startSeqFrame = clipTimelineStart + caption.clipLocalOffsetFrame
            let endSeqFrame = startSeqFrame + max(1, caption.durationFrame)
            return SubtitleSegment(
                index: index + 1,
                start: seconds(startSeqFrame),
                end: seconds(endSeqFrame),
                text: caption.text,
                source: "fcpxml_import"
            )
        }

        return ReconstructedProject(clips: clips, subtitles: subtitles)
    }
}
