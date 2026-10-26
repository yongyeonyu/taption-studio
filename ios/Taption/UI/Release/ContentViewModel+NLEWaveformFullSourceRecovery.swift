import AVFoundation
import Foundation

/// Full-source producer fill: the owner-confirmed structure that ends the
/// waveform stall for good.
///
/// The producer model (`NLEWaveformSourcePeakStore`) already re-slices a trim
/// in ~20 ms — but only inside the coverage the store has actually observed.
/// Device log 01.05.03/535 shows the residual failure mode: peaks promoted
/// from a trimmed timeline cover only the trimmed range, so a trailing extend
/// asks for source media the store has never seen
/// (`derived_assembly_skipped assembly_reason: source_peaks_missing`) and the
/// reload falls back to a full 28.5 s composition re-decode — for every extend,
/// forever, because the re-decode again covers only the (new) timeline range.
///
/// The fix is to fill the *producer*, not the playlist: when assembly fails
/// only because coverage is missing, this path
/// 1. first restores the full-source peaks asset from the project bundle
///    (`AISSProjectSourceWaveformPeakAssetStore`, ~0.1 s), and only if absent
/// 2. extracts the SOURCE media end to end — the same full decode of the same
///    media a composition extraction would have performed (a composition decode
///    covers the timeline subset of the identical file, so the costs are
///    equivalent) — and stores it as a fully covered domain.
/// Either way the store then answers every future in/out of that source, the
/// result is persisted into the project bundle, and the timeline waveform is
/// assembled from it in pure array work. That one fill is the last decode.
///
/// Everything stays fail-closed: identity, retime, grid and topology failures
/// are NOT recoverable here and keep the composition extraction path; a
/// mismatched or corrupt bundle asset falls back to extraction; an extraction
/// whose decoded duration disagrees with the clip's media metadata is dropped
/// rather than promoted.
extension ContentViewModel {
    static let nleFullSourceWaveformSourceID = "nle_full_source_extraction"

    /// Assembly failure reasons that mean "the producer store has simply not
    /// observed this part of the source yet" — the only failures a full-source
    /// fill can fix. `no_source_peaks` (an empty store, e.g. a cold session
    /// with no promoted open decode) is deliberately excluded: the open path
    /// owns that case, and treating it here would replace the well-understood
    /// composition extraction on unproven ground.
    static let nleFullSourceRecoverableAssemblyReasons: Set<String> = [
        "source_peaks_missing",
        "source_range_out_of_bounds"
    ]

    struct NLEFullSourceExtractionTarget {
        let sourceKey: String
        let asset: AVAsset?
        let fps: Double
        let sourceMediaDuration: TimeInterval
    }

