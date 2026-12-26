import Foundation
import TaptionSpeechRuntimeKit

/// Input metadata only: never include the private path or recognition text.
nonisolated enum NLESourceSubtitleMediaDiagnostics {
    static func errorFields(for error: Error) -> [String: AutomationLogValue] {
        if let extractionError = error as? WhisperRecognitionAudioExtractionError,
           case .exportFailed(let failure) = extractionError {
            return [
                "failure_stage": .string(failure.stage.rawValue),
                "extraction_route": .string(failure.route.rawValue),
                "extraction_attempt": .int(failure.attemptCount),
                "error_domain": .string(failure.errorDomain ?? "none"),
                "error_code": .int(failure.errorCode ?? 0),
                "underlying_error_domain": .string(failure.underlyingErrorDomain ?? "none"),
                "underlying_error_code": .int(failure.underlyingErrorCode ?? 0)
            ]
        }
        let failure = error as NSError
        return ["error_domain": .string(failure.domain), "error_code": .int(failure.code)]
    }

    static func fields(for url: URL) -> [String: AutomationLogValue] {
        let attributes = url.isFileURL
            ? try? FileManager.default.attributesOfItem(atPath: url.path) : nil
        let knownExtensions: Set<String> = ["mov", "mp4", "m4v", "m4a", "caf", "wav", "aiff", "mp3"]
        let fileExtension = url.pathExtension.lowercased()
        return [
            "input_url_digest": .string(AISSProjectSourceSubtitleAssetStore.digest(url.standardizedFileURL.absoluteString)),
            "input_is_file_url": .bool(url.isFileURL),
            "input_exists": .bool(url.isFileURL && FileManager.default.fileExists(atPath: url.path)),
            "input_readable": .bool(url.isFileURL && FileManager.default.isReadableFile(atPath: url.path)),
            "input_size_bytes": .int((attributes?[.size] as? NSNumber)?.intValue ?? -1),
            "input_container": .string(knownExtensions.contains(fileExtension) ? fileExtension : "other")
        ]
    }
}

/// WhisperKit-backed adapter for the source-caption recognition scheduler:
/// recognizes ONE source frame range through the existing partial
/// re-recognition engine (`WhisperKitRecognitionRuntime.reRecognizeRange`) and
/// quantizes the rows back onto the SOURCE frame grid.
nonisolated struct NLESourceSubtitleWhisperRangeRecognizer: NLESourceSubtitleRangeRecognizing {
    let runtime: WhisperKitRecognitionRuntime
    let mediaURLBySourceKey: [String: URL]
    let modelFolder: URL
    let scratchDirectory: URL
    let localeIdentifier: String
    var inputMetadataBySourceKey: [String: [String: AutomationLogValue]] = [:]
    var diagnosticLog: (@Sendable (String, [String: AutomationLogValue]) async -> Void)? = nil

    enum RecognizerError: Error {
        case mediaUnavailable(sourceKey: String)
    }

    func recognizeEntries(
        sourceKey: String,
        sourceFPS: Double,
        frameRange: Range<Int>
    ) async throws -> [NLESourceSubtitleEntry] {
        guard let mediaURL = mediaURLBySourceKey[sourceKey] else {
            throw RecognizerError.mediaUnavailable(sourceKey: sourceKey)
        }
        let fps = FrameClockSync.normalizeFPS(sourceFPS)
        let start = FrameClockSync.time(for: frameRange.lowerBound, fps: fps)
        let end = FrameClockSync.time(for: frameRange.upperBound, fps: fps)
        guard end > start else { return [] }
        var inputFields = NLESourceSubtitleMediaDiagnostics.fields(for: mediaURL)
        inputFields.merge(inputMetadataBySourceKey[sourceKey] ?? [:]) { _, new in new }
        inputFields.merge([
            "source_digest": .string(AISSProjectSourceSubtitleAssetStore.digest(sourceKey)),
            "source_fps": .double(fps),
            "chunk_start_frame": .int(frameRange.lowerBound),
            "chunk_end_frame": .int(frameRange.upperBound),
            "range_start_sec": .double(start),
            "range_end_sec": .double(end),
            "input_origin": .string("source_file_url"),
            "status": .string("started")
        ]) { _, new in new }
        await diagnosticLog?("source_subtitle_recognition_input", inputFields)
        let rows: [WhisperRecognitionDraftRow]
        do {
            rows = try await runtime.reRecognizeRange(
                sourceAudioURL: mediaURL,
                modelFolder: modelFolder,
                scratchDirectory: scratchDirectory,
                range: start...end,
                localeIdentifier: localeIdentifier
            )
        } catch {
            inputFields.merge(NLESourceSubtitleMediaDiagnostics.errorFields(for: error)) { _, new in new }
            inputFields["status"] = .string(error is CancellationError ? "cancelled" : "failed")
            await diagnosticLog?("source_subtitle_recognition_input_failed", inputFields)
            throw error
        }
        return rows.compactMap { row in
            guard !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            let startFrame = FrameClockSync.frame(for: row.start, fps: fps)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: row.end, fps: fps))
            return NLESourceSubtitleEntry(
                id: row.id,
                startFrame: startFrame,
                endFrame: endFrame,
                text: row.text,
                origin: .automaticRecognition,
                recognitionSource: ContentViewModel.whisperProgressiveRecognitionSourceLabel
            )
        }
    }
}

