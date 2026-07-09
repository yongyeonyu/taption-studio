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
            fileURL: mappedClip.sourceURL,
            displayName: mappedClip.displayName,
            timelineStart: mappedClip.timelineStart,
            sourceStart: mappedClip.sourceStart,
            duration: mappedClip.sourceEnd - mappedClip.sourceStart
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
}
