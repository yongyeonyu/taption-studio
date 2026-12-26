import AVFoundation
import CryptoKit
import Foundation
import TaptionCoreEngine
import TaptionSubtitlePolicy

extension ContentViewModel {
    @discardableResult
    func rejectMutationOfLockedBackgroundExportProject(at projectURL: URL) -> Bool {
        let identifier = "project:\(projectURL.standardizedFileURL.path)"
        guard BackgroundBurnedExportCoordinator.shared.isProjectLocked(identifier) else {
            return false
        }
        statusMessage = AppUIStrings.backgroundBurnedExportProjectLockedMessage
        return true
    }

    var backgroundBurnedExportProjectIdentifier: String {
        if let loadedAISSProjectURL {
            return "project:\(loadedAISSProjectURL.standardizedFileURL.path)"
        }
        if let selectedVideoURL {
            return "media:\(Self.nleRuntimeSourceKey(for: selectedVideoURL))"
        }
        if let selectedPhotoLibraryVideoIdentifier {
            return "photos:\(selectedPhotoLibraryVideoIdentifier)"
        }
        if let firstClip = nleTimelineClips.first {
            return "timeline:\(firstClip.sourceInstanceID)"
        }
        return "session:\(ObjectIdentifier(self))"
    }

    func startBackgroundBurnedSubtitleVideoExport(
        source: BurnedSubtitleVideoExportSource?,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        sourceDisplayName: String,
        fps: Double,
        canvasSettings: VideoCanvasDisplaySettings,
        presentationReferenceWidth: CGFloat?
    ) {
        let coordinator = BackgroundBurnedExportCoordinator.shared
        // A finished result that is not in Photos is saved or deleted first;
        // the same request starts once the user has chosen.
        if coordinator.deferNewExportForUnsavedResult({ [weak self] in
            self?.startBackgroundBurnedSubtitleVideoExport(
                source: source,
                subtitles: subtitles,
                styleSettings: styleSettings,
                outputFormat: outputFormat,
                sourceDisplayName: sourceDisplayName,
                fps: fps,
                canvasSettings: canvasSettings,
                presentationReferenceWidth: presentationReferenceWidth
            )
        }) {
            return
        }
        let projectIdentifier = backgroundBurnedExportProjectIdentifier
        let projectDisplayName = loadedAISSProjectURL?.deletingPathExtension().lastPathComponent
            ?? sourceDisplayName
        guard coordinator.beginSnapshotPreparation(
            projectIdentifier: projectIdentifier,
            projectDisplayName: projectDisplayName
        ) else {
            statusMessage = AppUIStrings.backgroundBurnedExportAlreadyRunningMessage
            coordinator.isDetailPresented = true
            return
        }

        let preparationTask = Task { @MainActor in
            var preparedSnapshot: BackgroundBurnedExportSnapshot?
            do {
                let snapshot = try await makeBackgroundBurnedExportSnapshot(
                    source: source,
                    subtitles: subtitles,
                    styleSettings: styleSettings,
                    outputFormat: outputFormat,
                    sourceDisplayName: sourceDisplayName,
                    fps: fps,
                    canvasSettings: canvasSettings,
                    presentationReferenceWidth: presentationReferenceWidth,
                    projectIdentifier: projectIdentifier,
                    projectDisplayName: projectDisplayName
                )
                preparedSnapshot = snapshot
                try Task.checkCancellation()
                try await coordinator.start(snapshot: snapshot)
            } catch is CancellationError {
                if let preparedSnapshot {
                    try? await BackgroundBurnedExportJobStore.shared.removeJob(
                        preparedSnapshot.jobID
                    )
                }
                coordinator.finishSnapshotPreparation()
                logAutomation(
                    "background_burned_export_snapshot_cancelled",
                    fields: ["project_identifier": .string(projectIdentifier), "status": .string("cancelled")]
                )
            } catch {
                coordinator.finishSnapshotPreparation()
                if case let BackgroundBurnedExportRuntimeError.insufficientStorage(
                    requiredBytes,
                    availableBytes
                ) = error,
                   let requiredBytes,
                   let availableBytes {
                    let requiredText = BackgroundBurnedExportRuntimeError.formattedByteCount(requiredBytes)
                    let availableText = BackgroundBurnedExportRuntimeError.formattedByteCount(availableBytes)
                    statusMessage = AppUIStrings.backgroundBurnedExportInsufficientStorageMessage(
                        required: requiredText,
                        available: availableText
                    )
                    logAutomation(
                        "background_burned_export_snapshot_failed",
                        fields: [
                            "project_identifier": .string(projectIdentifier),
                            "reason": .string(error.localizedDescription),
                            "required_bytes": .int(Int(requiredBytes)),
                            "available_bytes": .int(Int(availableBytes)),
                            "required_gb": .double(Double(requiredBytes) / 1_000_000_000),
                            "available_gb": .double(Double(availableBytes) / 1_000_000_000),
                            "status": .string("failed")
                        ]
                    )
                } else {
                    statusMessage = AppUIStrings.videoWithSubtitlesExportFailed(error.localizedDescription)
                    logAutomation(
                        "background_burned_export_snapshot_failed",
                        fields: [
                            "project_identifier": .string(projectIdentifier),
                            "reason": .string(error.localizedDescription),
                            "status": .string("failed")
                        ]
                    )
                }
            }
        }
        coordinator.registerSnapshotPreparationTask(preparationTask)
    }

