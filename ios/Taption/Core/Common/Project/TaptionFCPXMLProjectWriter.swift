import Foundation

nonisolated struct TaptionFCPXMLProjectSaveResult: Equatable, Sendable {
    /// `<name>.fcpxml` — the project spine (clips/cuts/titles).
    let projectURL: URL
    /// `<name>.taption.json` — app-only edit-status sidecar.
    let sidecarURL: URL
    /// `<name>.srt` — plain subtitle sidecar referenced by the fcpxml comment.
    let srtSidecarURL: URL
    let subtitleCount: Int
    let clipCount: Int
}

/// Writes a native FCPXML project as three co-located files: the `.fcpxml`
/// spine (via the verified exporter), a paired `.taption.json`
/// `TaptionEditEnvironment` sidecar for app-only edit status, and a plain
/// `.srt`. This is the SAVE half of `native-project-format-migrate-to-fcpxml`,
/// added as a coexistence path — it never touches the `.aissproj` store, so the
/// existing save format keeps working.
///
/// Pure disk I/O (no view model) so the save round trip is unit-testable
/// device-free: parse the emitted `.fcpxml` back with `FinalCutProjectImport`
/// and decode the sidecar with `TaptionEditEnvironment.decode`.
nonisolated struct TaptionFCPXMLProjectWriter {
    let fileManager: FileManager

    nonisolated init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    /// `<name>.taption.json` next to the fcpxml (mirrors `SubtitleMetadataSidecar`
    /// naming so the pair is obvious in a file listing).
    nonisolated static func sidecarURL(for fcpxmlURL: URL) -> URL {
        fcpxmlURL.deletingPathExtension().appendingPathExtension("taption.json")
    }

    /// `<name>.srt` next to the fcpxml.
    nonisolated static func srtSidecarURL(for fcpxmlURL: URL) -> URL {
        fcpxmlURL.deletingPathExtension().appendingPathExtension("srt")
    }

    nonisolated func write(
        to fcpxmlURL: URL,
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        clips: [FinalCutProjectExportClip],
        environment: TaptionEditEnvironment,
        styleSettings: SubtitleStyleSettings,
        videoMode: FinalCutProjectExportVideoMode = .ipad,
        now: Date = Date()
    ) throws -> TaptionFCPXMLProjectSaveResult {
        let directoryURL = fcpxmlURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let srtURL = Self.srtSidecarURL(for: fcpxmlURL)
        let sidecar = Self.sidecarURL(for: fcpxmlURL)

        // Back up the previous subtitle file (one timestamped `<name>_<time>.srt`,
        // replaced each save) before it is overwritten. Best-effort so a backup
        // failure never blocks the save itself.
        backupPreviousSRTIfPresent(srtURL: srtURL, now: now)

        // SRT uses the normalized style (matches the .aissproj / FCPXML export
        // paths); the fcpxml references this sidecar by name.
        let srtContents = SRTExport.contents(
            for: subtitles,
            speakerColorMode: .plain,
            styleSettings: styleSettings.normalized
        )
        try srtContents.write(to: srtURL, atomically: true, encoding: .utf8)

        // A freshly imported, unedited video has one full-length NLE clip. The
        // multiclip exporter splits a connected title at every clip boundary;
        // using the equivalent single-asset spine here preserves the owner's
        // required one full-duration blank subtitle as exactly one row when the
        // project is reopened. Trimmed or genuinely multiclip projects retain
        // their explicit clip spine.
        let fcpxmlClips: [FinalCutProjectExportClip]
        if subtitles.count == 1,
           subtitles[0].source == "video_only_project_placeholder",
           clips.count == 1,
           clips[0].timelineStart == 0,
           clips[0].sourceStart == 0,
           abs(clips[0].duration - video.duration) <= max(0.05, 1 / max(1, video.fps)) {
            fcpxmlClips = []
        } else {
            fcpxmlClips = clips
        }

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: srtURL,
            videoMode: videoMode,
            mediaReferenceMode: .absolute,
            styleSettings: styleSettings,
            clips: fcpxmlClips,
            allowsEmptySubtitles: true
        )
        try xml.write(to: fcpxmlURL, atomically: true, encoding: .utf8)

        let data = try environment.encoded()
        try data.write(to: sidecar, options: .atomic)

        return TaptionFCPXMLProjectSaveResult(
            projectURL: fcpxmlURL,
            sidecarURL: sidecar,
            srtSidecarURL: srtURL,
            subtitleCount: subtitles.count,
            clipCount: clips.count
        )
    }

    /// Copies the existing `<name>.srt` to a single timestamped backup
    /// `<name>_<yyyy-MM-dd-HHmm>.srt` (local time, to the minute), removing any
    /// earlier backup first so exactly one is kept. No-op on the first save (no
    /// previous file). Backs up the subtitle file only, not the `.fcpxml`.
    private nonisolated func backupPreviousSRTIfPresent(srtURL: URL, now: Date) {
        guard fileManager.fileExists(atPath: srtURL.path) else { return }
        let directory = srtURL.deletingLastPathComponent()
        let stem = srtURL.deletingPathExtension().lastPathComponent
        let backupPrefix = "\(stem)_"

        // Keep only one backup: drop any earlier `<name>_*.srt`.
        if let entries = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for entry in entries
            where entry.pathExtension.lowercased() == "srt"
                && entry.deletingPathExtension().lastPathComponent.hasPrefix(backupPrefix) {
                try? fileManager.removeItem(at: entry)
            }
        }

        let backupURL = directory.appendingPathComponent("\(stem)_\(Self.backupTimestamp(now)).srt")
        try? fileManager.copyItem(at: srtURL, to: backupURL)
    }

    /// `yyyy-MM-dd-HHmm` in the device's local time (minute precision).
    nonisolated static func backupTimestamp(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(
            format: "%04d-%02d-%02d-%02d%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0
        )
    }
}