/// Phase-2 wiring of the source-domain subtitle structure: session gating,
/// project-open hydration, save-path persistence, ingest (imported file +
/// automatic recognition) and the background recognition scheduler.
///
/// Every entry point here is gated on `projectSourceSubtitleStructureEnabled`,
/// which only a NEW project session or a bundle carrying
/// `AISSProjectSourceSubtitleStructureMarker` can turn on. A legacy project
/// therefore takes zero new branches through this file.
extension ContentViewModel {
    // MARK: - Session gate

    /// Turns the structure on for a newly created project session (importing a
    /// user subtitle file, closing subtitles for regeneration, or minting a new
    /// project bundle on first save).
    func markSourceSubtitleStructureForNewProjectSession(reason: String) {
        guard !projectSourceSubtitleStructureEnabled else { return }
        projectSourceSubtitleStructureEnabled = true
        logAutomation(
            "source_subtitle_structure_session_started",
            fields: [
                "reason": .string(reason),
                "status": .string("enabled")
            ]
        )
    }

    /// Tears the caption session down: cancels any background recognition,
    /// clears the resident store and closes the gate. Called on editor exit and
    /// synchronously at the front of every project-open applicator, so one
    /// session's captions can never leak into the next.
    func cancelSourceSubtitleRecognition() {
        sourceSubtitleRecognitionRequestID = nil
        sourceSubtitleRecognitionTask?.cancel()
        sourceSubtitleRecognitionTask = nil
    }

    func resetSourceSubtitleDomainSession(reason: String) {
        cancelSourceSubtitleRecognition()
        clearSourceSubtitleProjectionState()
        let hadResidentState = !nleSourceSubtitleStore.domains.isEmpty
            || !nleSourceSubtitleStore.overlays.isEmpty
        guard projectSourceSubtitleStructureEnabled || hadResidentState else { return }
        nleSourceSubtitleStore.removeAll()
        projectSourceSubtitleStructureEnabled = false
        logAutomation(
            "source_subtitle_structure_session_reset",
            fields: [
                "reason": .string(reason),
                "had_resident_state": .bool(hadResidentState),
                "status": .string("cleared")
            ]
        )
    }

    /// Project open: resets the session synchronously, then adopts the
    /// structure iff the bundle carries the explicit marker — in which case the
    /// persisted domain + overlay assets are hydrated in the background,
    /// exactly beside the waveform full-source restore.
    func adoptSourceSubtitleStructureFromProjectMarker(projectURL: URL) {
        resetSourceSubtitleDomainSession(reason: "project_open")
        Task { [weak self] in
            let enabled = await Task.detached(priority: .utility) {
                AISSProjectSourceSubtitleStructureMarker.isEnabled(projectURL: projectURL)
            }.value
            guard let self else { return }
            guard self.loadedAISSProjectURL?.standardizedFileURL
                == projectURL.standardizedFileURL else {
                return
            }
            self.logAutomation(
                "project_source_subtitle_structure_detected",
                fields: [
                    "project": .string(projectURL.lastPathComponent),
                    "enabled": .bool(enabled),
                    "status": .string(enabled ? "source_structure" : "legacy_pipeline")
                ]
            )
            guard enabled else { return }
            self.projectSourceSubtitleStructureEnabled = true
            await self.restoreProjectBundledSourceSubtitlesIfAvailable(projectURL: projectURL)
        }
    }

    // MARK: - Project open: hydration

