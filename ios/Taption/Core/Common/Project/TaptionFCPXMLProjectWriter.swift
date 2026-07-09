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
        videoMode: FinalCutProjectExportVideoMode = .ipad
    ) throws -> TaptionFCPXMLProjectSaveResult {
        let directoryURL = fcpxmlURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let srtURL = Self.srtSidecarURL(for: fcpxmlURL)
        let sidecar = Self.sidecarURL(for: fcpxmlURL)

        // SRT uses the normalized style (matches the .aissproj / FCPXML export
        // paths); the fcpxml references this sidecar by name.
        let srtContents = SRTExport.contents(
            for: subtitles,
            speakerColorMode: .plain,
            styleSettings: styleSettings.normalized
        )
        try srtContents.write(to: srtURL, atomically: true, encoding: .utf8)

        let xml = try FinalCutProjectExport.makeXML(
            video: video,
            subtitles: subtitles,
            srtSidecarURL: srtURL,
            videoMode: videoMode,
            mediaReferenceMode: .absolute,
            styleSettings: styleSettings,
            clips: clips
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
}
