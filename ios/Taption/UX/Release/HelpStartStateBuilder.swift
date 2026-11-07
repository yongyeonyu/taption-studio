#if DEBUG
import CoreGraphics
import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit

/// Writes the Help chapter start states (`HelpStartStateCatalog`) as real
/// `.finalier` packages through the production store
/// (`FinalierProjectStore.publish` -> `FinalierPackageIO`), so a start
/// state is exactly what the app would have saved. DEBUG only: release builds
/// carry no builder.
///
/// Inputs are the bundled example video and its canonical reference subtitles.
/// The example video is copied once beside the packages so the packages
/// reference a stable path instead of the app bundle (whose path changes per
/// install). Ids and the save time are fixed, so rebuilding gives the same
/// project content.
enum HelpStartStateBuilder {
    enum BuildError: Error, Equatable {
        case unknownState(String)
        case exampleVideoMissing
        case referenceSubtitlesMissing
        case referenceSubtitlesUnreadable
    }

    static let mediaDirectoryName = "media"
    static let savedAt = Date(timeIntervalSince1970: 1_792_108_800) // 2026-10-16T00:00:00Z

    /// Builds every state that opens a project and returns the package URLs.
    @discardableResult
    static func buildAll(
        into directory: URL,
        bundle: Bundle = .main,
        variant: HelpTutorialSampleMedia.Variant? = nil
    ) throws -> [URL] {
        try HelpStartStateCatalog.all.compactMap {
            try build($0, into: directory, bundle: bundle, variant: variant)
        }
    }

    static func build(
        id: String,
        into directory: URL,
        bundle: Bundle = .main,
        variant: HelpTutorialSampleMedia.Variant? = nil
    ) throws -> URL? {
        guard let recipe = HelpStartStateCatalog.recipe(id: id) else { throw BuildError.unknownState(id) }
        return try build(recipe, into: directory, bundle: bundle, variant: variant)
    }