    private func makeBackgroundBurnedExportSnapshot(
        source: BurnedSubtitleVideoExportSource?,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings,
        outputFormat: EditorInterfaceSettings.VideoExportFormat,
        sourceDisplayName: String,
        fps: Double,
        canvasSettings: VideoCanvasDisplaySettings,
        presentationReferenceWidth: CGFloat?,
        projectIdentifier: String,
        projectDisplayName: String
    ) async throws -> BackgroundBurnedExportSnapshot {
        let jobID = UUID()
        let store = BackgroundBurnedExportJobStore.shared
        let stagingDirectory = try await store.createStagingDirectory(jobID: jobID)
        do {
            let staged: StagedBackgroundBurnedExportMedia
            if nleTimelineClips.isEmpty {
                guard let source else {
                    throw BackgroundBurnedExportRuntimeError.missingInput
                }
                staged = try await stageStandaloneBackgroundBurnedExportSource(
                    source,
                    store: store,
                    jobID: jobID,
                    stagingDirectory: stagingDirectory
                )
            } else {
                staged = try await stageTimelineBackgroundBurnedExportSources(
                    store: store,
                    jobID: jobID,
                    stagingDirectory: stagingDirectory
                )
            }
            try Task.checkCancellation()

            let renderResources = try await stageBackgroundBurnedExportRenderResources(
                styleSettings: styleSettings,
                store: store,
                jobID: jobID
            )
            let normalizedFPS = FrameClockSync.normalizeFPS(fps)
            let frameRate = FrameTimeQuantizer.rate(for: normalizedFPS)
            let totalFrameCount = nleTimelineClips.isEmpty
                ? max(1, videoState.totalFrames)
                : max(1, nlePlaybackMinimumTimelineFrames())
            let snapshot = BackgroundBurnedExportSnapshot(
                jobID: jobID,
                projectIdentifier: projectIdentifier,
                projectGeneration: backgroundBurnedExportProjectGeneration(
                    mediaAssets: staged.mediaAssets,
                    subtitles: subtitles,
                    styleSettings: styleSettings
                ),
                projectDisplayName: projectDisplayName,
                sourceDisplayName: sourceDisplayName,
                standaloneMedia: staged.standaloneMedia,
                mediaAssets: staged.mediaAssets,
                clips: staged.clips,
                fillerClips: timelineFillerState.clips,
                transitions: nleClipTransitions,
                transitionDetails: nleClipTransitionDetails,
                minimumTimelineFrames: nleTimelineClips.isEmpty
                    ? 0
                    : nlePlaybackMinimumTimelineFrames(),
                frameRateNumerator: Int64(frameRate.numerator),
                frameRateDenominator: Int64(frameRate.denominator),
                totalFrameCount: totalFrameCount,
                subtitles: subtitles,
                styleSettings: styleSettings,
                canvasSettings: canvasSettings,
                presentationReferenceWidth: Double(
                    presentationReferenceWidth
                        ?? SubtitleOverlayPresentationMetrics.referenceVideoWidth
                ),
                outputFormat: outputFormat,
                outputProfileIdentifier: outputFormat == .webmAV1
                    ? editorInterfaceSettings.videoExportAV1Profile.rawValue
                    : "",
                renderResources: renderResources,
                loudnessNormalization: BackgroundBurnedExportLoudnessSettings(
                    enabled: editorInterfaceSettings.videoExportLoudnessNormalizationEnabled,
                    targetLUFS: editorInterfaceSettings.videoExportTargetLUFS,
                    maximumTruePeakDBTP: -1,
                    inputIdentifier: SHA256.hash(data: Data((
                        staged.mediaAssets.map(\.sha256).joined(separator: ":")
                            + ":" + (staged.standaloneMedia?.sha256 ?? "")
                            + ":" + backgroundBurnedExportProjectGeneration(
                                mediaAssets: staged.mediaAssets,
                                subtitles: subtitles,
                                styleSettings: styleSettings
                            )
                    ).utf8)).map { String(format: "%02x", $0) }.joined()
                ),
                customFontSnapshot: renderResources.customFontSnapshot,
                decorData: decorExportData,
                subtitleEmphasis: subtitleEmphasisForExport(subtitles)
            )
            let runtimeSource = try await BackgroundBurnedExportRuntime.makeSource(
                snapshot: snapshot,
                jobDirectory: stagingDirectory
            )
            let outputConfiguration = try await BurnedSubtitleVideoExportRenderer
                .resolveBackgroundOutputConfiguration(
                    source: runtimeSource,
                    outputFormat: outputFormat,
                    fallbackBaseName: sourceDisplayName,
                    fps: normalizedFPS,
                    canvasSettings: canvasSettings,
                    presentationReferenceWidth: CGFloat(snapshot.presentationReferenceWidth),
                    outputProfileIdentifier: snapshot.outputProfileIdentifier
                )
            let finalizedSnapshot = snapshot.replacingOutputConfiguration(outputConfiguration)
            guard finalizedSnapshot.isValid() else {
                throw BackgroundBurnedExportRuntimeError.invalidSnapshot
            }
            let stagedInputByteCount = staged.mediaAssets.reduce(Int64(0)) { $0 + $1.byteCount }
                + (staged.standaloneMedia?.byteCount ?? 0)
            let estimatedOutputByteCount = Self.backgroundBurnedExportEstimatedOutputByteCount(
                configuration: outputConfiguration,
                totalFrameCount: totalFrameCount
            )
            let loudnessEnabled = finalizedSnapshot.loudnessNormalization?.enabled == true
            let requiredAfterStaging = Self.backgroundBurnedExportRequiredFreeSpaceAfterStaging(
                estimatedOutputByteCount: estimatedOutputByteCount,
                stagedInputByteCount: stagedInputByteCount,
                loudnessNormalizationEnabled: loudnessEnabled
            )
            // Inputs are reclaimed before assembly (when loudness is disabled),
            // and chunks/audio are reclaimed right after output commit, before Photos delivery.
            try Self.requireBackgroundBurnedExportFreeSpace(
                byteCount: requiredAfterStaging,
                at: stagingDirectory,
                stage: "prepare_snapshot",
                estimatedOutputByteCount: estimatedOutputByteCount,
                stagedInputByteCount: stagedInputByteCount,
                loudnessNormalizationEnabled: loudnessEnabled
            )
            AutomationLogger.shared.log("background_burned_export_snapshot_prepared", fields: [
                "job_id": .string(jobID.uuidString),
                "project_generation": .string(finalizedSnapshot.projectGeneration),
                "output_format": .string(finalizedSnapshot.outputFormat.rawValue),
                "fps_numerator": .int(Int(finalizedSnapshot.frameRateNumerator)),
                "fps_denominator": .int(Int(finalizedSnapshot.frameRateDenominator)),
                "frame_count": .int(finalizedSnapshot.totalFrameCount),
                "clip_count": .int(finalizedSnapshot.clips.count),
                "media_asset_count": .int(finalizedSnapshot.mediaAssets.count),
                "presentation_reference_width": .double(finalizedSnapshot.presentationReferenceWidth),
                "video_format_signature": .string(outputConfiguration.videoFormatSignature),
                "audio_format_signature": .string(outputConfiguration.audioFormatSignature),
                "pinned_font_count": .int(renderResources.fonts.count),
                "pinned_legacy_avatar_count": .int(renderResources.legacyAvatars.count),
                "pinned_avatar_pack_count": .int(renderResources.avatarPacks.count)
            ])
            try Task.checkCancellation()
            return finalizedSnapshot
        } catch {
            if error is CancellationError {
                store.markJobCancelledImmediately(jobID)
            }
            try? await store.removeJob(jobID)
            throw error
        }
    }

