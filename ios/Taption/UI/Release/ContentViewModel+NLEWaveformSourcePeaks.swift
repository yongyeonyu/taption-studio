import Foundation

/// Producer-model waveform reuse.
///
/// The waveform cache used to be fingerprinted with the entire cut list
/// (`nleMultisourceWaveformCacheKey` carries every clip's timeline and source
/// range), so a single trim produced a new key, missed every cache and
/// re-decoded the whole composition audio — measured at 32.9 s / 33.1 s /
/// 35.7 s on a 27-minute source, three times in a row for three edits of the
/// same media.
///
/// Open-source NLEs avoid this by separating the *producer* (a source, which
/// owns its peaks for its whole duration) from the *playlist entry* (an in/out
/// range of that producer). Trimming changes in/out only, so it can never
/// invalidate the producer. These entry points implement that split:
///
/// - `promoteWaveformPeaksToSourceDomainIfPossible` moves a completed timeline
///   waveform into source domain (`NLEWaveformSourcePeakStore`).
/// - `applyDerivedNLEWaveformFromSourcePeaksIfPossible` re-slices the timeline
///   waveform out of those source peaks, in pure array work, before any
///   extraction is scheduled.
///
/// Both are proof-gated in the style of `nleMediaOutputUnchanged`: anything not
/// provably derivable (missing source, uncovered range, retimed clip, multiple
/// tracks, mixed peak grids) falls back to the existing full extraction and
/// logs why.
extension ContentViewModel {
    static let nleMultisourceWaveformSourceID = "nle_multisource_composition"
    static let nleDerivedWaveformCacheSource = "derived_assembly"

    /// Records which clip list the waveform now being produced describes.
    /// Called at composition-rebuild completion, where the clips and the cache
    /// key are both in hand, so promotion never has to infer topology from
    /// model state that may already have moved on.
    func captureNLEWaveformSourcePromotionContext(
        cacheKey: String,
        clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) {
        nleWaveformSourcePeakStore.promotionContext = NLEWaveformSourcePeakStore.PromotionContext(
            cacheKey: cacheKey,
            clips: clips,
            timelineFPS: timelineFPS,
            sourceKeyByClipID: nleWaveformSourceKeyByClipID(for: clips)
        )
    }

    /// Canonical media identity per clip — never a cut list — resolved once per
    /// distinct source so a 100-clip timeline still costs one resolution per
    /// source. A clip with no provable identity is simply absent from the
    /// result, which fails the whole plan closed onto extraction.
    func nleWaveformSourceKeyByClipID(
        for clips: [AISSProjectMappedClip]
    ) -> [String: String] {
        var keyByMemoKey: [String: String] = [:]
        var result: [String: String] = [:]
        for clip in clips where clip.kind == .video {
            let memoKey = NLEWaveformSourceIdentity.resolutionMemoKey(for: clip)
            if let cached = keyByMemoKey[memoKey] {
                result[clip.id] = cached
                continue
            }
            guard let key = nleWaveformSourceKey(for: clip) else { continue }
            keyByMemoKey[memoKey] = key
            result[clip.id] = key
        }
        return result
    }

    /// Photos first (a `ph://` clip has no file URL and would otherwise have no
    /// identity at all), then the file identity. Both are strict; neither falls
    /// back to a display name.
    func nleWaveformSourceKey(for clip: AISSProjectMappedClip) -> String? {
        if let photoLibraryKey = NLEWaveformSourceIdentity.photoLibrary(for: clip) {
            return photoLibraryKey
        }
        guard let sourceURL = clip.sourceURL else { return nil }
        let resolvedURL = resolvedFileBackedRuntimeURL(for: clip)
            ?? (sourceURL.isFileURL ? sourceURL : nil)
        guard let resolvedURL,
              let key = WaveformAsyncLoader.canonicalMediaCacheKey(for: resolvedURL),
              !key.isEmpty else {
            return nil
        }
        return key
    }