    /// The package for `recipe`, or `nil` for the Home state (no project).
    static func build(
        _ recipe: HelpStartStateRecipe,
        into directory: URL,
        bundle: Bundle = .main,
        variant: HelpTutorialSampleMedia.Variant? = nil
    ) throws -> URL? {
        guard recipe.opensProject else { return nil }
        let variant = variant ?? HelpTutorialSampleMedia.current
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let mediaURL = try stageExampleVideo(
            into: directory, bundle: bundle, variant: variant, fileManager: fileManager
        )
        let cues = recipe.hasSubtitles ? try referenceCues(bundle: bundle, variant: variant) : []

        let packageURL = FinalierProjectPaths.canonicalPackageURL(
            directory.appendingPathComponent(recipe.fileName, isDirectory: true)
        )
        if fileManager.fileExists(atPath: packageURL.path) {
            FinalierProjectPaths.removeState(for: packageURL)
            try fileManager.removeItem(at: packageURL)
        }

        let fps = Double(HelpStartStateCatalog.framesPerSecond)
        let total = variant.totalFrames
        let subtitles = segments(for: recipe, cues: cues, fps: fps)
        let clip = AISSProjectMappedClip(
            id: "help-example-clip",
            order: 0,
            kind: .video,
            sourceURL: mediaURL,
            displayName: mediaURL.deletingPathExtension().lastPathComponent,
            timelineStartFrame: 0,
            timelineEndFrame: total,
            timelineStart: 0,
            timelineEnd: FrameClockSync.time(for: total, fps: fps),
            sourceFrameCount: total,
            sourceDuration: FrameClockSync.time(for: total, fps: fps),
            sourceStartFrame: 0,
            sourceEndFrame: total,
            sourceMediaFrameCount: total,
            fps: fps,
            sourceSize: variant.pixelSize,
            sourceInstanceID: "help-example-instance"
        )

        var style = SubtitleStyleSettings.desktopDefault
        if recipe.hasCustomStyle {
            style.fontSize += 6
            style.isBold = true
            style.isBackgroundEnabled = true
        }
        let selected = recipe.selectedSubtitleNumber.flatMap { number in
            subtitles.indices.contains(number - 1) ? subtitles[number - 1] : nil
        }
        let environment = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: recipe.playheadFrame,
                subtitleStorage: "finalier_generation",
                subtitleSegmentCount: subtitles.count,
                workspace: selected.map {
                    TaptionEditEnvironment.WorkspaceState(
                        selectedSubtitleID: $0.id.uuidString,
                        selectedSubtitleAnchorFrame: FrameClockSync
                            .segmentFrameRange(for: $0, fps: fps).lowerBound,
                        subtitleListAnchorID: $0.id.uuidString
                    )
                }
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: "file",
                photoLibraryIdentifier: nil,
                securityScopedBookmarkBase64: nil
            )
        )
        let speechRanges = recipe.hasAnalysis ? cues.map {
            WaveformSpeechRange(
                start: FrameClockSync.time(for: $0.startFrame, fps: fps),
                end: FrameClockSync.time(for: $0.endFrame, fps: fps)
            )
        } : []
        let cuts = recipe.hasAnalysis
            ? TimelineCutBoundaryCandidateStore(
                candidates: HelpStartStateCatalog.sceneCutFrames(for: variant).map {
                    TimelineCutBoundaryCandidate(frame: $0, kind: .exact, origin: .analysis)
                },
                totalFrames: total
            )
            : .empty

        let snapshot = TaptionFinalierSaveSnapshot(
            destinationURL: packageURL,
            subtitles: ContentViewModel.projectSubtitlesForFCPXMLSave(
                subtitles,
                videoDuration: FrameClockSync.time(for: total, fps: fps)
            ),
            clips: [clip],
            fps: fps,
            totalFrames: total,
            environment: environment,
            styleSettings: style,
            cutCandidates: cuts,
            speechRanges: speechRanges,
            waveformVADEnabled: recipe.hasAnalysis,
            now: savedAt
        )
        _ = try FinalierProjectStore.publish(snapshot: snapshot)
        return packageURL
    }

    // MARK: Inputs

    /// Subtitle segments with deterministic ids so reruns match.
    static func segments(
        for recipe: HelpStartStateRecipe,
        cues: [HelpStartStateCatalog.ReferenceCue],
        fps: Double
    ) -> [SubtitleSegment] {
        cues.enumerated().map { offset, cue in
            SubtitleSegment(
                id: stableID(offset + 1),
                index: offset + 1,
                start: FrameClockSync.time(for: cue.startFrame, fps: fps),
                end: FrameClockSync.time(for: cue.endFrame, fps: fps),
                text: cue.text,
                speaker: recipe.hasSpeakers ? speakerID(forCueAt: offset) : nil
            )
        }
    }

    /// The script's narrator for the cue; alternates past the end of the list.
    static func speakerID(forCueAt offset: Int) -> String {
        let speakers = HelpStartStateCatalog.cueSpeakerIDs
        if speakers.indices.contains(offset) { return speakers[offset] }
        let narrators = HelpStartStateCatalog.narratorSpeakerIDs
        return narrators[offset % narrators.count]
    }

    static func stableID(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "48454C50-0000-4000-8000-%012d", number)) ?? UUID()
    }

    static func referenceCues(
        bundle: Bundle,
        variant: HelpTutorialSampleMedia.Variant
    ) throws -> [HelpStartStateCatalog.ReferenceCue] {
        guard let url = HelpTutorialSampleMedia.bundledReferenceSubtitleURL(bundle: bundle, variant: variant) else {
            throw BuildError.referenceSubtitlesMissing
        }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw BuildError.referenceSubtitlesUnreadable
        }
        let cues = HelpStartStateCatalog.referenceCues(srt: text)
        guard !cues.isEmpty else { throw BuildError.referenceSubtitlesUnreadable }
        return cues
    }

    private static func stageExampleVideo(
        into directory: URL,
        bundle: Bundle,
        variant: HelpTutorialSampleMedia.Variant,
        fileManager: FileManager
    ) throws -> URL {
        guard let source = HelpTutorialSampleMedia.bundledVideoURL(bundle: bundle, variant: variant) else {
            throw BuildError.exampleVideoMissing
        }
        let mediaDirectory = directory.appendingPathComponent(mediaDirectoryName, isDirectory: true)
        try fileManager.createDirectory(at: mediaDirectory, withIntermediateDirectories: true)
        let destination = mediaDirectory.appendingPathComponent(source.lastPathComponent)
        if !fileManager.fileExists(atPath: destination.path) {
            try fileManager.copyItem(at: source, to: destination)
        }
        return destination
    }
}
#endif