    /// Hydrates every persisted source-caption domain + overlay the current
    /// timeline references into the resident store. Restore I/O and validation
    /// run detached; installation happens back on the main actor with the
    /// loaded project re-checked, mirroring the waveform peak hydration.
    func restoreProjectBundledSourceSubtitlesIfAvailable(projectURL: URL) async {
        guard projectSourceSubtitleStructureEnabled else { return }
        var keys = Set(nleWaveformSourceKeyByClipID(for: nleTimelineClips).values)
        if keys.isEmpty, let selectedKey = nleWaveformSourceKeyForSelectedVideo() {
            keys = [selectedKey]
        }
        guard !keys.isEmpty else {
            logAutomation(
                "project_source_subtitle_asset_restore_skipped",
                fields: [
                    "project": .string(projectURL.lastPathComponent),
                    "reason": .string("source_identity_missing"),
                    "status": .string("skipped")
                ]
            )
            return
        }
        let projectPath = projectURL.path
        for requestedKey in keys.sorted() {
            let outcome = await Task.detached(priority: .utility) {
                let key = AISSProjectSourceSubtitleAssetStore.restorationSourceKey(
                    projectURL: projectURL, requested: requestedKey
                )
                return (
                    sourceKey: key,
                    domain: AISSProjectSourceSubtitleAssetStore.restoreDomain(
                        projectURL: projectURL,
                        sourceKey: key
                    ),
                    overlay: AISSProjectSourceSubtitleAssetStore.restoreOverlay(
                        projectURL: projectURL,
                        sourceKey: key
                    )
                )
            }.value
            guard loadedAISSProjectURL?.standardizedFileURL
                == projectURL.standardizedFileURL,
                projectSourceSubtitleStructureEnabled else {
                return
            }
            let key = outcome.sourceKey
            var installedDomain = false
            var installedOverlay = false
            switch outcome.domain {
            case .restored(let domain):
                let promotion = nleSourceSubtitleStore.promote(domain, for: key)
                nleSourceSubtitleStore.markDomainPersisted(
                    projectPath: projectPath,
                    sourceKey: key
                )
                installedDomain = true
                logAutomation(
                    "project_source_subtitle_asset_restored",
                    fields: [
                        "project": .string(projectURL.lastPathComponent),
                        "role": .string("domain"),
                        "source_digest": .string(
                            AISSProjectSourceSubtitleAssetStore.digest(key)
                        ),
                        "entry_count": .int(domain.entries.count),
                        "recognized_frame_count": .int(domain.recognizedFrameCount),
                        "media_frame_count": .int(domain.mediaFrameCount),
                        "fully_recognized": .bool(domain.isFullyRecognized),
                        "promotion": .string(promotion.label),
                        "status": .string("ok")
                    ]
                )
            case .miss(let reason):
                if reason != "manifest_missing" {
                    logAutomation(
                        "project_source_subtitle_asset_fallback",
                        fields: [
                            "project": .string(projectURL.lastPathComponent),
                            "role": .string("domain"),
                            "source_digest": .string(
                                AISSProjectSourceSubtitleAssetStore.digest(key)
                            ),
                            "reason": .string(reason),
                            "status": .string("empty_domain")
                        ]
                    )
                }
            }
            switch outcome.overlay {
            case .restored(let overlay):
                nleSourceSubtitleStore.setOverlay(overlay, for: key)
                nleSourceSubtitleStore.markOverlayPersisted(
                    projectPath: projectPath,
                    sourceKey: key
                )
                installedOverlay = true
                logAutomation(
                    "project_source_subtitle_asset_restored",
                    fields: [
                        "project": .string(projectURL.lastPathComponent),
                        "role": .string("overlay"),
                        "source_digest": .string(
                            AISSProjectSourceSubtitleAssetStore.digest(key)
                        ),
                        "revision_count": .int(overlay.revisions.count),
                        "insertion_count": .int(overlay.insertions.count),
                        "status": .string("ok")
                    ]
                )
            case .miss(let reason):
                if reason != "manifest_missing" {
                    logAutomation(
                        "project_source_subtitle_asset_fallback",
                        fields: [
                            "project": .string(projectURL.lastPathComponent),
                            "role": .string("overlay"),
                            "source_digest": .string(
                                AISSProjectSourceSubtitleAssetStore.digest(key)
                            ),
                            "reason": .string(reason),
                            "status": .string("empty_overlay")
                        ]
                    )
                }
            }
            // 2단계B display seam: whatever hydrated for this source becomes
            // visible immediately through the single re-projection entry point.
            if installedDomain || installedOverlay {
                reprojectSourceSubtitles(reason: "project_open_hydration")
            }
        }
    }

    // MARK: - Save path: marker + assets