    /// Identity for the selected video when no NLE clips exist yet — the same
    /// Photos-first, then file, rule as the clip identity, fed from the video
    /// presentation state (which is the media truth the player is showing).
    func nleWaveformSourceKeyForSelectedVideo() -> String? {
        guard let sourceURL = selectedVideoURL else { return nil }
        if sourceURL.scheme?.lowercased() == "ph" {
            return NLEWaveformSourceIdentity.photoLibrary(
                identifier: ProjectPhotoLibraryIdentifierPolicy.identifier(from: sourceURL),
                sourceMediaFrameCount: videoState.totalFrames,
                sourceMediaDuration: videoState.durationFrameTime > 0
                    ? videoState.durationFrameTime
                    : videoState.duration,
                fps: videoState.fps
            )
        }
        return WaveformAsyncLoader.canonicalMediaCacheKey(for: sourceURL)
    }

    /// Moves a completed timeline waveform back onto its sources.
    ///
    /// Two provable domains only:
    /// 1. An NLE composition whose promotion context matches the runtime
    ///    override's cache key — the peaks are exactly that clip list's output.
    /// 2. A direct single source whose timeline provably spans the whole media,
    ///    so the peaks are the source's own peaks.
    func promoteWaveformPeaksToSourceDomainIfPossible(
        result: WaveformAsyncLoadResult,
        filename: String
    ) {
        let peaks = result.waveform.waveform
        guard !peaks.isEmpty,
              result.cacheSource != Self.nleDerivedWaveformCacheSource else {
            return
        }
        let duration = result.waveform.duration.isFinite && result.waveform.duration > 0
            ? result.waveform.duration
            : waveformCache.descriptor.duration
        guard duration > 0 else { return }

        if loadedMediaRuntimeOverrides?.waveformSourceID == Self.nleMultisourceWaveformSourceID {
            promoteCompositionWaveformToSourceDomain(
                peaks: peaks,
                duration: duration,
                filename: filename
            )
            return
        }
        promoteDirectSourceWaveformToSourceDomain(
            peaks: peaks,
            duration: duration,
            filename: filename
        )
    }