    private func stageBackgroundBurnedExportRenderResources(
        styleSettings: SubtitleStyleSettings,
        store: BackgroundBurnedExportJobStore,
        jobID: UUID
    ) async throws -> BackgroundBurnedExportRenderResourcesSnapshot {
        let catalog = CustomFontLibraryCatalog.registeredSnapshot(forceReload: true)
        var fontNames = [styleSettings.fontFamily]
        for index in SpeakerPresentation.slots.indices {
            let prefix = styleSettings.speakerPrefixStyle(for: index)
            if prefix.usesCustomFont {
                fontNames.append(prefix.fontFamily)
            }
        }
        var fonts: [BackgroundBurnedExportPinnedFont] = []
        var seenFontNames = Set<String>()
        for name in fontNames {
            guard let asset = catalog.importedFont(named: name),
                  seenFontNames.insert(asset.postScriptName).inserted else { continue }
            let sourceURL = CustomFontLibraryCatalog.sharedStore.fileURL(for: asset)
            let fileExtension = sourceURL.pathExtension.lowercased()
            guard ["ttf", "otf"].contains(fileExtension) else {
                throw BackgroundBurnedExportRuntimeError.invalidSnapshot
            }
            let file = try await store.copyRenderResource(
                from: sourceURL,
                jobID: jobID,
                relativePath: "render-resources/fonts/\(asset.id).\(fileExtension)"
            )
            fonts.append(BackgroundBurnedExportPinnedFont(asset: asset, file: file))
        }

        var legacyAvatars: [BackgroundBurnedExportPinnedLegacyAvatar] = []
        let legacyTokens = [
            styleSettings.speakerS1Image,
            styleSettings.speakerS2Image,
            styleSettings.speakerS3Image,
            styleSettings.speakerS4Image
        ]
        var seenLegacyAvatarIDs = Set<String>()
        for token in legacyTokens {
            guard let assetID = SpeakerAvatarCatalog.assetID(for: token),
                  seenLegacyAvatarIDs.insert(assetID).inserted else { continue }
            let sourceURL = SpeakerAvatarCatalog.sharedStore.fileURL(forAssetID: assetID)
            let file = try await store.copyRenderResource(
                from: sourceURL,
                jobID: jobID,
                relativePath: "render-resources/avatars/avatar-\(assetID).png"
            )
            legacyAvatars.append(
                BackgroundBurnedExportPinnedLegacyAvatar(assetID: assetID, file: file)
            )
        }

        let packStore = SpeakerAvatarPackStore.shared
        var avatarPacks: [BackgroundBurnedExportPinnedAvatarPack] = []
        var seenCharacters = Set<SpeakerAvatarCharacterReference>()
        for index in SpeakerPresentation.slots.indices {
            guard let character = styleSettings.speakerAvatarCharacter(for: index),
                  character.isImported,
                  seenCharacters.insert(character).inserted else { continue }
            guard let manifest = packStore.manifest(for: character) else {
                throw BackgroundBurnedExportRuntimeError.invalidSnapshot
            }
            let sourceDirectory = packStore.packDirectoryURL(for: character)
            let destinationDirectory = "render-resources/avatar-packs/\(character.characterID)/\(character.versionID)"
            let manifestFile = try await store.copyRenderResource(
                from: sourceDirectory.appendingPathComponent("manifest.json"),
                jobID: jobID,
                relativePath: "\(destinationDirectory)/manifest.json"
            )
            guard let talkingURL = packStore.sheetURL(for: character, kind: .talking),
                  let expressionURL = packStore.sheetURL(for: character, kind: .expression) else {
                throw BackgroundBurnedExportRuntimeError.invalidSnapshot
            }
            let talkingFile = try await store.copyRenderResource(
                from: talkingURL,
                jobID: jobID,
                relativePath: "\(destinationDirectory)/\(manifest.talkingFilename)"
            )
            let expressionFile = try await store.copyRenderResource(
                from: expressionURL,
                jobID: jobID,
                relativePath: "\(destinationDirectory)/\(manifest.expressionFilename)"
            )
            avatarPacks.append(
                BackgroundBurnedExportPinnedAvatarPack(
                    character: character,
                    manifest: manifest,
                    manifestFile: manifestFile,
                    talkingFile: talkingFile,
                    expressionFile: expressionFile
                )
            )
        }
        return BackgroundBurnedExportRenderResourcesSnapshot(
            fonts: fonts,
            legacyAvatars: legacyAvatars,
            avatarPacks: avatarPacks
        )
    }

