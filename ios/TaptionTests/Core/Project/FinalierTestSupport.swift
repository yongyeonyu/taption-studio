import CoreGraphics
import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit
@testable import Taption

/// Real `.finalier` packages for suites that need a project on disk (listing,
/// rename, duplicate, delete, recents, queue). Everything goes through the
/// production store, so a fixture is exactly what the app would have written.
enum FinalierTestSupport {
    static let fps = 30_000.0 / 1_001.0

    @discardableResult
    static func publishProject(
        at packageURL: URL,
        text: String = "Hello",
        mediaURL: URL? = nil,
        memo: String? = nil,
        playheadFrame: Int? = nil,
        photoLibraryIdentifier: String? = nil,
        sourceURL: URL? = nil,
        subtitleTranslationState: SubtitleTranslationProjectState = .initial,
        now: Date = Date()
    ) throws -> FinalierSaveOutcome {
        var clips: [AISSProjectMappedClip] = []
        if let mediaURL = mediaURL ?? sourceURL {
            clips = [
                AISSProjectMappedClip(
                    id: "clip-1", order: 0, kind: .video, sourceURL: mediaURL, displayName: "Clip",
                    timelineStartFrame: 0, timelineEndFrame: 120,
                    timelineStart: FrameClockSync.time(for: 0, fps: fps),
                    timelineEnd: FrameClockSync.time(for: 120, fps: fps),
                    sourceFrameCount: 120, sourceDuration: FrameClockSync.time(for: 120, fps: fps),
                    sourceStartFrame: 0, sourceEndFrame: 120, sourceMediaFrameCount: 120,
                    fps: fps, sourceSize: CGSize(width: 1920, height: 1080),
                    sourceInstanceID: "instance-1"
                )
            ]
        }
        let snapshot = TaptionFinalierSaveSnapshot(
            destinationURL: packageURL,
            subtitles: [
                SubtitleSegment(
                    index: 1,
                    start: FrameClockSync.time(for: 10, fps: fps),
                    end: FrameClockSync.time(for: 50, fps: fps),
                    text: text
                )
            ],
            clips: clips,
            fps: fps,
            totalFrames: 120,
            environment: TaptionEditEnvironment(
                editor: TaptionEditEnvironment.EditorState(lastPlayheadFrame: playheadFrame),
                media: TaptionEditEnvironment.MediaIdentity(
                    mediaSource: photoLibraryIdentifier == nil ? "file" : "photo_library",
                    photoLibraryIdentifier: photoLibraryIdentifier,
                    securityScopedBookmarkBase64: nil
                )
            ),
            styleSettings: .desktopDefault,
            subtitleTranslationState: subtitleTranslationState,
            browserMemo: memo,
            now: now
        )
        return try FinalierProjectStore.publish(snapshot: snapshot)
    }

    static func makeProjectDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("finalier-projects-\(UUID().uuidString)", isDirectory: true)
        let directory = root.appendingPathComponent("project", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func removeProjectDirectory(_ directory: URL) {
        if let entries = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil
        ) {
            for entry in entries where entry.pathExtension == "finalier" {
                FinalierProjectPaths.removeState(for: entry)
            }
        }
        try? FileManager.default.removeItem(at: directory.deletingLastPathComponent())
    }

    // MARK: Legacy-shaped writer facade (tests only)

    /// Seconds -> half-open frame. The `(F + 0.5) / fps` fixtures used across the
    /// editor suites map back to frame `F`.
    private static func frame(_ seconds: TimeInterval, fps: Double) -> Int {
        Int(((seconds * fps) + 1e-6).rounded(.down))
    }

    /// Publishes one generation from the seconds-based inputs the pre-package
    /// writer took, so editor suites can keep their fixtures. Clips become
    /// frame-native mapped clips with stable `fcpxml_clip_<n>` ids (or the
    /// supplied stable id) and one lineage token per source file.
    @discardableResult
    static func write(
        to url: URL,
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        clips: [FinalCutProjectExportClip],
        clipTransitions: [NLEClipTransition] = [],
        clipTransitionDetails: [NLEClipTransitionDetails] = [],
        environment: TaptionEditEnvironment,
        styleSettings: SubtitleStyleSettings,
        projectUserSettings: TaptionProjectUserSettingsAsset? = nil,
        markers: [TaptionProjectMarkerRecord] = [],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        speechRanges: [WaveformSpeechRange] = [],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        speechAnalysisProvenances: [SpeechAnalysisProvenance] = [],
        speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
        wordCorrectionRecognitionBaseline: WordCorrectionRecognitionBaseline? = nil,
        subtitleTranslationState: SubtitleTranslationProjectState = .initial,
        now: Date = Date()
    ) throws -> FinalierSaveOutcome {
        let rate = FrameClockSync.normalizeFPS(video.fps)
        let mediaFrames = max(1, frame(video.duration, fps: rate) + 1)
        var instanceBySource: [String: String] = [:]
        let mapped: [AISSProjectMappedClip] = clips.enumerated().map { index, clip in
            let start = frame(clip.timelineStart, fps: rate)
            let end = max(start + 1, frame(clip.timelineStart + clip.duration + 0.5 / rate, fps: rate))
            let sourceStart = frame(clip.sourceStart, fps: rate)
            let length = end - start
            let key = clip.fileURL?.path ?? "none"
            let instance = clip.sourceInstanceID
                ?? instanceBySource[key]
                ?? "instance_\(index)"
            instanceBySource[key] = instance
            return AISSProjectMappedClip(
                id: clip.stableClipID ?? "fcpxml_clip_\(index)",
                order: index, kind: .video, sourceURL: clip.fileURL, displayName: clip.displayName,
                timelineStartFrame: start, timelineEndFrame: end,
                timelineStart: FrameClockSync.time(for: start, fps: rate),
                timelineEnd: FrameClockSync.time(for: end, fps: rate),
                sourceFrameCount: length,
                sourceDuration: FrameClockSync.time(for: length, fps: rate),
                sourceStartFrame: sourceStart, sourceEndFrame: sourceStart + length,
                sourceMediaFrameCount: clip.sourceMediaFrameCount ?? max(mediaFrames, sourceStart + length),
                fps: rate, sourceSize: CGSize(width: video.width, height: video.height),
                sourceInstanceID: instance
            )
        }
        let total = max(
            mapped.map(\.timelineEndFrame).max() ?? 0,
            FrameClockSync.maxUpperFrame(for: subtitles, fps: rate)
        )
        return try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
            destinationURL: url,
            subtitles: subtitles,
            clips: mapped,
            fps: rate,
            totalFrames: total,
            clipTransitions: clipTransitions,
            clipTransitionDetails: clipTransitionDetails,
            environment: environment,
            styleSettings: styleSettings,
            projectUserSettings: projectUserSettings,
            markers: markers,
            timelineFillerState: timelineFillerState,
            speechRanges: speechRanges,
            videoCanvasDisplaySettings: videoCanvasDisplaySettings,
            speechAnalysisProvenances: speechAnalysisProvenances,
            speechTimelineAnalysis: speechTimelineAnalysis,
            wordCorrectionRecognitionBaseline: wordCorrectionRecognitionBaseline,
            subtitleTranslationState: subtitleTranslationState,
            now: now
        ))
    }
}
