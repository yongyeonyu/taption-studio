import AVFoundation
import FinalierDecorKit
import Foundation
import Photos
import TaptionCoreEngine

// MARK: - Final Cut Pro bundle export (.fcpxml + Media/ + zip)
//
// Owner "Mac Final Cut Pro로 보내기": produce a single zipped bundle containing
// <name>.fcpxml (editable captions, relative Media/ refs), an SRT sidecar, and a
// Media/ folder with every referenced source clip copied in — so the project opens
// on a Mac without relinking. Photos-backed clips are exported to real files first.
//
// Paid app → always available (no free/paid tier gating). Whether Final Cut Pro
// actually opens the bundle is the owner's parked device-verify gate.
extension ContentViewModel {
    /// Default caption language subrole for the iTT role (`ITT.<code>`). The exact
    /// value is a parked FCP-verify detail; Korean is a safe default for this app.
    private var finalCutCaptionLanguageCode: String { "ko" }

    func requestFinalCutBundleExport() {
        guard !blocksPersistenceForNLEClipReorder(silent: false) else { return }
        guard !isSubtitleVideoExportInProgress else {
            statusMessage = inProgressStatusMessage(for: subtitleVideoExportOperation)
            return
        }

        let exportSubtitles = subtitlesApplyingPreparedBilingualTrack(correctedSubtitlesForCurrentFPS())
        guard exportSubtitles.contains(where: {
            !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else {
            statusMessage = AppUIStrings.fcpxmlExportNoSubtitleMessage
            return
        }

        guard let video = fallbackFinalCutProjectExportVideo else {
            statusMessage = AppUIStrings.fcpxmlExportNoVideoMessage
            return
        }

        let mappedClips = nleTimelineClips
        let clipTransitions = nleClipTransitions
        let clipTransitionDetails = nleClipTransitionDetails
        let styleSettings = subtitleStyleSettings
        let languageCode = finalCutCaptionLanguageCode
        let videoPhotoIdentifier = selectedPhotoLibraryVideoIdentifier
        let transitionFlatteningInput: NLEMultisourceDetachedBuildInput?
        do {
            transitionFlatteningInput = requiresFlattenedFCPXMLVideo
                ? try makeNLETransitionFlatteningInput()
                : nil
        } catch {
            statusMessage = AppUIStrings.fcpxmlExportFailed(
                error.localizedDescription
            )
            return
        }
        let outputFormat = editorInterfaceSettings.videoExportFormat
        let canvasSettings = videoCanvasDisplaySettings
        // FCPEMO1214: emoticons become their own clips (owner 1-1, 2-1).
        let decorDocument = decor.document
        let decorFPS = self.decorFPS

        isSubtitleVideoExportInProgress = true
        subtitleVideoExportOperation = .fcpxmlIncludeVideo
        subtitleVideoExportProgress = 0
        statusMessage = AppUIStrings.fcpxmlExportPreparingMessage

        subtitleVideoExportTask = Task { [weak self] in
            let lease = ContinuedAnalysisTaskCoordinator.shared.begin(
                components: [.videoExport],
                requiresGPU: false
            )
            var succeeded = false
            defer {
                ContinuedAnalysisTaskCoordinator.shared.finish(
                    .videoExport,
                    success: succeeded,
                    lease: lease
                )
            }
            do {
                let zipURL = try await Self.buildFinalCutBundle(
                    video: video,
                    videoPhotoIdentifier: videoPhotoIdentifier,
                    mappedClips: mappedClips,
                    clipTransitions: clipTransitions,
                    clipTransitionDetails: clipTransitionDetails,
                    transitionFlatteningInput: transitionFlatteningInput,
                    outputFormat: outputFormat,
                    canvasSettings: canvasSettings,
                    subtitles: exportSubtitles,
                    styleSettings: styleSettings,
                    captionLanguageCode: languageCode,
                    decorDocument: decorDocument,
                    decorFPS: decorFPS
                )
                await MainActor.run {
                    guard let self else { return }
                    succeeded = true
                    self.finishFinalCutBundleExport()
                    self.presentFinalCutBundleShare(zipURL: zipURL)
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.finishFinalCutBundleExport()
                    if error is CancellationError {
                        self.statusMessage = AppUIStrings.fcpxmlExportCancelledMessage
                    } else {
                        self.statusMessage = AppUIStrings.fcpxmlExportFailed(
                            (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                        )
                    }
                }
            }
        }
    }

    private func finishFinalCutBundleExport() {
        subtitleVideoExportTask = nil
        isSubtitleVideoExportInProgress = false
        subtitleVideoExportOperation = nil
        subtitleVideoExportProgress = 0
    }

    private func presentFinalCutBundleShare(zipURL: URL) {
        fcpxmlExportPreparedURL = zipURL
        fcpxmlExportPreparedExportURLs = [zipURL]
        isFCPXMLExportPickerPresented = true
        statusMessage = AppUIStrings.fcpxmlExportReadyMessage(zipURL.lastPathComponent)
        logAutomation(
            "fcpxml_bundle_prepared",
            fields: [
                "status": .string("ok"),
                "zip_filename": .string(AutomationLogger.pathTail(zipURL))
            ]
        )
    }

    // Heavy IO (Photos export, media copy, zip) stays off the main actor.
    private nonisolated static func buildFinalCutBundle(
        video: FinalCutProjectExportVideo,
        videoPhotoIdentifier: String?,
        mappedClips: [AISSProjectMappedClip],
        clipTransitions: [NLEClipTransition],
        clipTransitionDetails: [NLEClipTransitionDetails],
        transitionFlatteningInput: NLEMultisourceDetachedBuildInput?,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        canvasSettings: VideoCanvasDisplaySettings,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings,
        captionLanguageCode: String,
        decorDocument: DecorDocument,
        decorFPS: Double
    ) async throws -> URL {
        try Task.checkCancellation()
        let workingDirectory = try FinalCutProjectExport.makeTemporaryExportDirectory()
        let resolvedMediaDirectory = workingDirectory.appendingPathComponent("resolved-media", isDirectory: true)
        try FileManager.default.createDirectory(at: resolvedMediaDirectory, withIntermediateDirectories: true)

        let sourceVideo = try await resolveBundleVideo(
            video: video,
            photoIdentifier: videoPhotoIdentifier,
            into: resolvedMediaDirectory
        )
        var flattenedDirectoryURL: URL?
        defer {
            if let flattenedDirectoryURL {
                try? FileManager.default.removeItem(at: flattenedDirectoryURL)
            }
        }
        let resolvedClips: [FinalCutProjectExportClip]
        let resolvedVideo: FinalCutProjectExportVideo
        let exportedTransitions: [NLEClipTransition]
        let exportedTransitionDetails: [NLEClipTransitionDetails]
        if let transitionFlatteningInput {
            let flattened = try await prepareFlattenedNLETransitionVideo(
                input: transitionFlatteningInput,
                fallbackVideo: sourceVideo,
                outputFormat: outputFormat,
                canvasSettings: canvasSettings,
                reportProgress: { _ in }
            )
            flattenedDirectoryURL = flattened.outputURL
                .deletingLastPathComponent()
            resolvedClips = []
            resolvedVideo = flattened.video
            exportedTransitions = []
            exportedTransitionDetails = []
        } else {
            // Resolve every clip's media to a real file (Photos → exported
            // file). Empty result keeps the single-clip path.
            resolvedClips = try await resolveBundleExportClips(
                mappedClips: mappedClips,
                into: resolvedMediaDirectory
            )
            resolvedVideo = sourceVideo
            exportedTransitions = clipTransitions
            exportedTransitionDetails = clipTransitionDetails
        }

        try Task.checkCancellation()

        // Assign unique Media/<filename> names + the matching copy list.
        let plan = FinalCutProjectBundlePlanner.plan(video: resolvedVideo, clips: resolvedClips)

        // One PNG or alpha movie per visible emoticon; none without decoration.
        let decorations = FinalCutDecorExportPlanner.plan(
            document: decorDocument,
            decorFPS: decorFPS,
            exportFPS: plan.video.fps,
            canvasWidth: plan.video.width,
            canvasHeight: plan.video.height
        )
        var decorMedia: [FinalCutProjectBundleExport.MediaFile] = []
        if !decorations.isEmpty {
            let decorDirectory = workingDirectory.appendingPathComponent("emoticons", isDirectory: true)
            try FileManager.default.createDirectory(at: decorDirectory, withIntermediateDirectories: true)
            decorMedia = try await FinalCutDecorExportMedia.write(
                decorations,
                canvasWidth: plan.video.width,
                canvasHeight: plan.video.height,
                exportFPS: plan.video.fps,
                into: decorDirectory
            )
        }

        let sidecarURL = workingDirectory.appendingPathComponent("captions.srt")
        let xml = try FinalCutProjectExport.makeXML(
            video: plan.video,
            subtitles: subtitles,
            srtSidecarURL: sidecarURL,
            mediaReferenceMode: .relativeToBundleMedia,
            styleSettings: styleSettings,
            clips: plan.clips,
            clipTransitions: exportedTransitions,
            clipTransitionDetails: exportedTransitionDetails,
            subtitleRepresentation: .caption(format: .itt, languageCode: captionLanguageCode),
            decorations: decorations
        )
        let srt = SRTExport.contents(
            for: subtitles,
            speakerColorMode: .plain,
            styleSettings: styleSettings.normalized
        )

        let stem = FinalCutProjectExport.defaultFilename(videoURL: video.fileURL, srtURL: nil)
            .replacingOccurrences(of: ".\(FinalCutProjectExport.fileExtension)", with: "")

        try Task.checkCancellation()
        let result = try FinalCutProjectBundleExport.makeBundle(
            name: stem,
            fcpxml: xml,
            srt: srt,
            media: plan.media + decorMedia,
            into: workingDirectory
        )
        return result.zipURL
    }

    /// Ordered primary-storyline clips with each media reference resolved to a real
    /// file (Photos assets exported into `directory`).
    private nonisolated static func resolveBundleExportClips(
        mappedClips: [AISSProjectMappedClip],
        into directory: URL
    ) async throws -> [FinalCutProjectExportClip] {
        let primaryClips = mappedClips
            .filter { $0.timelineTrackType == FinalCutProjectExport.primaryStorylineTrackType }
            .sorted { $0.order < $1.order }

        var resolved: [FinalCutProjectExportClip] = []
        for clip in primaryClips {
            try Task.checkCancellation()
            guard let resolvedURL = try await resolveClipSourceFile(
                sourceURL: clip.sourceURL,
                photoIdentifier: nil, // Photos-backed clips carry a ph:// sourceURL
                suggestedName: clip.displayName,
                into: directory
            ) else {
                throw FinalCutProjectBundleExport.BundleError.missingMedia(clip.displayName)
            }
            resolved.append(
                FinalCutProjectExportClip(
                    stableClipID: clip.id,
                    fileURL: resolvedURL,
                    displayName: clip.displayName,
                    timelineStart: clip.timelineStart,
                    sourceStart: clip.sourceStart,
                    duration: clip.sourceEnd - clip.sourceStart,
                    sourceInstanceID: clip.sourceInstanceID,
                    sourceMediaFrameCount: clip.sourceMediaFrameCount
                )
            )
        }
        return resolved
    }

    private nonisolated static func resolveBundleVideo(
        video: FinalCutProjectExportVideo,
        photoIdentifier: String?,
        into directory: URL
    ) async throws -> FinalCutProjectExportVideo {
        guard let resolvedURL = try await resolveClipSourceFile(
            sourceURL: video.fileURL,
            photoIdentifier: photoIdentifier,
            suggestedName: video.displayName,
            into: directory
        ) else {
            throw FinalCutProjectBundleExport.BundleError.missingMedia(video.displayName)
        }
        return FinalCutProjectExportVideo(
            fileURL: resolvedURL,
            displayName: video.displayName,
            duration: video.duration,
            fps: video.fps,
            width: video.width,
            height: video.height,
            sourceTimecode: video.sourceTimecode
        )
    }

    /// Resolves a clip/video source to a real, readable file: the file URL if it
    /// exists, otherwise the Photos asset exported into `directory`. Returns nil
    /// when neither is available.
    private nonisolated static func resolveClipSourceFile(
        sourceURL: URL?,
        photoIdentifier: String?,
        suggestedName: String,
        into directory: URL
    ) async throws -> URL? {
        if let sourceURL, sourceURL.isFileURL {
            let didAccess = sourceURL.startAccessingSecurityScopedResource()
            defer { if didAccess { sourceURL.stopAccessingSecurityScopedResource() } }
            if FileManager.default.fileExists(atPath: sourceURL.path) {
                return sourceURL.standardizedFileURL
            }
        }

        // A Photos-backed source is either an explicit identifier (main video) or a
        // non-file `ph://` sourceURL (clips). PhotoLibraryVideoPlaybackPipeline
        // decodes both forms.
        let identifier = photoIdentifier
            ?? sourceURL.flatMap { $0.isFileURL ? nil : $0.absoluteString }
        guard let identifier,
              !identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let playbackAsset = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier)
        let outputURL = uniqueFileURL(
            preferredName: playbackAsset.displayName.isEmpty ? suggestedName : playbackAsset.displayName,
            fallbackExtension: "mov",
            in: directory
        )
        try await exportAVAssetToFile(playbackAsset.asset, to: outputURL)
        return outputURL
    }

    /// Passthrough-exports an AVAsset (e.g. a Photos video) to a real file.
    private nonisolated static func exportAVAssetToFile(_ asset: AVAsset, to outputURL: URL) async throws {
        try? FileManager.default.removeItem(at: outputURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw FinalCutProjectBundleExport.BundleError.writeFailed("cannot create export session for Photos clip")
        }
        session.outputURL = outputURL
        session.outputFileType = .mov
        session.shouldOptimizeForNetworkUse = false
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { continuation.resume() }
        }
        guard session.status == .completed else {
            throw FinalCutProjectBundleExport.BundleError.writeFailed(
                session.error?.localizedDescription ?? "Photos clip export failed"
            )
        }
    }

    private nonisolated static func uniqueFileURL(
        preferredName: String,
        fallbackExtension: String,
        in directory: URL
    ) -> URL {
        let trimmed = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = (trimmed as NSString).deletingPathExtension
        let ext = (trimmed as NSString).pathExtension.isEmpty ? fallbackExtension : (trimmed as NSString).pathExtension
        let safeBase = base.isEmpty ? "clip" : base.replacingOccurrences(of: "/", with: "-")

        var candidate = directory.appendingPathComponent("\(safeBase).\(ext)")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(safeBase)-\(counter).\(ext)")
            counter += 1
        }
        return candidate
    }
}
