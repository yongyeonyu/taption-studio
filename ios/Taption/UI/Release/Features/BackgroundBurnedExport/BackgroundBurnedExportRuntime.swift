import AVFoundation
import Foundation
import TaptionCoreEngine
import TaptionVideoOutputKit

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
import TaptionAOMCodecs
import TaptionWebMCodecs
#endif

enum BackgroundBurnedExportRuntime {
    nonisolated static func run(
        job initialJob: BackgroundBurnedExportJob,
        store: BackgroundBurnedExportJobStore,
        report: @escaping @Sendable (BackgroundBurnedExportJob) async -> Void
    ) async throws -> BackgroundBurnedExportJob {
        try Task.checkCancellation()
        var job = initialJob
        let snapshot = job.snapshot
        guard snapshot.isValid() else {
            throw BackgroundBurnedExportRuntimeError.invalidSnapshot
        }
        let directory = try await store.jobDirectoryURL(for: snapshot.jobID)
        job = try await store.validateCompletedChunks(job).0
        guard let outputConfiguration = snapshot.outputConfiguration,
              let renderResourcesSnapshot = snapshot.renderResources,
              outputConfiguration.isValid(for: snapshot),
              job.completedChunks.allSatisfy({
                  $0.formatSignature == outputConfiguration.videoFormatSignature
              }),
              job.audioArtifact.map({
                  $0.formatSignature == outputConfiguration.audioFormatSignature
              }) ?? true,
              job.outputArtifact.map({
                  $0.formatSignature == outputConfiguration.videoFormatSignature
              }) ?? true else {
            throw BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        if let outputArtifact = job.outputArtifact,
           job.completedFrameCount == snapshot.totalFrameCount,
           job.audioStageComplete {
            _ = try await store.resolveArtifactURL(outputArtifact, jobID: snapshot.jobID)
            job.phase = .delivering
            job.inFlightRange = nil
            job.phaseProgress = 1
            try await store.save(job)
            await report(job)
            return job
        }
        let needsSourceInputs = job.completedFrameCount < snapshot.totalFrameCount
            || !job.audioStageComplete
            || (snapshot.loudnessNormalization?.enabled == true && job.loudnessCorrectionCount == 0)
        if needsSourceInputs {
            try await store.validateInputFiles(for: snapshot)
        }
        var renderResources = try SubtitleVideoExportRenderResources(
            snapshot: renderResourcesSnapshot,
            jobDirectory: directory
        )
        renderResources.decorData = snapshot.decorData
        renderResources.subtitleEmphasis = snapshot.subtitleEmphasis ?? .empty
        AutomationLogger.shared.log("background_burned_export_run_started", fields: [
            "job_id": .string(snapshot.jobID.uuidString),
            "run_generation": .string(job.executionGeneration.uuidString),
            "project_generation": .string(snapshot.projectGeneration),
            "resume_count": .int(job.resumeCount),
            "completed_frame_count": .int(job.completedFrameCount),
            "completed_chunk_count": .int(job.completedChunks.count),
            "total_frame_count": .int(snapshot.totalFrameCount),
            "fps_numerator": .int(Int(snapshot.frameRateNumerator)),
            "fps_denominator": .int(Int(snapshot.frameRateDenominator)),
            "video_format_signature": .string(outputConfiguration.videoFormatSignature),
            "audio_format_signature": .string(outputConfiguration.audioFormatSignature),
            "pinned_font_count": .int(renderResourcesSnapshot.fonts.count),
            "pinned_legacy_avatar_count": .int(renderResourcesSnapshot.legacyAvatars.count),
            "pinned_avatar_pack_count": .int(renderResourcesSnapshot.avatarPacks.count)
        ])
        let ranges = BackgroundBurnedExportChunkPlanner.ranges(
            totalFrameCount: snapshot.totalFrameCount,
            frameRateNumerator: snapshot.frameRateNumerator,
            frameRateDenominator: snapshot.frameRateDenominator
        )
        guard !ranges.isEmpty, job.completedChunks.count <= ranges.count else {
            throw BackgroundBurnedExportRuntimeError.invalidSnapshot
        }

        var cachedSource: BurnedSubtitleVideoExportSource?
        func resolveSource() async throws -> BurnedSubtitleVideoExportSource {
            if let cachedSource { return cachedSource }
            let resolved = try await makeSource(snapshot: snapshot, jobDirectory: directory)
            cachedSource = resolved
            return resolved
        }
        let outputFPS = snapshot.framesPerSecond
        for range in ranges.dropFirst(job.completedChunks.count) {
            let source = try await resolveSource()
            try Task.checkCancellation()
            job.phase = .renderingVideo
            job.inFlightRange = range
            job.phaseProgress = 0
            job.lastError = nil
            try await store.save(job)
            await report(job)

            let baseJob = job
            let progress: @Sendable (Double) async -> Void = { value in
                var update = baseJob
                update.phaseProgress = min(1, max(0, value))
                await report(update)
            }
            let renderStartedAt = ProcessInfo.processInfo.systemUptime
            let frameRange = BurnedSubtitleVideoFrameRange(
                startFrame: range.startFrame,
                endFrame: range.endFrame
            )
            let renderedURL: URL
            let renderedPlan: BurnedSubtitleVideoExportPlan
            let formatSignature: String
            var formatDiagnostics: [String: AutomationLogValue] = [:]

            if snapshot.outputFormat == .webmAV1 {
                #if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
                guard let profile = MediaCodecAV1OutputProfile(
                    rawValue: outputConfiguration.profileIdentifier
                ),
                outputConfiguration.av1PresetIdentifier.flatMap({
                    MediaCodecAV1OutputPreset(rawValue: $0)
                }) != nil else {
                    throw BackgroundBurnedExportRuntimeError.invalidSnapshot
                }
                let result = try await BurnedSubtitleVideoExportRenderer.prepareAndRenderAV1(
                    source: source,
                    subtitles: snapshot.subtitles,
                    settings: snapshot.styleSettings,
                    fallbackBaseName: snapshot.sourceDisplayName,
                    fps: outputFPS,
                    profile: profile,
                    canvasSettings: snapshot.canvasSettings,
                    presentationReferenceWidth: snapshot.presentationReferenceWidth,
                    frameRange: frameRange,
                    includeAudio: false,
                    outputConfiguration: outputConfiguration,
                    renderResources: renderResources,
                    reportProgress: progress
                )
                renderedURL = result.0
                renderedPlan = result.1
                guard result.2.readbackPacketCount == range.frameCount else {
                    throw BackgroundBurnedExportRuntimeError.outputValidationFailed
                }
                formatDiagnostics = [
                    "audio_codec": .string("none"),
                    "encoded_packet_count": .int(result.2.encodedPacketCount),
                    "readback_packet_count": .int(result.2.readbackPacketCount),
                    "encoding_backend": .string("libaom"),
                    "compositor_backend": .string("CoreImage.BGRA-to-I420")
                ]
                formatSignature = outputConfiguration.videoFormatSignature
                #else
                throw BackgroundBurnedExportRuntimeError.outputFormatUnavailable
                #endif
            } else {
                let result = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
                    source: source,
                    subtitles: snapshot.subtitles,
                    settings: snapshot.styleSettings,
                    outputFormat: snapshot.outputFormat,
                    fallbackBaseName: snapshot.sourceDisplayName,
                    fps: outputFPS,
                    canvasSettings: snapshot.canvasSettings,
                    presentationReferenceWidth: snapshot.presentationReferenceWidth,
                    frameRange: frameRange,
                    includeAudio: false,
                    outputConfiguration: outputConfiguration,
                    renderResources: renderResources,
                    reportProgress: progress
                )
                renderedURL = result.0
                renderedPlan = result.1
                formatSignature = outputConfiguration.videoFormatSignature
            }
            defer {
                try? FileManager.default.removeItem(at: renderedURL.appendingPathExtension("timing.json"))
                ContentViewModel.removeExportOutputAndScopedDirectory(at: renderedURL)
            }
            try Task.checkCancellation()
            if !renderedPlan.timingTraceJSON.isEmpty,
               let diagnosticsData = renderedPlan.timingTraceJSON.data(using: .utf8) {
                _ = try? await store.writeDiagnostics(
                    diagnosticsData,
                    jobID: snapshot.jobID,
                    filename: "render-\(range.startFrame)-\(job.executionGeneration.uuidString).json"
                )
            }
            if snapshot.outputFormat != .webmAV1 {
                try await validateRenderedVideoFrameCount(
                    at: renderedURL,
                    expectedCount: range.frameCount,
                    jobID: snapshot.jobID,
                    frameRange: range
                )
            }
            let pendingURL = directory
                .appendingPathComponent("render-pending-\(UUID().uuidString)")
                .appendingPathExtension(renderedURL.pathExtension)
            defer { try? FileManager.default.removeItem(at: pendingURL) }
            try FileManager.default.copyItem(at: renderedURL, to: pendingURL)
            let committed = try await store.commitChunk(
                temporaryURL: pendingURL,
                job: job,
                range: range,
                frameCount: range.frameCount,
                formatSignature: formatSignature
            )
            job = committed.0
            job.inFlightRange = nil
            job.phaseProgress = 0
            try await store.save(job)
            await report(job)
            await logRenderedOutput(
                job: job,
                plan: renderedPlan,
                outputURL: directory.appendingPathComponent(committed.1.relativePath),
                range: range,
                formatSignature: formatSignature,
                elapsedMilliseconds: max(0, (ProcessInfo.processInfo.systemUptime - renderStartedAt) * 1_000),
                formatDiagnostics: formatDiagnostics
            )
        }

        job.phase = .processingAudio
        job.inFlightRange = nil
        job.phaseProgress = job.audioStageComplete ? 1 : 0
        try await store.save(job)
        await report(job)
        if !job.audioStageComplete {
            let source = try await resolveSource()
            if job.snapshot.loudnessNormalization?.enabled == true,
               !job.loudnessAnalysisComplete {
                let duration = FrameTimeQuantizer.cmTime(for: snapshot.totalFrameCount, fps: outputFPS)
                if let measurement = try await BurnedSubtitleVideoExportRenderer.measureContinuousAudio(
                    source: source,
                    duration: duration,
                    outputConfiguration: outputConfiguration
                ) {
                    guard let settings = snapshot.loudnessNormalization,
                          let plan = StreamingLoudnessNormalizationPlan.make(
                            measurement: measurement,
                            targetLUFS: settings.targetLUFS,
                            maximumTruePeakDBTP: settings.maximumTruePeakDBTP
                          ) else {
                        throw BackgroundBurnedExportRuntimeError.outputValidationFailed
                    }
                    job.loudnessMeasurement = measurement
                    job.loudnessGainDB = plan.appliedGainDB
                }
                job.loudnessAnalysisComplete = true
                try await store.save(job)
                await report(job)
            }
            let gainDB = (job.loudnessGainDB ?? 0) + (job.correctiveGainDB ?? 0)
            AutomationLogger.shared.log("background_burned_audio_stage_started", fields: [
                "job_id": .string(snapshot.jobID.uuidString),
                "run_generation": .string(job.executionGeneration.uuidString),
                "format_signature": .string(outputConfiguration.audioFormatSignature),
                "expected_duration_seconds": .double(
                    FrameTimeQuantizer.seconds(
                        from: FrameTimeQuantizer.cmTime(for: snapshot.totalFrameCount, fps: outputFPS)
                    )
                ),
                "frame_count": .int(snapshot.totalFrameCount)
            ])
            let audioExtension = snapshot.outputFormat == .webmAV1 ? "opuspack" : "m4a"
            let pendingAudioURL = directory
                .appendingPathComponent("audio-pending-\(UUID().uuidString)")
                .appendingPathExtension(audioExtension)
            defer { try? FileManager.default.removeItem(at: pendingAudioURL) }
            let audioProgressBase = job
            let audioProgress: @Sendable (Double) async -> Void = { value in
                var update = audioProgressBase
                update.phaseProgress = min(1, max(0, value))
                await report(update)
            }
            let duration = FrameTimeQuantizer.cmTime(for: snapshot.totalFrameCount, fps: outputFPS)
            let hasAudio: Bool
            if snapshot.outputFormat == .webmAV1 {
                #if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
                hasAudio = try await BurnedSubtitleVideoExportRenderer.renderContinuousOpusAudio(
                    source: source,
                    duration: duration,
                    outputURL: pendingAudioURL,
                    outputConfiguration: outputConfiguration,
                    gainDB: gainDB,
                    reportProgress: audioProgress
                )
                #else
                throw BackgroundBurnedExportRuntimeError.outputFormatUnavailable
                #endif
            } else {
                hasAudio = try await BurnedSubtitleVideoExportRenderer.renderContinuousAACAudio(
                    source: source,
                    duration: duration,
                    outputURL: pendingAudioURL,
                    outputConfiguration: outputConfiguration,
                    gainDB: gainDB,
                    reportProgress: audioProgress
                )
            }
            try Task.checkCancellation()
            if hasAudio {
                let committed = try await store.commitArtifact(
                    temporaryURL: pendingAudioURL,
                    job: job,
                    kind: .audio,
                    formatSignature: outputConfiguration.audioFormatSignature
                )
                job = committed.0
                AutomationLogger.shared.log("background_burned_audio_artifact_committed", fields: [
                    "job_id": .string(snapshot.jobID.uuidString),
                    "run_generation": .string(job.executionGeneration.uuidString),
                    "format_signature": .string(committed.1.formatSignature),
                    "byte_count": .int(Int(committed.1.byteCount)),
                    "sample_rate": .int(outputConfiguration.audioSampleRate),
                    "channel_count": .int(outputConfiguration.audioChannelCount)
                ])
            } else {
                job = try await store.markAudioStageComplete(job)
                AutomationLogger.shared.log("background_burned_audio_stage_skipped", fields: [
                    "job_id": .string(snapshot.jobID.uuidString),
                    "run_generation": .string(job.executionGeneration.uuidString),
                    "reason": .string("source_has_no_audio_track")
                ])
            }
            job.phase = .processingAudio
            job.phaseProgress = 1
            try await store.save(job)
            await report(job)
        }

        if snapshot.loudnessNormalization?.enabled != true || job.loudnessCorrectionCount > 0 {
            let reclaimedBytes = (try? await store.reclaimStagedInputs(for: snapshot.jobID)) ?? 0
            AutomationLogger.shared.log("background_burned_export_storage_reclaimed", fields: [
                "job_id": .string(snapshot.jobID.uuidString),
                "stage": .string("before_assembly"),
                "reclaimed_bytes": .int(Int(reclaimedBytes)),
                "reclaimed_gb": .double(Double(reclaimedBytes) / 1_000_000_000)
            ])
        }

        job.phase = .assembling
        job.phaseProgress = 0
        try await store.save(job)
        await report(job)
        let outputExtension = outputFileExtension(for: snapshot.outputFormat)
        let pendingOutputURL = directory
            .appendingPathComponent("output-pending-\(UUID().uuidString)")
            .appendingPathExtension(outputExtension)
        defer { try? FileManager.default.removeItem(at: pendingOutputURL) }
        let assemblyProgressBase = job
        let assemblyProgress: @Sendable (Double) async -> Void = { value in
            var update = assemblyProgressBase
            update.phaseProgress = min(1, max(0, value))
            await report(update)
        }
        AutomationLogger.shared.log("background_burned_assembly_started", fields: [
            "job_id": .string(snapshot.jobID.uuidString),
            "run_generation": .string(job.executionGeneration.uuidString),
            "output_format": .string(snapshot.outputFormat.rawValue),
            "video_format_signature": .string(outputConfiguration.videoFormatSignature),
            "audio_format_signature": .string(outputConfiguration.audioFormatSignature),
            "chunk_count": .int(job.completedChunks.count),
            "expected_frame_count": .int(snapshot.totalFrameCount),
            "has_audio_artifact": .bool(job.audioArtifact != nil)
        ])
        guard job.completedChunks.count == ranges.count,
              job.completedChunks.allSatisfy({
                  $0.formatSignature == outputConfiguration.videoFormatSignature
              }) else {
            throw BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        let outputFormatSignature = outputConfiguration.videoFormatSignature
        var encodedAudioMeasurement: StreamingLoudnessMeasurement?
        if snapshot.outputFormat == .webmAV1 {
            #if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
            let request = try makeWebMAssemblyRequest(
                configuration: outputConfiguration,
                outputURL: pendingOutputURL
            )
            let segments = job.completedChunks.map { chunk in
                AV1WebMExportSegment(
                    url: directory.appendingPathComponent(chunk.relativePath),
                    startTimestampNanoseconds: Int64((FrameTimeQuantizer.time(for: chunk.range.startFrame, fps: outputFPS) * 1_000_000_000).rounded()),
                    frameCount: chunk.frameCount
                )
            }
            let audioURL: URL?
            if let audioArtifact = job.audioArtifact {
                audioURL = try await store.resolveArtifactURL(audioArtifact, jobID: snapshot.jobID)
            } else {
                audioURL = nil
            }
            let assembled = try AV1WebMExportCoordinator().assemble(
                request: request,
                segments: segments,
                opusPacketURL: audioURL,
                measureAudioLoudness: job.snapshot.loudnessNormalization?.enabled == true
            )
            guard assembled.outputURL == pendingOutputURL,
                  assembled.encodedPacketCount == snapshot.totalFrameCount,
                  assembled.readbackPacketCount == snapshot.totalFrameCount,
                  assembled.hasOpusTrack == (audioURL != nil) else {
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
            encodedAudioMeasurement = assembled.audioMeasurement
            AutomationLogger.shared.log("background_burned_webm_readback_complete", fields: [
                "job_id": .string(snapshot.jobID.uuidString),
                "run_generation": .string(job.executionGeneration.uuidString),
                "expected_frame_count": .int(snapshot.totalFrameCount),
                "encoded_packet_count": .int(assembled.encodedPacketCount),
                "readback_packet_count": .int(assembled.readbackPacketCount),
                "has_opus_track": .bool(assembled.hasOpusTrack),
                "bit_depth": .int(assembled.readback.bitDepth),
                "color_primaries": .int(assembled.readback.colorPrimaries),
                "transfer_characteristics": .int(assembled.readback.transferCharacteristics),
                "matrix_coefficients": .int(assembled.readback.matrixCoefficients),
                "color_range": .int(assembled.readback.colorRange)
            ])
            await assemblyProgress(1)
            #else
            throw BackgroundBurnedExportRuntimeError.outputFormatUnavailable
            #endif
        } else {
            let chunkInputs = job.completedChunks.map {
                (url: directory.appendingPathComponent($0.relativePath), range: $0.range)
            }
            let audioURL: URL?
            if let audioArtifact = job.audioArtifact {
                audioURL = try await store.resolveArtifactURL(audioArtifact, jobID: snapshot.jobID)
            } else {
                audioURL = nil
            }
            try await BurnedSubtitleVideoExportRenderer.assembleMP4OrMOV(
                chunks: chunkInputs,
                audioURL: audioURL,
                outputFormat: snapshot.outputFormat,
                fps: outputFPS,
                totalFrameCount: snapshot.totalFrameCount,
                outputURL: pendingOutputURL,
                reportProgress: assemblyProgress
            )
            try await validateRenderedVideoFrameCount(
                at: pendingOutputURL,
                expectedCount: snapshot.totalFrameCount,
                jobID: snapshot.jobID
            )
            if job.snapshot.loudnessNormalization?.enabled == true, job.audioArtifact != nil {
                encodedAudioMeasurement = try await BurnedSubtitleVideoExportRenderer.measureEncodedAACAudio(
                    at: pendingOutputURL,
                    outputConfiguration: outputConfiguration
                )
            }
        }
        if job.snapshot.loudnessNormalization?.enabled == true,
           job.audioArtifact != nil,
           job.loudnessMeasurement != nil {
            guard let encodedAudioMeasurement, encodedAudioMeasurement.isValid else {
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
            job.encodedLoudnessMeasurement = encodedAudioMeasurement
            try await store.save(job)
            let safeMeasuredPeakDBTP = -1
                - StreamingLoudnessNormalizationPlan.truePeakSafetyReserveDB
            if encodedAudioMeasurement.truePeakDBTP > safeMeasuredPeakDBTP {
                guard job.loudnessCorrectionCount == 0 else {
                    throw BackgroundBurnedExportRuntimeError.outputValidationFailed
                }
                let correctionGain = safeMeasuredPeakDBTP
                    - encodedAudioMeasurement.truePeakDBTP - 0.15
                let corrected = try await store.beginLoudnessCorrection(job, correctionGainDB: correctionGain)
                await report(corrected)
                return try await run(job: corrected, store: store, report: report)
            }
        }
        try Task.checkCancellation()
        let committedOutput = try await store.commitArtifact(
            temporaryURL: pendingOutputURL,
            job: job,
            kind: .output,
            formatSignature: outputFormatSignature
        )
        job = committedOutput.0
        job.phase = .delivering
        job.inFlightRange = nil
        job.phaseProgress = 1
        try await store.save(job)
        let reclaimedAfterCommit = (try? await store.reclaimIntermediateStorageAfterOutputCommit(
            for: snapshot.jobID
        )) ?? 0
        AutomationLogger.shared.log("background_burned_export_storage_reclaimed", fields: [
            "job_id": .string(snapshot.jobID.uuidString),
            "stage": .string("after_output_commit"),
            "reclaimed_bytes": .int(Int(reclaimedAfterCommit)),
            "reclaimed_gb": .double(Double(reclaimedAfterCommit) / 1_000_000_000)
        ])
        AutomationLogger.shared.log("background_burned_output_artifact_committed", fields: [
            "job_id": .string(snapshot.jobID.uuidString),
            "run_generation": .string(job.executionGeneration.uuidString),
            "output_format": .string(snapshot.outputFormat.rawValue),
            "format_signature": .string(committedOutput.1.formatSignature),
            "byte_count": .int(Int(committedOutput.1.byteCount)),
            "frame_count": .int(snapshot.totalFrameCount),
            "chunk_count": .int(job.completedChunks.count)
        ])
        await report(job)
        return job
    }

    nonisolated static func cachedURLAssets(
        for snapshot: BackgroundBurnedExportSnapshot,
        jobDirectory: URL
    ) throws -> (qualityAssets: [AVURLAsset], assetsByCanonicalURL: [URL: AVURLAsset]) {
        var assetsByCanonicalURL: [URL: AVURLAsset] = [:]
        var qualityAssets: [AVURLAsset] = []
        qualityAssets.reserveCapacity(snapshot.mediaAssets.count)
        for media in snapshot.mediaAssets {
            let mediaURL = media.fileURL(in: jobDirectory)
            let canonicalURL = mediaURL.standardizedFileURL.resolvingSymlinksInPath()
            if let existing = assetsByCanonicalURL[canonicalURL] {
                qualityAssets.append(existing)
            } else {
                let asset = AVURLAsset(url: mediaURL)
                assetsByCanonicalURL[canonicalURL] = asset
                qualityAssets.append(asset)
            }
        }
        for clip in snapshot.clips {
            guard let sourceURL = clip.sourceURL,
                  sourceURL.isFileURL,
                  FileManager.default.fileExists(atPath: sourceURL.path) else {
                throw BackgroundBurnedExportRuntimeError.missingInput
            }
            let canonicalURL = sourceURL.standardizedFileURL.resolvingSymlinksInPath()
            if assetsByCanonicalURL[canonicalURL] == nil {
                assetsByCanonicalURL[canonicalURL] = AVURLAsset(url: sourceURL)
            }
        }
        return (qualityAssets, assetsByCanonicalURL)
    }

    nonisolated static func makeSource(
        snapshot: BackgroundBurnedExportSnapshot,
        jobDirectory: URL
    ) async throws -> BurnedSubtitleVideoExportSource {
        if snapshot.clips.isEmpty {
            guard let media = snapshot.standaloneMedia else {
                throw BackgroundBurnedExportRuntimeError.missingInput
            }
            let url = media.fileURL(in: jobDirectory)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw BackgroundBurnedExportRuntimeError.missingInput
            }
            return .fileURL(url)
        }

        let (qualityAssets, assetsByCanonicalURL) = try cachedURLAssets(
            for: snapshot,
            jobDirectory: jobDirectory
        )
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: snapshot.clips,
            fillerClips: snapshot.fillerClips,
            transitions: snapshot.transitions,
            transitionDetails: snapshot.transitionDetails,
            assetForClip: { clip in
                guard let sourceURL = clip.sourceURL,
                      sourceURL.isFileURL,
                      let asset = assetsByCanonicalURL[
                        sourceURL.standardizedFileURL.resolvingSymlinksInPath()
                      ] else {
                    throw BackgroundBurnedExportRuntimeError.missingInput
                }
                return asset
            },
            timelineFPS: snapshot.framesPerSecond,
            minimumTimelineFrames: snapshot.minimumTimelineFrames
        )
        return .runtimeAsset(
            BurnedSubtitleVideoExportRuntimeAsset(
                sourceID: "background-burned-export:\(snapshot.jobID.uuidString)",
                displayName: snapshot.sourceDisplayName,
                asset: product.composition,
                videoComposition: product.videoComposition,
                audioMix: product.audioMix,
                qualitySourceAssets: qualityAssets
            )
        )
    }

    private nonisolated static func outputFileExtension(
        for format: EditorInterfaceSettings.VideoExportFormat
    ) -> String {
        switch format {
        case .mp4: "mp4"
        case .mov: "mov"
        case .webmAV1: "webm"
        }
    }

#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)
    private nonisolated static func makeWebMAssemblyRequest(
        configuration: BackgroundBurnedExportOutputConfiguration,
        outputURL: URL
    ) throws -> AV1WebMExportRequest {
        guard configuration.outputFormat == .webmAV1,
              let profile = MediaCodecAV1OutputProfile(rawValue: configuration.profileIdentifier),
              let presetIdentifier = configuration.av1PresetIdentifier,
              let preset = MediaCodecAV1OutputPreset(rawValue: presetIdentifier),
              let colorValues = configuration.av1ColorMetadata,
              colorValues.count == 4,
              configuration.av1RateControlIdentifier == "bitrate",
              configuration.audioCodecIdentifier == "opus",
              configuration.audioSampleRate == 48_000,
              configuration.audioBitRate == nil,
              configuration.renderWidth <= Int(Int32.max),
              configuration.renderHeight <= Int(Int32.max),
              configuration.renderWidth.isMultiple(of: 2),
              configuration.renderHeight.isMultiple(of: 2),
              configuration.videoAverageBitRate > 0 else {
            throw BackgroundBurnedExportRuntimeError.invalidSnapshot
        }
        let durationNanoseconds = max(
            1,
            Int64((Double(configuration.frameRateDenominator) * 1_000_000_000
                / Double(configuration.frameRateNumerator)).rounded())
        )
        return AV1WebMExportRequest(
            outputURL: outputURL,
            width: Int32(configuration.renderWidth),
            height: Int32(configuration.renderHeight),
            defaultVideoDurationNanoseconds: durationNanoseconds,
            av1Request: MediaCodecAV1OutputRequest(
                preset: preset,
                profile: profile,
                rateControl: .bitrate(bitsPerSecond: configuration.videoAverageBitRate),
                requestsAlpha: false
            ),
            colorMetadata: MediaCodecAV1ColorMetadata(
                primaries: colorValues[0],
                transferCharacteristics: colorValues[1],
                matrixCoefficients: colorValues[2],
                colorRange: colorValues[3]
            )
        )
    }
#endif

    private nonisolated static func validateRenderedVideoFrameCount(
        at url: URL,
        expectedCount: Int,
        jobID: UUID,
        frameRange: BackgroundBurnedExportFrameRange? = nil
    ) async throws {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.load(.tracks)
        guard let track = tracks.first(where: { $0.mediaType == .video }) else {
            throw BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else {
            throw BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        reader.add(output)
        guard reader.startReading() else {
            throw BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
        var frameCount = 0
        while let sample = output.copyNextSampleBuffer() {
            frameCount += CMSampleBufferGetNumSamples(sample)
            if frameCount > expectedCount {
                logRenderedFrameCountMismatch(
                    jobID: jobID,
                    frameRange: frameRange,
                    expectedCount: expectedCount,
                    actualCount: frameCount,
                    readerStatus: reader.status
                )
                reader.cancelReading()
                throw BackgroundBurnedExportRuntimeError.outputValidationFailed
            }
        }
        guard reader.status == .completed, frameCount == expectedCount else {
            logRenderedFrameCountMismatch(
                jobID: jobID,
                frameRange: frameRange,
                expectedCount: expectedCount,
                actualCount: frameCount,
                readerStatus: reader.status
            )
            throw BackgroundBurnedExportRuntimeError.outputValidationFailed
        }
    }

    private nonisolated static func logRenderedFrameCountMismatch(
        jobID: UUID,
        frameRange: BackgroundBurnedExportFrameRange?,
        expectedCount: Int,
        actualCount: Int,
        readerStatus: AVAssetReader.Status
    ) {
        var fields: [String: AutomationLogValue] = [
            "job_id": .string(jobID.uuidString),
            "expected_frame_count": .int(expectedCount),
            "actual_frame_count": .int(actualCount),
            "reader_status": .int(readerStatus.rawValue)
        ]
        if let frameRange {
            fields["frame_range"] = .string("\(frameRange.startFrame)-\(frameRange.endFrame)")
        }
        AutomationLogger.shared.log("background_burned_frame_count_validation_failed", fields: fields)
    }

    private nonisolated static func logRenderedOutput(
        job: BackgroundBurnedExportJob,
        plan: BurnedSubtitleVideoExportPlan,
        outputURL: URL,
        range: BackgroundBurnedExportFrameRange,
        formatSignature: String,
        elapsedMilliseconds: Double,
        formatDiagnostics: [String: AutomationLogValue]
    ) async {
        let byteCount = ((try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size])
            as? NSNumber)?.int64Value ?? 0
        let outputAudioStart = await ContentViewModel.outputAudioStartOffsetSeconds(from: outputURL)
        let (outputTimescale, outputFrameInterval) =
            await ContentViewModel.outputVideoTimescaleAndInterval(from: outputURL)
        let endGap = ContentViewModel.avEndGapSeconds(
            videoEnd: plan.videoLastContentEndSeconds,
            audioEnd: plan.audioLastContentEndSeconds
        )
        let rate = FrameTimeQuantizer.rate(for: plan.fps)
        let timingTraceExportID: String = {
            guard let data = plan.timingTraceJSON.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return "unavailable"
            }
            return object["exportID"] as? String ?? "unavailable"
        }()
        var fields: [String: AutomationLogValue] = [
            "status": .string("ok"),
            "job_id": .string(job.snapshot.jobID.uuidString),
            "run_generation": .string(job.executionGeneration.uuidString),
            "timing_trace_export_id": .string(timingTraceExportID),
            "project_generation": .string(job.snapshot.projectGeneration),
            "frame_range": .string("\(range.startFrame)-\(range.endFrame)"),
            "chunk_start_seconds": .double(FrameTimeQuantizer.time(for: range.startFrame, fps: plan.fps)),
            "chunk_end_seconds": .double(FrameTimeQuantizer.time(for: range.endFrame, fps: plan.fps)),
            "rendered_file_kind": .string("video_chunk_without_audio"),
            "checkpoint_count": .int(job.completedChunks.count),
            "format_signature": .string(formatSignature),
            "output_format": .string(plan.outputFormat.rawValue),
            "output_filename": .string(plan.outputFilename),
            "render_width": .int(plan.renderWidth),
            "render_height": .int(plan.renderHeight),
            "fps_numerator": .int(Int(rate.numerator)),
            "fps_denominator": .int(Int(rate.denominator)),
            "presentation_reference_width": .double(job.snapshot.presentationReferenceWidth),
            "source_codec": .string(plan.sourceCodec ?? "unknown"),
            "source_bitrate": .int(plan.sourceBitrate ?? 0),
            "source_color_primaries": .string(plan.sourceColorPrimaries ?? "unknown"),
            "source_transfer_function": .string(plan.sourceTransferFunction ?? "unknown"),
            "output_codec": .string(plan.outputCodec.rawValue),
            "output_profile_level": .string(plan.outputProfileLevel),
            "output_bit_depth": .int(plan.outputBitDepth),
            "output_color_space": .string(plan.outputColorSpace.rawValue),
            "output_average_bitrate": .int(plan.outputAverageBitRate),
            "highest_fidelity_source_index": .int(plan.highestFidelitySourceIndex),
            "inspected_source_count": .int(plan.inspectedSourceCount),
            "source_audio_track_count": .int(plan.sourceAudioTrackCount),
            "source_audio_preservation_policy": .string(plan.sourceAudioPreservationPolicy),
            "device_tier": .string(plan.deviceTier),
            "preset_candidates": .string(plan.presetCandidates.joined(separator: "|")),
            "encoding_backend": .string(plan.encodingBackend),
            "hardware_encoder_used": .bool(plan.hardwareEncoderUsed),
            "effective_encoder_id": .string(plan.effectiveEncoderID ?? "unknown"),
            "encoder_performance_mode": .string(plan.encoderPerformanceMode.rawValue),
            "prioritize_encoding_speed_over_quality_requested": .bool(
                plan.encoderPerformanceMode.prioritizesEncodingSpeedOverQuality
            ),
            "prioritize_encoding_speed_over_quality_applied": .bool(
                plan.prioritizeEncodingSpeedOverQualityApplied
            ),
            "compositor_backend": .string(plan.compositorBackend),
            "stage_timings_ms": .string(jsonString(plan.stageTimingsMilliseconds)),
            "progress_milestones_ms": .string(jsonString(plan.progressMilestonesMilliseconds)),
            "video_first_pts_seconds": .double(plan.videoFirstPTSSeconds ?? -1),
            "video_last_pts_seconds": .double(plan.videoLastPTSSeconds ?? -1),
            "audio_first_pts_seconds": .double(plan.audioFirstPTSSeconds ?? -1),
            "audio_last_pts_seconds": .double(plan.audioLastPTSSeconds ?? -1),
            "video_last_content_end_seconds": .double(plan.videoLastContentEndSeconds ?? -1),
            "audio_last_content_end_seconds": .double(plan.audioLastContentEndSeconds ?? -1),
            "reader_av_end_timestamp_delta_seconds": .double(endGap),
            "reader_av_start_timestamp_delta_seconds": .double(
                ContentViewModel.avStartOffsetSeconds(
                    videoFirst: plan.videoFirstPTSSeconds,
                    audioFirst: plan.audioFirstPTSSeconds
                )
            ),
            "reader_timestamps_prove_content_sync": .bool(false),
            "audio_route": .string(plan.audioRoute),
            "audio_segment_count": .int(plan.audioSegmentCount),
            "audio_non_unit_scale_segment_count": .int(plan.audioNonUnitScaleSegmentCount),
            "audio_max_scale_deviation": .double(plan.audioMaxScaleDeviation),
            "audio_worst_slip_seconds": .double(plan.audioWorstSlipSeconds),
            "audio_reader_sample_rate": .double(plan.audioReaderSampleRate),
            "output_audio_track_start_delta_seconds": .double(outputAudioStart),
            "output_video_timescale": .int(outputTimescale),
            "output_early_frame_interval_ms": .double(outputFrameInterval * 1_000),
            "render_elapsed_ms": .double(elapsedMilliseconds),
            "output_bytes": .int(Int(byteCount))
        ]
        fields.merge(formatDiagnostics) { _, new in new }
        AutomationLogger.shared.log("video_with_subtitles_export_rendered", fields: fields)
        AutomationLogger.shared.log(
            "background_burned_export_render_committed",
            fields: [
                "job_id": .string(job.snapshot.jobID.uuidString),
                "run_generation": .string(job.executionGeneration.uuidString),
                "frame_range": .string("\(range.startFrame)-\(range.endFrame)"),
                "checkpoint_count": .int(job.completedChunks.count),
                "format_signature": .string(formatSignature),
                "status": .string("ok")
            ]
        )
    }

    private nonisolated static func jsonString(_ values: [String: Double]) -> String {
        values.keys.sorted().compactMap { key in
            guard let value = values[key] else { return nil }
            return "\(key)=\(String(format: "%.2f", value))"
        }.joined(separator: ",")
    }
}

enum BackgroundBurnedExportRuntimeError: LocalizedError, Equatable {
    case invalidSnapshot
    case missingInput
    case outputFormatUnavailable
    case outputValidationFailed
    case insufficientStorage(requiredBytes: Int64? = nil, availableBytes: Int64? = nil)

    nonisolated static func formattedByteCount(_ byteCount: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: max(0, byteCount))
    }

    var errorDescription: String? {
        switch self {
        case .invalidSnapshot:
            AppUIStrings.backgroundBurnedExportInvalidSnapshotMessage
        case .missingInput:
            AppUIStrings.backgroundBurnedExportMissingMediaMessage
        case .outputFormatUnavailable:
            AppUIStrings.backgroundBurnedExportFormatUnavailableMessage
        case .outputValidationFailed:
            AppUIStrings.backgroundBurnedExportOutputValidationFailedMessage
        case .insufficientStorage(let requiredBytes, let availableBytes):
            if let requiredBytes, let availableBytes {
                AppUIStrings.backgroundBurnedExportInsufficientStorageMessage(
                    required: Self.formattedByteCount(requiredBytes),
                    available: Self.formattedByteCount(availableBytes)
                )
            } else {
                BatchCaptionQueueStrings.diskFull
            }
        }
    }
}