    private func stageStandaloneBackgroundBurnedExportSource(
        _ source: BurnedSubtitleVideoExportSource,
        store: BackgroundBurnedExportJobStore,
        jobID: UUID,
        stagingDirectory: URL
    ) async throws -> StagedBackgroundBurnedExportMedia {
        if case .fileURL(let sourceURL) = source,
           sourceURL.isFileURL,
           FileManager.default.fileExists(atPath: sourceURL.path) {
            let didAccess = sourceURL.startAccessingSecurityScopedResource()
            defer { if didAccess { sourceURL.stopAccessingSecurityScopedResource() } }
            try Self.requireBackgroundBurnedExportFreeSpace(
                byteCount: Self.backgroundBurnedExportFileByteCount(at: sourceURL),
                at: stagingDirectory,
                stage: "stage_standalone_source",
                stagedInputByteCount: Self.backgroundBurnedExportFileByteCount(at: sourceURL)
            )
            let media = try await store.copyInput(
                from: sourceURL,
                jobID: jobID,
                sourceIdentifier: Self.nleRuntimeSourceKey(for: sourceURL),
                clipIDs: []
            )
            return StagedBackgroundBurnedExportMedia(
                standaloneMedia: media,
                mediaAssets: [],
                clips: []
            )
        }

        let asset = try await source.loadAsset()
        let materializedURL = try await materializeBackgroundBurnedExportAsset(
            asset,
            named: source.displayName,
            in: stagingDirectory
        )
        defer { try? FileManager.default.removeItem(at: materializedURL) }
        let media = try await store.copyInput(
            from: materializedURL,
            jobID: jobID,
            sourceIdentifier: source.displayName,
            clipIDs: [],
            moveSource: true
        )
        return StagedBackgroundBurnedExportMedia(
            standaloneMedia: media,
            mediaAssets: [],
            clips: []
        )
    }

