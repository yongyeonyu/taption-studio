import Foundation

/// Pure mapping from the project's multiclip truth (`AISSProjectMappedClip`) to
/// the FCPXML exporter's spine input (`FinalCutProjectExportClip`).
///
/// This is the device-free seam that completes Phase 1 of
/// `nle-project-compatibility-and-multiclip-editing`: the exporter already
/// serializes `[FinalCutProjectExportClip]` into a multiclip `spine`
/// (`FinalCutProjectExport.makeXML(clips:)`); this converts the in-memory /
/// `.aissproj` clip list into that input. Only the actual export-button wiring
/// and third-party open verification remain (Dex device lane).
extension FinalCutProjectExportClip {
    /// One project clip → one primary-storyline `asset-clip` input.
    /// - `timelineStart` → spine `offset`
    /// - `sourceStart` → asset-clip `start` (source in-point)
    /// - `sourceEnd - sourceStart` → `duration` (trimmed segment length)
    nonisolated init(mappedClip: AISSProjectMappedClip) {
        self.init(
            stableClipID: mappedClip.id,
            fileURL: mappedClip.sourceURL,
            displayName: mappedClip.displayName,
            timelineStart: mappedClip.timelineStart,
            sourceStart: mappedClip.sourceStart,
            duration: mappedClip.sourceEnd - mappedClip.sourceStart,
            // Carry the app-only lineage so the sidecar can restore the exact
            // per-instance token and real media length (rev430 atomic C).
            sourceInstanceID: mappedClip.sourceInstanceID,
            sourceMediaFrameCount: mappedClip.sourceMediaFrameCount
        )
    }
}

extension FinalCutProjectExport {
    /// Primary video track type in `AISSProjectMappedClip` — the FCPXML primary
    /// storyline is built from these clips. Non-video tracks (e.g. audio) are
    /// not part of the single-storyline Phase 1 spine.
    nonisolated static let primaryStorylineTrackType = "video"

    /// Map project clips to ordered exporter spine clips.
    ///
    /// Keeps only primary video-track clips (the single-storyline spine cannot
    /// represent lanes yet) and orders them by the project `order` so the spine
    /// offsets are laid out left-to-right. An empty result makes
    /// `makeXML(clips:)` fall back to the byte-identical single-clip path.
    nonisolated static func exportClips(
        from mappedClips: [AISSProjectMappedClip]
    ) -> [FinalCutProjectExportClip] {
        mappedClips
            .filter { $0.timelineTrackType == primaryStorylineTrackType }
            .sorted { $0.order < $1.order }
            .map(FinalCutProjectExportClip.init(mappedClip:))
    }

    /// Materializes confirmed Clip Analysis boundaries as real primary-storyline
    /// clip splits. A split preserves the same media reference while advancing
    /// `sourceStart`, `timelineStart`, and `duration` on exact frame boundaries.
    nonisolated static func exportClips(
        from mappedClips: [AISSProjectMappedClip],
        video: FinalCutProjectExportVideo,
        confirmedCutFrames: [Int]
    ) -> [FinalCutProjectExportClip] {
        let mapped = exportClips(from: mappedClips)
        let baseClips: [FinalCutProjectExportClip]
        if mapped.isEmpty, let fileURL = video.fileURL, video.duration > 0 {
            baseClips = [
                FinalCutProjectExportClip(
                    fileURL: fileURL,
                    displayName: video.displayName,
                    timelineStart: 0,
                    sourceStart: 0,
                    duration: video.duration
                )
            ]
        } else {
            baseClips = mapped
        }
        return splitClips(
            baseClips,
            atTimelineFrames: confirmedCutFrames,
            fps: video.fps
        )
    }

    nonisolated static func splitClips(
        _ clips: [FinalCutProjectExportClip],
        atTimelineFrames frames: [Int],
        fps: Double
    ) -> [FinalCutProjectExportClip] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let cuts = Array(Set(frames.filter { $0 > 0 })).sorted()
        guard !cuts.isEmpty else { return clips }

        return clips.flatMap { clip in
            let startFrame = FrameClockSync.frame(for: clip.timelineStart, fps: normalizedFPS, mode: .floor)
            let durationFrames = max(1, FrameClockSync.frame(for: clip.duration, fps: normalizedFPS, mode: .ceil))
            let endFrame = startFrame + durationFrames
            let interiorCuts = cuts.filter { $0 > startFrame && $0 < endFrame }
            guard !interiorCuts.isEmpty else { return [clip] }

            let boundaries = [startFrame] + interiorCuts + [endFrame]
            return zip(boundaries, boundaries.dropFirst()).map { lower, upper in
                let relativeStartFrames = lower - startFrame
                return FinalCutProjectExportClip(
                    stableClipID: clip.stableClipID.map { "\($0)#\(relativeStartFrames)" },
                    fileURL: clip.fileURL,
                    displayName: clip.displayName,
                    timelineStart: FrameClockSync.time(for: lower, fps: normalizedFPS),
                    sourceStart: clip.sourceStart
                        + FrameClockSync.time(for: relativeStartFrames, fps: normalizedFPS),
                    duration: FrameClockSync.time(for: upper - lower, fps: normalizedFPS),
                    // A same-source split keeps the parent's lineage: every piece
                    // is the one import instance, sharing its token and real media
                    // length (rev430 atomic C).
                    sourceInstanceID: clip.sourceInstanceID,
                    sourceMediaFrameCount: clip.sourceMediaFrameCount
                )
            }
        }
    }
}