    /// Save-path persistence for the structure. Writes the marker (idempotent,
    /// atomic) and every resident domain/overlay not yet persisted at its
    /// current content into the project working set, and WAITS for the writes:
    /// the package publishes the working set as blobs of the very generation
    /// this save creates, so a background write that lands later would belong to
    /// the next generation. Each asset commit inside the store is temp-staged
    /// with readback and lands payload FIRST, manifest LAST. Persisted-pair marks
    /// are set only AFTER a successful save, so a failed write is simply retried
    /// by the next save.
    func persistSourceSubtitleStructureAssetsAndWait(projectURL: URL) async {
        guard projectSourceSubtitleStructureEnabled else { return }
        let projectPath = projectURL.path
        let projectName = projectURL.lastPathComponent
        let markerSaved = await Task.detached(priority: .utility) {
            AISSProjectSourceSubtitleStructureMarker.writeEnabled(projectURL: projectURL)
        }.value
        logAutomation(
            "project_source_subtitle_structure_marker_saved",
            fields: [
                "saved": .bool(markerSaved),
                "project": .string(projectName),
                "status": .string(markerSaved ? "ok" : "write_failed")
            ]
        )
        for (key, domain) in nleSourceSubtitleStore.domains
        where !nleSourceSubtitleStore.isDomainPersisted(
            projectPath: projectPath,
            sourceKey: key
        ) {
            let saved = await Task.detached(priority: .utility) {
                AISSProjectSourceSubtitleAssetStore.save(
                    domain: domain,
                    sourceKey: key,
                    projectURL: projectURL
                )
            }.value
            if saved, nleSourceSubtitleStore.domain(for: key) == domain {
                nleSourceSubtitleStore.markDomainPersisted(projectPath: projectPath, sourceKey: key)
            }
            logAutomation(
                "project_source_subtitle_asset_saved",
                fields: [
                    "saved": .bool(saved),
                    "project": .string(projectName),
                    "role": .string("domain"),
                    "source_digest": .string(AISSProjectSourceSubtitleAssetStore.digest(key)),
                    "entry_count": .int(domain.entries.count),
                    "status": .string(saved ? "ok" : "encode_or_write_failed")
                ]
            )
        }
        for (key, overlay) in nleSourceSubtitleStore.overlays
        where !nleSourceSubtitleStore.isOverlayPersisted(
            projectPath: projectPath,
            sourceKey: key
        ) {
            let task = nleSourceSubtitleStore.persistOverlay(
                overlay,
                projectPath: projectPath,
                sourceKey: key
            ) {
                await Task.detached(priority: .utility) {
                    // An overlay the user emptied (every revision reverted) must
                    // OVERWRITE its previously persisted asset — skipping it would
                    // resurrect the cleared edits on reopen. An overlay that is
                    // empty AND has no asset on disk is already in sync and only
                    // needs its bookkeeping mark.
                    if overlay.isEmpty,
                       !FileManager.default.fileExists(
                           atPath: AISSProjectSourceSubtitleAssetStore.overlayManifestURL(
                               projectURL: projectURL,
                               sourceKey: key
                           ).path
                       ) {
                        return true
                    }
                    return AISSProjectSourceSubtitleAssetStore.save(
                        overlay: overlay,
                        sourceKey: key,
                        projectURL: projectURL
                    )
                }.value
            }
            await task.value
        }
    }