    private func stageTimelineBackgroundBurnedExportSources(
        store: BackgroundBurnedExportJobStore,
        jobID: UUID,
        stagingDirectory: URL
    ) async throws -> StagedBackgroundBurnedExportMedia {
        let grouped = Dictionary(grouping: nleTimelineClips) { clip in
            clip.sourceURL.map(Self.nleRuntimeSourceKey(for:))
                ?? "runtime:\(clip.sourceInstanceID)"
        }
        var mediaBySource: [String: BackgroundBurnedExportMediaAsset] = [:]
        var mediaAssets: [BackgroundBurnedExportMediaAsset] = []
        var copiedFiles: [String: URL] = [:]

        for (sourceIdentifier, clips) in grouped {
            try Task.checkCancellation()
            guard let first = clips.first else { continue }
            let sourceURL = resolvedFileBackedRuntimeURL(for: first)
                ?? first.sourceURL.flatMap { $0.isFileURL ? $0 : nil }
            let media: BackgroundBurnedExportMediaAsset
            if let sourceURL,
               FileManager.default.fileExists(atPath: sourceURL.path) {
                let didAccess = sourceURL.startAccessingSecurityScopedResource()
                defer { if didAccess { sourceURL.stopAccessingSecurityScopedResource() } }
                try Self.requireBackgroundBurnedExportFreeSpace(
                    byteCount: Self.backgroundBurnedExportFileByteCount(at: sourceURL),
                    at: stagingDirectory,
                    stage: "stage_timeline_source",
                    stagedInputByteCount: Self.backgroundBurnedExportFileByteCount(at: sourceURL)
                )
                media = try await store.copyInput(
                    from: sourceURL,
                    jobID: jobID,
                    sourceIdentifier: sourceIdentifier,
                    clipIDs: clips.map(\.id)
                )
            } else if let asset = try await runtimeAsset(for: first) {
                let materializedURL = try await materializeBackgroundBurnedExportAsset(
                    asset,
                    named: first.displayName,
                    in: stagingDirectory
                )
                defer { try? FileManager.default.removeItem(at: materializedURL) }
                media = try await store.copyInput(
                    from: materializedURL,
                    jobID: jobID,
                    sourceIdentifier: sourceIdentifier,
                    clipIDs: clips.map(\.id),
                    moveSource: true
                )
            } else {
                throw BackgroundBurnedExportRuntimeError.missingInput
            }
            mediaBySource[sourceIdentifier] = media
            mediaAssets.append(media)
            copiedFiles[sourceIdentifier] = media.fileURL(in: stagingDirectory)
        }

        let stagedClips = nleTimelineClips.map { clip -> AISSProjectMappedClip in
            let key = clip.sourceURL.map(Self.nleRuntimeSourceKey(for:))
                ?? "runtime:\(clip.sourceInstanceID)"
            return clip.replacingSourceURL(copiedFiles[key])
        }
        guard stagedClips.allSatisfy({ $0.sourceURL?.isFileURL == true }),
              mediaBySource.count == grouped.count else {
            throw BackgroundBurnedExportRuntimeError.missingInput
        }
        return StagedBackgroundBurnedExportMedia(
            standaloneMedia: nil,
            mediaAssets: mediaAssets,
            clips: stagedClips
        )
    }