    /// Builds the fully covered source domain for a completed whole-source
    /// extraction. Fails closed (returns `nil`) when the peak grid cannot be
    /// recovered or the decoded duration disagrees with the clip metadata's
    /// media duration beyond audio/container drift — promoting such peaks
    /// could paint another media's waveform under this identity.
    nonisolated static func nleFullSourceDomain(
        from waveform: WaveformPeakResult,
        sourceMediaDuration: TimeInterval
    ) -> NLEWaveformSourcePeakDomain? {
        let peaks = waveform.waveform
        guard !peaks.isEmpty,
              sourceMediaDuration.isFinite,
              sourceMediaDuration > 0,
              let pointsPerSecond = NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                  peakCount: peaks.count,
                  duration: waveform.duration
              )
        else {
            return nil
        }
        let tolerance = max(1.0, sourceMediaDuration * 0.01)
        guard abs(waveform.duration - sourceMediaDuration) <= tolerance else {
            return nil
        }
        // Size the buffer exactly the way `decompose` sizes source buffers
        // (media duration on the extraction grid), so this domain shares a grid
        // with every partially covered domain promoted from timeline decodes.
        // Audio that ends before the container does leaves trailing zeros —
        // the same silence a composition decode would have produced there.
        let bufferCount = AudioWaveformExtractor.waveformPointCount(
            duration: sourceMediaDuration,
            pointsPerSecond: pointsPerSecond
        )
        guard bufferCount > 0 else { return nil }
        var buffer = [Float](repeating: 0, count: bufferCount)
        let copyCount = min(bufferCount, peaks.count)
        buffer.replaceSubrange(0..<copyCount, with: peaks[0..<copyCount])
        return NLEWaveformSourcePeakDomain(
            pointsPerSecond: pointsPerSecond,
            duration: sourceMediaDuration,
            peaks: buffer
        )
    }

    /// Serves a coverage-shaped assembly failure from the producer side:
    /// bundle-restore or whole-source extraction fills every missing source
    /// domain, then the timeline waveform is assembled without any composition
    /// decode. Returns `false` (leaving the caller on the existing composition
    /// extraction path) whenever the failure is not provably coverage-shaped or
    /// a source cannot be resolved.
    @discardableResult
    func attemptNLEFullSourceWaveformRecovery(
        reason: String,
        cacheKey: String?,
        sourceID: String,
        preservesExistingSpeechRanges: Bool
    ) -> Bool {
        // Drawn, not stored: this is the same assembly the caller just failed, and
        // it has to describe the composition. A source used only by a hidden clip
        // therefore is not a target here — it is not missing from the drawn
        // waveform, and it will be filled when that clip is restored.
        let clips = nleWaveformTimelineClips
        let timelineFPS = nleTimelinePrimaryFPS
        let sourceKeyByClipID = nleWaveformSourceKeyByClipID(for: clips)
        let outcome = NLEWaveformDerivedAssembly.assemble(
            clips: clips,
            timelineFPS: timelineFPS,
            sourceKeyByClipID: sourceKeyByClipID,
            domains: nleWaveformSourcePeakStore.domains
        )
        guard case .unavailable(let assemblyReason) = outcome,
              Self.nleFullSourceRecoverableAssemblyReasons.contains(assemblyReason) else {
            return false
        }

        var targets: [NLEFullSourceExtractionTarget] = []
        var seenKeys: Set<String> = []
        for clip in clips
        where clip.kind == .video && clip.timelineEndFrame > clip.timelineStartFrame {
            guard let key = sourceKeyByClipID[clip.id], !key.isEmpty else {
                // An unidentified source can never be promoted; recovery would
                // decode without being able to keep the result.
                return false
            }
            guard !seenKeys.contains(key) else { continue }
            seenKeys.insert(key)
            if let domain = nleWaveformSourcePeakStore.domain(for: key),
               domain.isFullyCovered {
                continue
            }
            let sourceFPS = FrameClockSync.normalizeFPS(clip.fps)
            let sourceMediaDuration = max(
                clip.sourceMediaDuration,
                FrameClockSync.time(for: clip.sourceMediaFrameCount, fps: sourceFPS)
            )
            guard sourceMediaDuration > 0 else { return false }
            let asset: AVAsset?
            if let runtimeAsset = nleRuntimeAssetByClipID[clip.id] {
                asset = runtimeAsset
            } else if let url = resolvedFileBackedRuntimeURL(for: clip) {
                asset = CameraProxyVideoAsset.make(url: url)
            } else if let sourceURL = clip.sourceURL, sourceURL.isFileURL {
                asset = CameraProxyVideoAsset.make(url: sourceURL)
            } else {
                // No runtime asset (e.g. a Photos source before reattach). The
                // bundle restore below may still serve it without any asset.
                asset = nil
            }
            targets.append(
                NLEFullSourceExtractionTarget(
                    sourceKey: key,
                    asset: asset,
                    fps: sourceFPS,
                    sourceMediaDuration: sourceMediaDuration
                )
            )
        }
        guard !targets.isEmpty else { return false }

        // Mirror the composition extraction's presentation state: the surface
        // shows loading until the fill completes and assembly presents.
        let preservedSpeechRanges = waveformSpeechRanges
        cancelWaveformLoad(resetState: false)
        let requestID = UUID()
        waveformRequestID = requestID
        waveformProgressApplicationState.reset(for: requestID)
        waveformPartialReadyUptime = nil
        waveformPresentationStore.replace(
            peaks: [],
            cache: .empty,
            loadState: .loading(requestID: requestID)
        )
        if preservesExistingSpeechRanges {
            waveformSpeechRanges = preservedSpeechRanges
            waveformSpeechRegionLoadState = preservedSpeechRanges.isEmpty
                ? .idle
                : .loaded(
                    requestID: UUID(),
                    rangeCount: preservedSpeechRanges.count,
                    detectorLabel: "Reused VAD"
                )
        } else {
            waveformSpeechRanges = []
            waveformSpeechRegionLoadState = .idle
        }
        resetWaveformSpeechRegionDisplayProgress()

        logAutomation(
            "nle_waveform_full_source_recovery_started",
            fields: [
                "reason": .string(reason),
                "assembly_reason": .string(assemblyReason),
                "source_id": .string(sourceID),
                "clip_count": .int(clips.count),
                "missing_source_count": .int(targets.count),
                "status": .string("producer_fill")
            ]
        )

        let projectURL = loadedAISSProjectURL
        Task { [weak self] in
            guard let self else { return }
            for target in targets {
                guard self.waveformRequestID == requestID else { return }
                if await self.fillNLESourceDomainFromProjectBundle(
                    projectURL: projectURL,
                    target: target,
                    requestID: requestID
                ) {
                    continue
                }
                guard self.waveformRequestID == requestID else { return }
                let extracted = await self.fillNLESourceDomainByExtraction(
                    target: target,
                    requestID: requestID
                )
                guard self.waveformRequestID == requestID else { return }
                guard extracted else {
                    self.finishNLEFullSourceRecovery(
                        requestID: requestID,
                        reason: reason,
                        cacheKey: cacheKey,
                        sourceID: sourceID,
                        preservesExistingSpeechRanges: preservesExistingSpeechRanges,
                        status: "source_fill_failed"
                    )
                    return
                }
            }
            guard self.waveformRequestID == requestID else { return }
            self.finishNLEFullSourceRecovery(
                requestID: requestID,
                reason: reason,
                cacheKey: cacheKey,
                sourceID: sourceID,
                preservesExistingSpeechRanges: preservesExistingSpeechRanges,
                status: "filled"
            )
        }
        return true
    }

    /// Fill step 1: the persisted full-source asset. Promotes and returns
    /// `true` on a valid asset; any miss keeps the extraction step.
    private func fillNLESourceDomainFromProjectBundle(
        projectURL: URL?,
        target: NLEFullSourceExtractionTarget,
        requestID: UUID
    ) async -> Bool {
        guard let projectURL else { return false }
        let outcome = await Self.restoreNLESourcePeakDomainDetached(
            projectURL: projectURL,
            sourceKey: target.sourceKey
        )
        guard waveformRequestID == requestID else { return false }
        switch outcome {
        case .restored(let domain):
            let promotion = nleWaveformSourcePeakStore.promote(domain, for: target.sourceKey)
            nleWaveformSourcePeakStore.markFullCoverageAssetPersisted(
                projectPath: projectURL.path,
                sourceKey: target.sourceKey
            )
            logAutomation(
                "project_waveform_source_peak_asset_restored",
                fields: [
                    "project": .string(projectURL.lastPathComponent),
                    "source_digest": .string(
                        AISSProjectWaveformPeakAssetStore.fingerprintDigest(target.sourceKey)
                    ),
                    "points_per_second": .int(domain.pointsPerSecond),
                    "peak_count": .int(domain.peaks.count),
                    "promotion": .string(promotion.label),
                    "status": .string("ok")
                ]
            )
            return true
        case .miss(let reason):
            if reason != "manifest_missing" {
                logAutomation(
                    "project_waveform_source_peak_asset_fallback",
                    fields: [
                        "project": .string(projectURL.lastPathComponent),
                        "source_digest": .string(
                            AISSProjectWaveformPeakAssetStore.fingerprintDigest(target.sourceKey)
                        ),
                        "reason": .string(reason),
                        "status": .string("extraction_fallback")
                    ]
                )
            }
            return false
        }
    }

    /// Fill step 2: decode the whole source once. This is the same full-media
    /// decode a composition extraction performs — but its result is keyed to
    /// the source, so it is the LAST decode of this media in this project.
    private func fillNLESourceDomainByExtraction(
        target: NLEFullSourceExtractionTarget,
        requestID: UUID
    ) async -> Bool {
        guard let asset = target.asset else {
            logAutomation(
                "nle_waveform_full_source_extraction_skipped",
                fields: [
                    "source_digest": .string(
                        AISSProjectWaveformPeakAssetStore.fingerprintDigest(target.sourceKey)
                    ),
                    "reason": .string("missing_runtime_asset"),
                    "status": .string("extraction_fallback")
                ]
            )
            return false
        }
        logAutomation(
            "nle_waveform_full_source_extraction_started",
            fields: [
                "source_digest": .string(
                    AISSProjectWaveformPeakAssetStore.fingerprintDigest(target.sourceKey)
                ),
                "source_media_duration": .double(target.sourceMediaDuration),
                "status": .string("decoding_whole_source")
            ]
        )
        let loadTask = waveformAssetLoader(
            WaveformAsyncAssetLoadRequest(
                requestID: requestID,
                asset: asset,
                sourceID: Self.nleFullSourceWaveformSourceID,
                cacheKey: target.sourceKey,
                durationHint: target.sourceMediaDuration,
                fps: target.fps,
                priorityFrameWindow: nil,
                publishesProgress: false,
                refreshesCachedResult: false
            )
        )
        waveformLoadTask = loadTask
        let result = await loadTask.value
        guard waveformRequestID == requestID else { return false }
        waveformLoadTask = nil
        guard !result.isCancelled,
              let domain = Self.nleFullSourceDomain(
                  from: result.waveform,
                  sourceMediaDuration: target.sourceMediaDuration
              )
        else {
            logAutomation(
                "nle_waveform_full_source_extraction_skipped",
                fields: [
                    "source_digest": .string(
                        AISSProjectWaveformPeakAssetStore.fingerprintDigest(target.sourceKey)
                    ),
                    "peak_count": .int(result.waveform.waveform.count),
                    "decoded_duration": .double(result.waveform.duration),
                    "source_media_duration": .double(target.sourceMediaDuration),
                    "reason": .string(
                        result.isCancelled ? "cancelled" : "unpromotable_extraction"
                    ),
                    "status": .string("extraction_fallback")
                ]
            )
            return false
        }
        let promotion = nleWaveformSourcePeakStore.promote(domain, for: target.sourceKey)
        logAutomation(
            "nle_waveform_source_peaks_promoted",
            fields: [
                "domain": .string("full_source"),
                "filename": .string(Self.nleFullSourceWaveformSourceID),
                "source_digest": .string(
                    AISSProjectWaveformPeakAssetStore.fingerprintDigest(target.sourceKey)
                ),
                "points_per_second": .int(domain.pointsPerSecond),
                "source_peak_count": .int(domain.peaks.count),
                "covered_peak_count": .int(domain.coveredPeakCount),
                "fully_covered": .bool(domain.isFullyCovered),
                "elapsed_ms": .int(result.elapsedMilliseconds),
                "status": .string(promotion.label)
            ]
        )
        return true
    }

    /// Presents the assembled timeline waveform after a successful fill, or
    /// falls back to the classic composition extraction (with recovery
    /// disabled, so a genuinely unassemblable topology cannot loop).
    private func finishNLEFullSourceRecovery(
        requestID: UUID,
        reason: String,
        cacheKey: String?,
        sourceID: String,
        preservesExistingSpeechRanges: Bool,
        status: String
    ) {
        guard waveformRequestID == requestID else { return }
        scheduleNLEFullCoverageSourcePeakAssetPersistIfNeeded()
        if status == "filled",
           applyDerivedNLEWaveformFromSourcePeaksIfPossible(
               reason: reason,
               cacheKey: cacheKey,
               sourceID: sourceID,
               preservesExistingSpeechRanges: preservesExistingSpeechRanges
           ) {
            logAutomation(
                "nle_waveform_full_source_recovery_completed",
                fields: [
                    "reason": .string(reason),
                    "source_id": .string(sourceID),
                    "status": .string("assembled_from_full_source")
                ]
            )
            return
        }
        logAutomation(
            "nle_waveform_full_source_recovery_fallback",
            fields: [
                "reason": .string(reason),
                "source_id": .string(sourceID),
                "recovery_status": .string(status),
                "status": .string("composition_extraction_fallback")
            ]
        )
        reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: reason,
            cacheKey: cacheKey,
            preservesExistingSpeechRanges: preservesExistingSpeechRanges,
            allowsFullSourceRecovery: false
        )
    }

    /// Persists every fully covered resident source domain that this project
    /// bundle does not already hold. Encoding, hashing and the atomic write all
    /// run detached; a failed save unmarks the pair so a later promotion can
    /// retry.
    func scheduleNLEFullCoverageSourcePeakAssetPersistIfNeeded(
        projectURL projectURLOverride: URL? = nil
    ) {
        guard let projectURL = projectURLOverride ?? loadedAISSProjectURL else { return }
        let projectPath = projectURL.path
        let projectName = projectURL.lastPathComponent
        for (key, domain) in nleWaveformSourcePeakStore.domains {
            guard domain.isFullyCovered,
                  !nleWaveformSourcePeakStore.isFullCoverageAssetPersisted(
                      projectPath: projectPath,
                      sourceKey: key
                  )
            else {
                continue
            }
            nleWaveformSourcePeakStore.markFullCoverageAssetPersisted(
                projectPath: projectPath,
                sourceKey: key
            )
            Task.detached(priority: .utility) { [weak self] in
                let started = ProcessInfo.processInfo.systemUptime
                let saved = AISSProjectSourceWaveformPeakAssetStore.save(
                    domain: domain,
                    sourceKey: key,
                    projectURL: projectURL
                )
                let elapsedMS = max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    if !saved {
                        self.nleWaveformSourcePeakStore.unmarkFullCoverageAssetPersisted(
                            projectPath: projectPath,
                            sourceKey: key
                        )
                    }
                    self.logAutomation(
                        "project_waveform_source_peak_asset_saved",
                        fields: [
                            "saved": .bool(saved),
                            "project": .string(projectName),
                            "source_digest": .string(
                                AISSProjectWaveformPeakAssetStore.fingerprintDigest(key)
                            ),
                            "points_per_second": .int(domain.pointsPerSecond),
                            "peak_count": .int(domain.peaks.count),
                            "elapsed_ms": .double((elapsedMS * 100).rounded() / 100),
                            "status": .string(saved ? "ok" : "encode_or_write_failed")
                        ]
                    )
                }
            }
        }
    }

    /// Fire-and-forget wrapper for the project-open path, which cannot await
    /// hydration without delaying the presentation it is gating.
    func scheduleProjectBundledSourceWaveformPeakRestore(projectURL: URL) {
        Task { [weak self] in
            await self?.restoreProjectBundledSourceWaveformPeaksIfAvailable(
                projectURL: projectURL
            )
        }
    }

    /// Project-open hydration: restores every persisted full-source asset the
    /// current timeline references into the producer store, so the FIRST edit
    /// of the session already assembles in ~20 ms instead of paying one decode.
    func restoreProjectBundledSourceWaveformPeaksIfAvailable(projectURL: URL) async {
        let keys = Set(nleWaveformSourceKeyByClipID(for: nleTimelineClips).values)
        guard !keys.isEmpty else { return }
        let projectPath = projectURL.path
        for key in keys {
            if let domain = nleWaveformSourcePeakStore.domain(for: key),
               domain.isFullyCovered {
                continue
            }
            let outcome = await Self.restoreNLESourcePeakDomainDetached(
                projectURL: projectURL,
                sourceKey: key
            )
            guard loadedAISSProjectURL?.standardizedFileURL
                == projectURL.standardizedFileURL else {
                return
            }
            switch outcome {
            case .restored(let domain):
                // Project-open hydration lands here while the owner may already
                // be dragging; name the main-actor half for the 660 stall probe.
                let promotion = MainActorStallProbe.measure(
                    "waveform_source_asset_restore_promote"
                ) {
                    nleWaveformSourcePeakStore.promote(domain, for: key)
                }
                nleWaveformSourcePeakStore.markFullCoverageAssetPersisted(
                    projectPath: projectPath,
                    sourceKey: key
                )
                logAutomation(
                    "project_waveform_source_peak_asset_restored",
                    fields: [
                        "project": .string(projectURL.lastPathComponent),
                        "source_digest": .string(
                            AISSProjectWaveformPeakAssetStore.fingerprintDigest(key)
                        ),
                        "points_per_second": .int(domain.pointsPerSecond),
                        "peak_count": .int(domain.peaks.count),
                        "promotion": .string(promotion.label),
                        "status": .string("ok")
                    ]
                )
            case .miss(let reason):
                if reason != "manifest_missing" {
                    logAutomation(
                        "project_waveform_source_peak_asset_fallback",
                        fields: [
                            "project": .string(projectURL.lastPathComponent),
                            "source_digest": .string(
                                AISSProjectWaveformPeakAssetStore.fingerprintDigest(key)
                            ),
                            "reason": .string(reason),
                            "status": .string("extraction_fallback")
                        ]
                    )
                }
            }
        }
    }

    nonisolated static func restoreNLESourcePeakDomainDetached(
        projectURL: URL,
        sourceKey: String
    ) async -> AISSProjectSourceWaveformPeakAssetStore.RestoreOutcome {
        let task = Task.detached(priority: .utility) {
            AISSProjectSourceWaveformPeakAssetStore.restore(
                projectURL: projectURL,
                sourceKey: sourceKey
            )
        }
        return await task.value
    }
}
