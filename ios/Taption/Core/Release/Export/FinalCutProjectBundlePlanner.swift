import Foundation

/// Pure planning step for the Final Cut Pro bundle export: given a video + its
/// spine clips carrying **already-resolved real source file URLs** (the caller
/// exports Photos-backed clips to files first), it assigns each distinct source a
/// unique `Media/<filename>` name, rewrites the video/clip references to use those
/// names, and returns the matching media-copy list.
///
/// This guarantees the crux invariant device-free: every `src="Media/…"` the
/// emitter produces has exactly one file the bundle copies into `Media/`. No
/// filesystem or FCP needed to verify it.
nonisolated enum FinalCutProjectBundlePlanner {
    nonisolated struct Plan: Equatable, Sendable {
        /// Video with its `fileURL` rewritten to the unique bundle filename.
        let video: FinalCutProjectExportVideo
        /// Clips with their `fileURL`s rewritten to unique bundle filenames.
        let clips: [FinalCutProjectExportClip]
        /// Real source → bundle-filename copy list (deduplicated).
        let media: [FinalCutProjectBundleExport.MediaFile]
    }

    /// - Parameters:
    ///   - video: the export video; its `fileURL` (if any) is a real file.
    ///   - clips: spine clips; each `fileURL` (if any) is a real, resolved file.
    nonisolated static func plan(
        video: FinalCutProjectExportVideo,
        clips: [FinalCutProjectExportClip]
    ) -> Plan {
        // Assign one stable, unique bundle filename per DISTINCT real source. The
        // single-clip path references `video.fileURL`; the multiclip path
        // references the clip files — cover both (an unreferenced copy is only a
        // harmless extra file in the bundle).
        var assigned: [String: String] = [:]   // standardized source path → bundle filename
        var usedFilenames = Set<String>()
        var media: [FinalCutProjectBundleExport.MediaFile] = []

        func bundleFilename(for url: URL) -> String {
            let key = url.standardizedFileURL.path
            if let existing = assigned[key] { return existing }
            let unique = uniqueFilename(for: url, used: &usedFilenames)
            assigned[key] = unique
            media.append(.init(sourceURL: url.standardizedFileURL, bundleFilename: unique))
            return unique
        }

        // Order matters for determinism: video first, then clips in order.
        let rewrittenVideoURL: URL?
        if let videoURL = video.fileURL {
            rewrittenVideoURL = mediaPlaceholderURL(named: bundleFilename(for: videoURL))
        } else {
            rewrittenVideoURL = nil
        }

        let rewrittenClips = clips.map { clip -> FinalCutProjectExportClip in
            guard let clipURL = clip.fileURL else { return clip }
            let name = bundleFilename(for: clipURL)
            return FinalCutProjectExportClip(
                stableClipID: clip.stableClipID,
                fileURL: mediaPlaceholderURL(named: name),
                displayName: clip.displayName,
                timelineStart: clip.timelineStart,
                sourceStart: clip.sourceStart,
                duration: clip.duration,
                sourceInstanceID: clip.sourceInstanceID,
                sourceMediaFrameCount: clip.sourceMediaFrameCount
            )
        }

        let rewrittenVideo: FinalCutProjectExportVideo
        if let rewrittenVideoURL {
            rewrittenVideo = FinalCutProjectExportVideo(
                fileURL: rewrittenVideoURL,
                displayName: video.displayName,
                duration: video.duration,
                fps: video.fps,
                width: video.width,
                height: video.height,
                sourceTimecode: video.sourceTimecode
            )
        } else {
            rewrittenVideo = video
        }

        return Plan(video: rewrittenVideo, clips: rewrittenClips, media: media)
    }

    /// A placeholder file URL whose `lastPathComponent` is `named`. Only the last
    /// path component matters for `.relativeToBundleMedia` refs (→ `Media/<named>`);
    /// the directory is irrelevant.
    private nonisolated static func mediaPlaceholderURL(named: String) -> URL {
        URL(fileURLWithPath: "/Media").appendingPathComponent(named)
    }

    /// Original filename when free, else `-2`, `-3`, … before the extension.
    private nonisolated static func uniqueFilename(
        for url: URL,
        used: inout Set<String>
    ) -> String {
        let original = url.lastPathComponent
        let base = (original as NSString).deletingPathExtension
        let ext = (original as NSString).pathExtension
        let safeBase = base.isEmpty ? "clip" : base

        func compose(_ stem: String) -> String {
            ext.isEmpty ? stem : "\(stem).\(ext)"
        }

        var candidate = compose(safeBase)
        var counter = 2
        while used.contains(candidate) {
            candidate = compose("\(safeBase)-\(counter)")
            counter += 1
        }
        used.insert(candidate)
        return candidate
    }
}