    private func runtimeAsset(for clip: AISSProjectMappedClip) async throws -> AVAsset? {
        if let asset = nleRuntimeAssetByClipID[clip.id] {
            return asset
        }
        guard let sourceURL = clip.sourceURL,
              !sourceURL.isFileURL,
              let identifier = PhotoLibraryVideoPlaybackPipeline
                .candidateLocalIdentifiers(from: sourceURL.absoluteString).first else {
            return nil
        }
        return try await PhotoLibraryVideoPlaybackPipeline.load(
            localIdentifier: identifier
        ).asset
    }

    private func backgroundBurnedExportProjectGeneration(
        mediaAssets: [BackgroundBurnedExportMediaAsset],
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings
    ) -> String {
        var components = [
            "project=\(projectFileGenerationComponent)",
            "clips=\(nleTimelineClipsRevision)",
            "filler=\(timelineFillerRevision)",
            "transitions=\(nleClipTransitionsRevision)",
            "subtitles=\(subtitleSourceRevision)",
            "sources=\(mediaAssets.map(\.sha256).sorted().joined(separator: ","))"
        ]
        let encoder = JSONEncoder()
        if let subtitleData = try? encoder.encode(subtitles) {
            components.append(SHA256.hash(data: subtitleData).map { String(format: "%02x", $0) }.joined())
        }
        if let styleData = try? encoder.encode(styleSettings.normalized) {
            components.append(SHA256.hash(data: styleData).map { String(format: "%02x", $0) }.joined())
        }
        // TXTDCR1205: only a project with decoration gains a component, so a
        // job for a project without it keeps the identity it always had.
        if let decorExportData {
            components.append(
                "decor=" + SHA256.hash(data: decorExportData).map { String(format: "%02x", $0) }.joined())
        }
        return components.joined(separator: "|")
    }