    /// Persists ONE source's domain asset (partial coverage allowed — that is
    /// what lets an interrupted recognition pass resume across a relaunch).
    /// Used by the save path and by the recognition scheduler after each chunk.
    func persistSourceSubtitleDomainAsset(
        domain: NLESourceSubtitleDomain,
        sourceKey: String,
        projectURL: URL? = nil
    ) {
        guard projectSourceSubtitleStructureEnabled,
              let projectURL = projectURL ?? loadedAISSProjectURL else {
            return
        }
        let projectPath = projectURL.path
        let projectName = projectURL.lastPathComponent
        Task.detached(priority: .utility) { [weak self] in
            let saved = AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: sourceKey,
                projectURL: projectURL
            )
            await MainActor.run { [weak self] in
                guard let self else { return }
                if saved,
                   self.nleSourceSubtitleStore.domain(for: sourceKey) == domain {
                    self.nleSourceSubtitleStore.markDomainPersisted(
                        projectPath: projectPath,
                        sourceKey: sourceKey
                    )
                }
                self.logAutomation(
                    "project_source_subtitle_asset_saved",
                    fields: [
                        "saved": .bool(saved),
                        "project": .string(projectName),
                        "role": .string("domain"),
                        "source_digest": .string(
                            AISSProjectSourceSubtitleAssetStore.digest(sourceKey)
                        ),
                        "entry_count": .int(domain.entries.count),
                        "recognized_frame_count": .int(domain.recognizedFrameCount),
                        "media_frame_count": .int(domain.mediaFrameCount),
                        "fully_recognized": .bool(domain.isFullyRecognized),
                        "status": .string(saved ? "ok" : "encode_or_write_failed")
                    ]
                )
            }
        }
    }

    // MARK: - Ingest

    /// The one media identity the source-frame ingest can prove: no timeline
    /// yet (the selected video IS the source), or exactly one clip that
    /// provably spans its whole source from timeline zero. Anything else means
    /// timeline frames are not source frames and ingest fails closed — the
    /// same gate `promoteDirectSourceWaveformToSourceDomain` applies to peaks.
    func provenDirectSourceSubtitleKey() -> String? {
        let videoClips = nleTimelineClips.filter {
            $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
        }
        if videoClips.isEmpty {
            return nleWaveformSourceKeyForSelectedVideo().map(resolvedSourceSubtitleKey)
        }
        guard videoClips.count == 1, let clip = videoClips.first,
              clip.timelineStartFrame == 0,
              clip.sourceStartFrame == 0,
              clip.sourceEndFrame >= clip.sourceMediaFrameCount else {
            return nil
        }
        return nleWaveformSourceKey(for: clip).map(resolvedSourceSubtitleKey)
    }

    /// (a) 프로젝트 생성 시 사용자가 연 자막 파일 → `.importedFile` 도메인.
    ///
    /// Registers the freshly imported subtitle document as the raw source
    /// truth for the frames its captions occupy. When the video's metadata is
    /// not known yet (subtitle opened before the video), ingest is retried
    /// from `applyVideoMetadata` via the existing
    /// `needsPostMetadataImportedSubtitleNormalization` seam.
    func registerImportedSubtitleFileSourceDomainIfPossible(context: String) {
        guard projectSourceSubtitleStructureEnabled else { return }
        guard videoState.totalFrames > 0 else {
            logAutomation(
                "source_subtitle_file_ingest_deferred",
                fields: [
                    "context": .string(context),
                    "reason": .string("video_metadata_pending"),
                    "status": .string("deferred")
                ]
            )
            return
        }
        guard let key = provenDirectSourceSubtitleKey(), !key.isEmpty else {
            logAutomation(
                "source_subtitle_file_ingest_skipped",
                fields: [
                    "context": .string(context),
                    "reason": .string("source_identity_unprovable"),
                    "status": .string("skipped")
                ]
            )
            return
        }
        let fileSegments = subtitles.filter { !$0.isGap }
        guard let incoming = NLESourceSubtitleIngest.importedFileDomain(
            segments: fileSegments,
            fps: videoState.normalizedFPS,
            mediaFrameCount: videoState.totalFrames
        ) else {
            logAutomation(
                "source_subtitle_file_ingest_skipped",
                fields: [
                    "context": .string(context),
                    "reason": .string("no_ingestible_captions"),
                    "status": .string("skipped")
                ]
            )
            return
        }
        let existing = nleSourceSubtitleStore.domain(for: key)
        let (merged, mergeOutcome) = NLESourceSubtitleIngest.mergingImportedFile(
            existing: existing,
            incoming: incoming
        )
        let installOutcome = nleSourceSubtitleStore.promote(merged, for: key)
        // Phase-1 store API gap: `promote` cannot replace entries when coverage
        // does not grow. The creation-time ingest (empty store) never hits
        // this; a re-import whose ranges are already fully covered does, and is
        // surfaced here instead of failing silently.
        let installBlocked: Bool
        if case .ignored = installOutcome,
           nleSourceSubtitleStore.domain(for: key) != merged {
            installBlocked = true
        } else {
            installBlocked = false
        }
        logAutomation(
            "source_subtitle_file_ingested",
            fields: [
                "context": .string(context),
                "source_digest": .string(
                    AISSProjectSourceSubtitleAssetStore.digest(key)
                ),
                "entry_count": .int(incoming.entries.count),
                "covered_frame_count": .int(incoming.recognizedFrameCount),
                "media_frame_count": .int(incoming.mediaFrameCount),
                "merge_outcome": .string(mergeOutcome.label),
                "install_outcome": .string(installOutcome.label),
                "install_blocked_store_api_gap": .bool(installBlocked),
                "status": .string(installBlocked ? "blocked" : "ok")
            ]
        )
        persistSourceSubtitleDomainAsset(domain: merged, sourceKey: key)
        // 2단계B display seam: the imported file's captions become the
        // displayed timeline lane immediately.
        if !installBlocked {
            reprojectSourceSubtitles(reason: "imported_file_ingested")
        }
    }

    /// (b) 자동자막 완료 결과 → 부분 커버리지 도메인 promote (파일 우선 병합).
    ///
    /// The classic Auto Caption engine listens to the entire presented
    /// timeline; this promotion is taken only when that timeline provably IS
    /// the source, so the produced rows are already in source frames and the
    /// engine's pass counts as full-source coverage. The file-priority merge
    /// guarantees rows overlapping the imported file's ranges never shadow it.
    func promoteAutoCaptionResultToSourceSubtitleDomainIfPossible(reason: String) {
        guard projectSourceSubtitleStructureEnabled else { return }
        guard videoState.totalFrames > 0 else { return }
        guard let key = provenDirectSourceSubtitleKey(), !key.isEmpty else {
            logAutomation(
                "source_subtitle_auto_caption_promotion_skipped",
                fields: [
                    "reason": .string(reason),
                    "skip_reason": .string("timeline_not_source_aligned"),
                    "status": .string("skipped")
                ]
            )
            return
        }
        let fps = videoState.normalizedFPS
        let existing = nleSourceSubtitleStore.domain(for: key)
        let mediaFrameCount = max(videoState.totalFrames, existing?.mediaFrameCount ?? 0)
        let entries = subtitles
            .filter { !$0.isGap && !$0.isBlankSubtitle }
            .map { segment -> NLESourceSubtitleEntry in
                let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                return NLESourceSubtitleEntry(
                    id: segment.id,
                    startFrame: range.lowerBound,
                    endFrame: range.upperBound,
                    text: segment.text,
                    speaker: segment.speaker,
                    speakerLineAssignments: segment.speakerLineAssignments,
                    speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                    origin: .automaticRecognition,
                    // The engine label the recognition path stamped on the
                    // segment ("Apple Speech (ko-KR)", "WhisperKit Progressive
                    // Draft", …). Persisting it here is what lets the
                    // projection re-emit it after this promotion reprojects.
                    recognitionSource: segment.source
                )
            }
        guard let incoming = NLESourceSubtitleIngest.automaticRecognitionDomain(
            entries: entries,
            recognizedRange: 0..<mediaFrameCount,
            fps: fps,
            mediaFrameCount: mediaFrameCount
        ) else {
            return
        }
        let (merged, mergeOutcome) = NLESourceSubtitleIngest.promotingAutomaticRecognition(
            existing: existing,
            incoming: incoming
        )
        if case .ignored = mergeOutcome {
            logAutomation(
                "source_subtitle_auto_caption_promotion_skipped",
                fields: [
                    "reason": .string(reason),
                    "skip_reason": .string(mergeOutcome.label),
                    "status": .string("skipped")
                ]
            )
            return
        }
        let installOutcome = nleSourceSubtitleStore.promote(merged, for: key)
        logAutomation(
            "source_subtitle_auto_caption_promoted",
            fields: [
                "reason": .string(reason),
                "source_digest": .string(
                    AISSProjectSourceSubtitleAssetStore.digest(key)
                ),
                "row_count": .int(entries.count),
                "merge_outcome": .string(mergeOutcome.label),
                "install_outcome": .string(installOutcome.label),
                "recognized_frame_count": .int(merged.recognizedFrameCount),
                "media_frame_count": .int(merged.mediaFrameCount),
                "status": .string("ok")
            ]
        )
        persistSourceSubtitleDomainAsset(domain: merged, sourceKey: key)
        // 2단계B display seam: display follows the promoted source domain.
        reprojectSourceSubtitles(reason: "auto_caption_promoted")
    }

    // MARK: - Recognition scheduler

    /// The recognition backlog for every source the current session references:
    /// visible (edit-range) frames first, remainder afterwards, both minus the
    /// coverage the resident domains already own.
    func currentSourceSubtitleRecognitionJobs() -> [NLESourceSubtitleRecognitionJob] {
        let videoClips = nleTimelineClips.filter {
            $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
        }
        if videoClips.isEmpty {
            guard videoState.totalFrames > 0,
                  let key = nleWaveformSourceKeyForSelectedVideo().map(resolvedSourceSubtitleKey),
                  !key.isEmpty else {
                return []
            }
            let domain = nleSourceSubtitleStore.domain(for: key)
            let mediaFrameCount = max(videoState.totalFrames, domain?.mediaFrameCount ?? 0)
            let pendingVisible = NLESourceSubtitleDomain.subtracting(
                [0..<mediaFrameCount],
                domain?.recognizedRanges ?? []
            )
            guard !pendingVisible.isEmpty else { return [] }
            return [
                NLESourceSubtitleRecognitionJob(
                    sourceKey: key,
                    sourceFPS: videoState.normalizedFPS,
                    mediaFrameCount: mediaFrameCount,
                    visibleRanges: pendingVisible,
                    remainderRanges: []
                )
            ]
        }
        let keyByClipID = sourceSubtitleKeyByClipID(for: videoClips)
        var keyOrder: [String] = []
        var clipsByKey: [String: [AISSProjectMappedClip]] = [:]
        for clip in videoClips {
            guard let key = keyByClipID[clip.id], !key.isEmpty else { return [] }
            if clipsByKey[key] == nil {
                keyOrder.append(key)
            }
            clipsByKey[key, default: []].append(clip)
        }
        return keyOrder.compactMap { key in
            NLESourceSubtitleRecognitionJob(
                pending: NLESourceSubtitleProjection.pendingRecognition(
                    sourceKey: key,
                    clips: clipsByKey[key] ?? [],
                    domain: nleSourceSubtitleStore.domain(for: key)
                )
            )
        }
    }

    /// Builds the WhisperKit range recognizer for the current session, or
    /// `nil` (with the reason logged by the caller) when no installed model or
    /// no file-backed media is available.
    func makeSourceSubtitleRangeRecognizer() -> NLESourceSubtitleWhisperRangeRecognizer? {
        // STTUNI1213: this recognizer drives a WhisperKit model folder only.
        // With a Cohere or cloud model in STT1 it uses the on-device model a
        // fallback run would use, so background source subtitles keep working.
        let pickedModelID = whisperRecognitionMenuState.selectedModelID
        let modelID = pickedModelID.isOptionalEngine
            ? SpeechRecognitionInstalledModelResolution.onDeviceExecutionModelID(
                order: whisperRecognitionMenuState.modelSelectionOrder,
                installedModelIDs: whisperRecognitionMenuState.installedModelIDs,
                appleSpeechEnabled: false
            ) ?? pickedModelID
            : pickedModelID
        guard let modelURL = whisperMenuModelURLsByID[modelID]
            ?? installedWhisperMenuModelURL(for: modelID) else {
            return nil
        }
        var mediaURLBySourceKey: [String: URL] = [:]
        var inputMetadataBySourceKey: [String: [String: AutomationLogValue]] = [:]
        let videoClips = nleTimelineClips.filter { $0.kind == .video }
        let keyByClipID = sourceSubtitleKeyByClipID(for: videoClips)
        for clip in videoClips {
            guard let key = keyByClipID[clip.id], mediaURLBySourceKey[key] == nil else {
                continue
            }
            if let url = resolvedFileBackedRuntimeURL(for: clip) {
                mediaURLBySourceKey[key] = url
                inputMetadataBySourceKey[key] = ["url_resolution": .string("runtime_resolved")]
            } else if let url = clip.sourceURL, url.isFileURL {
                mediaURLBySourceKey[key] = url
                inputMetadataBySourceKey[key] = ["url_resolution": .string("raw_clip_fallback")]
            }
        }
        if mediaURLBySourceKey.isEmpty,
           let key = nleWaveformSourceKeyForSelectedVideo().map(resolvedSourceSubtitleKey),
           let url = selectedVideoURL, url.isFileURL {
            mediaURLBySourceKey[key] = url
            inputMetadataBySourceKey[key] = ["url_resolution": .string("selected_video_fallback")]
        }
        guard !mediaURLBySourceKey.isEmpty else { return nil }
        for (key, url) in mediaURLBySourceKey {
            let scopeRetained = nleSecurityScopedSourceURLByKey.values.contains {
                $0.standardizedFileURL == url.standardizedFileURL
            }
            inputMetadataBySourceKey[key, default: [:]]["security_scope_retained_at_dispatch"] = .bool(scopeRetained)
        }
        let scratchDirectory = TaptionTemporaryWorkspace
            .voiceDirectory(fileManager: .default)
            .appendingPathComponent("SourceSubtitleRecognition", isDirectory: true)
        return NLESourceSubtitleWhisperRangeRecognizer(
            runtime: whisperRecognitionRuntime,
            mediaURLBySourceKey: mediaURLBySourceKey,
            modelFolder: modelURL,
            scratchDirectory: scratchDirectory,
            localeIdentifier: whisperRecognitionResolvedLocaleIdentifier(),
            inputMetadataBySourceKey: inputMetadataBySourceKey
        )
    }

    /// Starts the background source recognition pass: visible ranges first,
    /// then the remainder under the production idle pacing
    /// (`BackgroundAnalysisInteractionGate` + `AdaptiveResourceGovernor`).
    /// Every chunk is merged file-priority and persisted, so interruption at
    /// any point resumes from coverage on the next start.
    func startSourceSubtitleRecognitionIfPossible(reason: String) {
        guard projectSourceSubtitleStructureEnabled else { return }
        guard sourceSubtitleRecognitionTask == nil else {
            logAutomation(
                "source_subtitle_recognition_start_skipped",
                fields: [
                    "reason": .string(reason),
                    "skip_reason": .string("already_running"),
                    "status": .string("skipped")
                ]
            )
            return
        }
        let jobs = currentSourceSubtitleRecognitionJobs()
        guard !jobs.isEmpty else {
            logAutomation(
                "source_subtitle_recognition_start_skipped",
                fields: [
                    "reason": .string(reason),
                    "skip_reason": .string("nothing_pending"),
                    "status": .string("skipped")
                ]
            )
            return
        }
        guard var recognizer = makeSourceSubtitleRangeRecognizer() else {
            logAutomation(
                "source_subtitle_recognition_start_skipped",
                fields: [
                    "reason": .string(reason),
                    "skip_reason": .string("recognizer_unavailable"),
                    "status": .string("skipped")
                ]
            )
            return
        }
        let store = nleSourceSubtitleStore
        let recognitionRequestID = UUID()
        sourceSubtitleRecognitionRequestID = recognitionRequestID
        recognizer.diagnosticLog = { [weak self] event, fields in
            await self?.logSourceSubtitleRecognitionDiagnostic(
                event, fields: fields, requestID: recognitionRequestID, reason: reason
            )
        }
        let scheduledRecognizer = recognizer
        sourceSubtitleRecognitionTask = Task(priority: .utility) { @MainActor [weak self] in
            let summary = await NLESourceSubtitleRecognitionScheduler.run(
                jobs: jobs,
                recognizer: scheduledRecognizer,
                pacing: .production(),
                store: store,
                isCurrent: { [weak self] in
                    self?.sourceSubtitleRecognitionRequestID == recognitionRequestID
                },
                persist: { [weak self] sourceKey, domain in
                    guard let self,
                          self.sourceSubtitleRecognitionRequestID == recognitionRequestID else {
                        return
                    }
                    self.persistSourceSubtitleDomainAsset(
                        domain: domain,
                        sourceKey: sourceKey
                    )
                    // 2단계B display seam: each recognized chunk surfaces on
                    // the timeline as soon as it is merged.
                    self.reprojectSourceSubtitles(reason: "background_recognition_chunk")
                },
                log: { [weak self] event, fields in
                    guard let self,
                          self.sourceSubtitleRecognitionRequestID == recognitionRequestID else {
                        return
                    }
                    self.logAutomation(
                        event,
                        fields: fields.merging(
                            [
                                "trigger": .string(reason),
                                "recognition_request_id": .string(recognitionRequestID.uuidString)
                            ]
                        ) { current, _ in current }
                    )
                }
            )
            self?.finishSourceSubtitleRecognition(summary: summary, requestID: recognitionRequestID)
        }
    }

    func logSourceSubtitleRecognitionDiagnostic(
        _ event: String,
        fields: [String: AutomationLogValue],
        requestID: UUID,
        reason: String
    ) {
        guard sourceSubtitleRecognitionRequestID == requestID else { return }
        let scopeRetained = nleSecurityScopedSourceURLByKey.values.contains {
            fields["input_url_digest"] == .string(
                AISSProjectSourceSubtitleAssetStore.digest($0.standardizedFileURL.absoluteString)
            )
        }
        logAutomation(event, fields: fields.merging([
            "trigger": .string(reason),
            "recognition_request_id": .string(requestID.uuidString),
            "security_scope_retained_at_input_log": .bool(scopeRetained)
        ]) { _, new in new })
    }

    func finishSourceSubtitleRecognition(
        summary: NLESourceSubtitleRecognitionScheduler.Summary,
        requestID: UUID
    ) {
        guard sourceSubtitleRecognitionRequestID == requestID else { return }
        if !summary.wasCancelled, summary.failedChunkCount > 0 {
            statusMessage = AppUIStrings.sourceSubtitleRecognitionIncompleteMessage
        }
        sourceSubtitleRecognitionRequestID = nil
        sourceSubtitleRecognitionTask = nil
    }
}