    /// Enough context for one device log to identify any residual blocker
    /// without another instrumented build.
    private func nleWaveformSourcePromotionDiagnostics(
        peaks: [Float],
        duration: TimeInterval
    ) -> [String: AutomationLogValue] {
        let videoClips = nleTimelineClips.filter { $0.kind == .video }
        let photoBackedClipCount = videoClips.filter {
            $0.sourceURL?.scheme?.lowercased() == "ph"
        }.count
        return [
            "peak_count": .int(peaks.count),
            "duration": .double(duration),
            "video_clip_count": .int(videoClips.count),
            "photo_backed_clip_count": .int(photoBackedClipCount),
            "identified_clip_count": .int(
                nleWaveformSourceKeyByClipID(for: videoClips).count
            ),
            "resolved_points_per_second": .int(
                NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
                    peakCount: peaks.count,
                    duration: duration
                ) ?? -1
            )
        ]
    }

    private func promoteCompositionWaveformToSourceDomain(
        peaks: [Float],
        duration: TimeInterval,
        filename: String
    ) {
        guard let cacheKey = loadedMediaRuntimeOverrides?.waveformCacheKey,
              !cacheKey.isEmpty,
              let context = nleWaveformSourcePeakStore.promotionContext,
              context.cacheKey == cacheKey else {
            logNLEWaveformSourcePromotionSkipped(
                domain: "nle_composition",
                filename: filename,
                reason: "promotion_context_mismatch"
            )
            return
        }
        switch NLEWaveformDerivedAssembly.decompose(
            timelinePeaks: peaks,
            timelineDuration: duration,
            clips: context.clips,
            timelineFPS: context.timelineFPS,
            sourceKeyByClipID: context.sourceKeyByClipID
        ) {
        case .decomposed(let domains):
            for (key, domain) in domains {
                let outcome = nleWaveformSourcePeakStore.promote(domain, for: key)
                logAutomation(
                    "nle_waveform_source_peaks_promoted",
                    fields: [
                        "domain": .string("nle_composition"),
                        "filename": .string(filename),
                        "source_digest": .string(
                            AISSProjectWaveformPeakAssetStore.fingerprintDigest(key)
                        ),
                        "points_per_second": .int(domain.pointsPerSecond),
                        "source_peak_count": .int(domain.peaks.count),
                        "covered_peak_count": .int(domain.coveredPeakCount),
                        "fully_covered": .bool(domain.isFullyCovered),
                        "status": .string(outcome.label)
                    ]
                )
            }
            // A pristine timeline (asset restore or first full decode of an
            // untrimmed cut list) proves full source coverage right here —
            // persist it so this project never decodes this source again.
            scheduleNLEFullCoverageSourcePeakAssetPersistIfNeeded()
        case .unavailable(let reason):
            logNLEWaveformSourcePromotionSkipped(
                domain: "nle_composition",
                filename: filename,
                reason: reason,
                diagnostics: nleWaveformSourcePromotionDiagnostics(
                    peaks: peaks,
                    duration: duration
                )
            )
        }
    }

    private func promoteDirectSourceWaveformToSourceDomain(
        peaks: [Float],
        duration: TimeInterval,
        filename: String
    ) {
        // Only promote when the presented waveform provably spans the whole
        // media: no NLE timeline yet, or exactly one clip that starts at
        // timeline 0 and consumes the source end to end. A trimmed direct
        // source would otherwise register a full-coverage domain whose peaks
        // stop early. Drawn clips, because "the presented waveform" is the drawn
        // timeline: a hidden clip contributes no audio to it.
        let videoClips = nleWaveformTimelineClips.filter {
            $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
        }
        // Identity comes from the clip when there is one, so a Photos-backed
        // project (whose `selectedVideoURL` is a `ph://` identifier URL, not a
        // file) resolves the same key the composition path will later ask for.
        // With no clips at all the same Photos-first rule applies to the
        // selected video itself: the file branch alone produced no identity for
        // a `ph://` URL, which was the last emission point still able to log
        // `source_identity_missing` for a Photos source.
        let sourceKey: String?
        let spansWholeSource: Bool
        if videoClips.isEmpty {
            sourceKey = nleWaveformSourceKeyForSelectedVideo()
            spansWholeSource = true
        } else if videoClips.count == 1, let clip = videoClips.first {
            sourceKey = nleWaveformSourceKey(for: clip)
            spansWholeSource = clip.timelineStartFrame == 0
                && clip.sourceStartFrame == 0
                && clip.sourceEndFrame >= clip.sourceMediaFrameCount
        } else {
            sourceKey = nil
            spansWholeSource = false
        }
        guard spansWholeSource else {
            logNLEWaveformSourcePromotionSkipped(
                domain: "direct_source",
                filename: filename,
                reason: "timeline_does_not_span_source",
                diagnostics: nleWaveformSourcePromotionDiagnostics(
                    peaks: peaks,
                    duration: duration
                )
            )
            return
        }
        guard let sourceKey, !sourceKey.isEmpty else {
            logNLEWaveformSourcePromotionSkipped(
                domain: "direct_source",
                filename: filename,
                reason: "source_identity_missing",
                diagnostics: nleWaveformSourcePromotionDiagnostics(
                    peaks: peaks,
                    duration: duration
                )
            )
            return
        }
        guard let pointsPerSecond = NLEWaveformDerivedAssembly.resolvedPointsPerSecond(
            peakCount: peaks.count,
            duration: duration
        ) else {
            logNLEWaveformSourcePromotionSkipped(
                domain: "direct_source",
                filename: filename,
                reason: "nonuniform_peak_grid",
                diagnostics: nleWaveformSourcePromotionDiagnostics(
                    peaks: peaks,
                    duration: duration
                )
            )
            return
        }
        guard let domain = NLEWaveformSourcePeakDomain(
            pointsPerSecond: pointsPerSecond,
            duration: duration,
            peaks: peaks
        ) else {
            return
        }
        let outcome = nleWaveformSourcePeakStore.promote(domain, for: sourceKey)
        scheduleNLEFullCoverageSourcePeakAssetPersistIfNeeded()
        logAutomation(
            "nle_waveform_source_peaks_promoted",
            fields: [
                "domain": .string("direct_source"),
                "filename": .string(filename),
                "source_digest": .string(
                    AISSProjectWaveformPeakAssetStore.fingerprintDigest(sourceKey)
                ),
                "points_per_second": .int(pointsPerSecond),
                "source_peak_count": .int(domain.peaks.count),
                "covered_peak_count": .int(domain.coveredPeakCount),
                "fully_covered": .bool(domain.isFullyCovered),
                "status": .string(outcome.label)
            ]
        )
    }

    private func logNLEWaveformSourcePromotionSkipped(
        domain: String,
        filename: String,
        reason: String,
        diagnostics: [String: AutomationLogValue] = [:]
    ) {
        logAutomation(
            "nle_waveform_source_peaks_promotion_skipped",
            fields: diagnostics.merging([
                "domain": .string(domain),
                "filename": .string(filename),
                "reason": .string(reason),
                "status": .string("extraction_domain_only")
            ]) { _, new in new }
        )
    }

    /// Re-slices the timeline waveform out of resident source peaks instead of
    /// re-decoding the composition. Returns `false` — leaving the caller on the
    /// existing extraction path — whenever the assembly cannot be proven.
    @discardableResult
    func applyDerivedNLEWaveformFromSourcePeaksIfPossible(
        reason: String,
        cacheKey: String?,
        sourceID: String,
        preservesExistingSpeechRanges: Bool
    ) -> Bool {
        let startedAt = ProcessInfo.processInfo.systemUptime
        // Drawn, not stored: this assembles the waveform the editor presents, and
        // the composition it must match is built from the drawn clips.
        let clips = nleWaveformTimelineClips
        let timelineFPS = nleTimelinePrimaryFPS
        // Trim commits run this on the main actor at gesture release, so the
        // 660 stall probe must be able to charge it by name.
        let outcome = MainActorStallProbe.measure("waveform_derived_assembly") {
            NLEWaveformDerivedAssembly.assemble(
                clips: clips,
                timelineFPS: timelineFPS,
                sourceKeyByClipID: nleWaveformSourceKeyByClipID(for: clips),
                domains: nleWaveformSourcePeakStore.domains
            )
        }
        guard case .assembled(let waveform, let sourceKeys, let runCount) = outcome else {
            if case .unavailable(let unavailableReason) = outcome {
                logAutomation(
                    "nle_multisource_waveform_derived_assembly_skipped",
                    fields: [
                        "reason": .string(reason),
                        "assembly_reason": .string(unavailableReason),
                        "source_id": .string(sourceID),
                        "clip_count": .int(clips.count),
                        "resident_source_count": .int(
                            nleWaveformSourcePeakStore.domains.count
                        ),
                        "status": .string("extraction_fallback")
                    ]
                )
            }
            return false
        }

        let preservedSpeechRanges = waveformSpeechRanges
        cancelWaveformLoad(resetState: false)
        let derivedRequestID = UUID()
        waveformRequestID = derivedRequestID
        waveformProgressApplicationState.reset(for: derivedRequestID)
        waveformPartialReadyUptime = nil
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

        let elapsedMilliseconds = Int(
            (max(0, ProcessInfo.processInfo.systemUptime - startedAt) * 1_000).rounded()
        )
        let derivedResult = WaveformAsyncLoader.makeResult(
            requestID: derivedRequestID,
            sourceID: sourceID,
            durationHint: videoState.duration > 0 ? videoState.duration : nil,
            fps: videoState.fps,
            waveform: waveform,
            elapsedMilliseconds: elapsedMilliseconds,
            cacheHit: true,
            cacheSource: Self.nleDerivedWaveformCacheSource
        )
        applyWaveformLoadResult(derivedResult, filename: sourceID)
        // Seed the shared peak caches under the composition key an extraction
        // would have written, so an identical topology (undo/redo, warm reopen)
        // hits the cache directly.
        if let cacheKey, !cacheKey.isEmpty {
            WaveformAsyncLoader.storeDerivedResult(waveform, for: cacheKey)
        }
        logAutomation(
            "nle_multisource_waveform_derived_assembly_applied",
            fields: [
                "reason": .string(reason),
                "source_id": .string(sourceID),
                "clip_count": .int(clips.count),
                "run_count": .int(runCount),
                "source_count": .int(sourceKeys.count),
                "peak_count": .int(waveform.waveform.count),
                "duration": .double(waveform.duration),
                "elapsed_ms": .int(elapsedMilliseconds),
                "status": .string("assembled_without_decode")
            ]
        )
        return true
    }
}