    private var projectFileGenerationComponent: String {
        guard let url = loadedAISSProjectURL,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            return "unsaved"
        }
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(size):\(Int64(modified * 1_000))"
    }

    /// Video and audio bytes the frozen output configuration produces for the
    /// whole timeline. Audio falls back to the stereo AAC rate when a format
    /// (Opus) records no bit rate.
    nonisolated static func backgroundBurnedExportEstimatedOutputByteCount(
        configuration: BackgroundBurnedExportOutputConfiguration,
        totalFrameCount: Int
    ) -> Int64 {
        guard configuration.frameRateNumerator > 0, totalFrameCount > 0 else { return 0 }
        let seconds = Double(totalFrameCount) * Double(configuration.frameRateDenominator)
            / Double(configuration.frameRateNumerator)
        let bitsPerSecond = Double(max(0, configuration.videoAverageBitRate))
            + Double(configuration.audioBitRate ?? 192_000)
        return Int64((seconds * bitsPerSecond / 8).rounded(.up))
    }

    nonisolated static let backgroundBurnedExportStorageSafetyMarginBytes: Int64 = 256 * 1_048_576

    nonisolated static func backgroundBurnedExportRequiredFreeSpaceAfterStaging(
        estimatedOutputByteCount: Int64,
        stagedInputByteCount: Int64,
        loudnessNormalizationEnabled: Bool
    ) -> Int64 {
        let output = max(0, estimatedOutputByteCount)
        let staged = max(0, stagedInputByteCount)
        guard output > 0 else { return 0 }
        if loudnessNormalizationEnabled {
            return (2 * output) + backgroundBurnedExportStorageSafetyMarginBytes
        }
        let peakAfterInputsReclaimed = max(0, (2 * output) - staged)
        return max(output, peakAfterInputsReclaimed) + backgroundBurnedExportStorageSafetyMarginBytes
    }

    /// `nil` free space means the sample is unavailable, so the export proceeds.
    nonisolated static func backgroundBurnedExportHasFreeSpace(
        requiredByteCount: Int64,
        availableByteCount: Int64?
    ) -> Bool {
        guard let availableByteCount else { return true }
        return availableByteCount >= requiredByteCount
    }

    private nonisolated static func backgroundBurnedExportFileByteCount(at url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    private nonisolated static func requireBackgroundBurnedExportFreeSpace(
        byteCount: Int64,
        at directory: URL,
        stage: String = "unspecified",
        estimatedOutputByteCount: Int64 = 0,
        stagedInputByteCount: Int64 = 0,
        loudnessNormalizationEnabled: Bool = false
    ) throws {
        let available = (try? directory.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        ))?.volumeAvailableCapacityForImportantUsage
        let hasFreeSpace = backgroundBurnedExportHasFreeSpace(
            requiredByteCount: byteCount,
            availableByteCount: available
        )
        let availableBytes = available ?? -1
        let shortfallBytes = available.map { max(0, byteCount - $0) } ?? 0
        var fields: [String: AutomationLogValue] = [
            "stage": .string(stage),
            "required_bytes": .int(Int(byteCount)),
            "required_gb": .double(Double(byteCount) / 1_000_000_000),
            "available_bytes": .int(Int(availableBytes)),
            "available_gb": .double(available.map { Double($0) / 1_000_000_000 } ?? -1),
            "shortfall_bytes": .int(Int(shortfallBytes)),
            "shortfall_gb": .double(Double(shortfallBytes) / 1_000_000_000),
            "estimated_output_bytes": .int(Int(estimatedOutputByteCount)),
            "estimated_output_gb": .double(Double(estimatedOutputByteCount) / 1_000_000_000),
            "staged_input_bytes": .int(Int(stagedInputByteCount)),
            "staged_input_gb": .double(Double(stagedInputByteCount) / 1_000_000_000),
            "loudness_enabled": .bool(loudnessNormalizationEnabled),
            "status": .string(hasFreeSpace ? "ok" : "insufficient_storage")
        ]
        if !hasFreeSpace {
            fields["required_display"] = .string(BackgroundBurnedExportRuntimeError.formattedByteCount(byteCount))
            if let available {
                fields["available_display"] = .string(BackgroundBurnedExportRuntimeError.formattedByteCount(available))
            }
            AutomationLogger.shared.log("background_burned_export_storage_check_failed", fields: fields)
            throw BackgroundBurnedExportRuntimeError.insufficientStorage(
                requiredBytes: byteCount,
                availableBytes: available
            )
        }
        AutomationLogger.shared.log("background_burned_export_storage_check_passed", fields: fields)
    }

    private nonisolated func materializeBackgroundBurnedExportAsset(
        _ asset: AVAsset,
        named displayName: String,
        in directory: URL
    ) async throws -> URL {
        let baseName = URL(fileURLWithPath: displayName).deletingPathExtension().lastPathComponent
        let filename = (baseName.isEmpty ? "source" : baseName)
            + "-\(UUID().uuidString).mov"
        let outputURL = directory.appendingPathComponent(filename)
        guard let session = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetPassthrough
        ), session.supportedFileTypes.contains(.mov) else {
            throw BackgroundBurnedExportRuntimeError.missingInput
        }
        session.outputURL = outputURL
        session.outputFileType = .mov
        session.shouldOptimizeForNetworkUse = false
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                session.exportAsynchronously {
                    if session.status == .completed {
                        continuation.resume(returning: ())
                    } else if session.status == .cancelled || Task.isCancelled {
                        try? FileManager.default.removeItem(at: outputURL)
                        continuation.resume(throwing: CancellationError())
                    } else {
                        try? FileManager.default.removeItem(at: outputURL)
                        continuation.resume(
                            throwing: session.error ?? BackgroundBurnedExportRuntimeError.missingInput
                        )
                    }
                }
            }
        } onCancel: {
            session.cancelExport()
        }
        try Task.checkCancellation()
        return outputURL
    }
}

private struct StagedBackgroundBurnedExportMedia {
    let standaloneMedia: BackgroundBurnedExportMediaAsset?
    let mediaAssets: [BackgroundBurnedExportMediaAsset]
    let clips: [AISSProjectMappedClip]
}
